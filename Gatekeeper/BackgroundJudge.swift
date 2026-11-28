import Foundation
import ManagedSettings
import UIKit

/// Judges a reason sent from the plead notification while Gatekeeper stays in the
/// background, then answers with another notification:
/// - granted: "Instagram unlocked for 20 min", and the shield lifts on its own
/// - denied: the reason, as a new reply-able prompt so you can try again right there
/// - couldn't judge (e.g. the model refuses to run in the background): a tap-to-open
///   notification that resumes in the voice screen with the reason prefilled
@MainActor
enum BackgroundJudge {
    static func handle(reply: String, tokenString: String?) async {
        let model = AppModel.shared
        guard let token = tokenString.flatMap(SharedState.token(from:)) ?? SharedState.pendingRequest?.token else {
            PleadNotifications.postResult(title: "Gatekeeper lost track of the app",
                                          body: "Open the blocked app again to get a new prompt.")
            return
        }
        let name = SharedState.appName(for: token)
        let text = reply.trimmingCharacters(in: .whitespacesAndNewlines)

        // Ask for extra background time; the model can take a few seconds.
        let task = UIApplication.shared.beginBackgroundTask(withName: "gatekeeper.judge")
        defer { UIApplication.shared.endBackgroundTask(task) }

        do {
            let decision = try await Judge.evaluate(transcript: text, appName: name)
            SharedState.lastVerdict = VerdictRecord(token: token, allowed: decision.allowed,
                                                    reason: decision.reason, at: .now)
            if decision.allowed {
                try model.grant(token, decision: decision)
                model.finishPleading()
                PleadNotifications.postResult(
                    title: "\(name ?? "App") unlocked for \(decision.minutes) min",
                    body: decision.reason
                )
            } else {
                PleadNotifications.postPrompt(for: token, appName: name,
                                              title: "Denied",
                                              body: decision.reason + " Pull down to try again.")
                ShieldManager.apply() // nudge the shield to redraw with the denial
            }
        } catch {
            SharedState.pendingRequest = AccessRequest(token: token, createdAt: .now, transcript: text)
            PleadNotifications.postResult(
                title: "Tap to finish in Gatekeeper",
                body: "Couldn't judge that in the background (\(error.localizedDescription)). Your reason is saved."
            )
        }
    }
}
