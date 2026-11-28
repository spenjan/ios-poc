import FamilyControls
import ManagedSettings
import SwiftUI

/// The voice screen: record a reason, let the on-device model judge it, show the verdict.
struct PleadView: View {
    let request: AccessRequest

    @Environment(AppModel.self) private var model
    @State private var recorder = VoiceRecorder()
    @State private var phase: Phase = .listening
    @State private var error: String?

    enum Phase: Equatable {
        case listening
        case judging
        case verdict(Decision)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Label(request.token)
                    .labelStyle(.iconOnly)
                    .scaleEffect(2.4)
                    .frame(height: 80)
                Label(request.token)
                    .labelStyle(.titleOnly)
                    .font(.title2.bold())

                switch phase {
                case .listening: listening
                case .judging: judging
                case .verdict(let decision): verdict(decision)
                }

                if let error = error ?? recorder.error {
                    Text(error).font(.footnote).foregroundStyle(.red).multilineTextAlignment(.center)
                }
            }
            .padding(24)
            .frame(maxHeight: .infinity, alignment: .top)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { close() }
                }
            }
        }
        .task {
            if let text = request.transcript, recorder.transcript.isEmpty { recorder.transcript = text }
            _ = await recorder.requestPermissions()
        }
    }

    // MARK: Listening

    private var listening: some View {
        VStack(spacing: 20) {
            Text("Why do you need it right now?")
                .font(.headline)

            ScrollView {
                Text(recorder.transcript.isEmpty ? "Tap the mic and make your case." : recorder.transcript)
                    .font(.body)
                    .foregroundStyle(recorder.transcript.isEmpty ? .secondary : .primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 120, maxHeight: 200)
            .padding()
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 16))

            Button {
                recorder.isRecording ? recorder.stop() : recorder.start()
            } label: {
                Image(systemName: recorder.isRecording ? "stop.circle.fill" : "mic.circle.fill")
                    .font(.system(size: 84))
                    .foregroundStyle(recorder.isRecording ? .red : .orange)
                    .symbolEffect(.pulse, isActive: recorder.isRecording)
            }
            .accessibilityLabel(recorder.isRecording ? "Stop recording" : "Start recording")

            Button {
                submit()
            } label: {
                Text("Submit my case").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(recorder.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    // MARK: Judging

    private var judging: some View {
        VStack(spacing: 16) {
            ProgressView().controlSize(.large)
            Text("Weighing your argument on-device…").foregroundStyle(.secondary)
            Text("\u{201C}\(recorder.transcript)\u{201D}")
                .font(.footnote).italic().foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 24)
    }

    // MARK: Verdict

    private func verdict(_ decision: Decision) -> some View {
        VStack(spacing: 16) {
            Image(systemName: decision.allowed ? "checkmark.seal.fill" : "xmark.octagon.fill")
                .font(.system(size: 64))
                .foregroundStyle(decision.allowed ? .green : .red)
            Text(decision.allowed ? "Access granted" : "Access denied")
                .font(.title.bold())
            if decision.allowed {
                Text("Unlocked for \(decision.minutes) minutes")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Text(decision.reason)
                .multilineTextAlignment(.center)
                .padding()
                .frame(maxWidth: .infinity)
                .background((decision.allowed ? Color.green : Color.red).opacity(0.12), in: .rect(cornerRadius: 16))

            if decision.allowed {
                Text("Go back to the Home Screen and open the app.")
                    .font(.footnote).foregroundStyle(.secondary)
                Button { close() } label: { Text("Done").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).tint(.green).controlSize(.large)
            } else {
                Button {
                    recorder.transcript = ""
                    error = nil
                    phase = .listening
                } label: { Text("Try again").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                Button("Give up") { close() }
            }
        }
    }

    // MARK: Actions

    private func submit() {
        if recorder.isRecording { recorder.stop() }
        let transcript = recorder.transcript
        error = nil
        phase = .judging
        Task {
            do {
                let decision = try await Judge.evaluate(transcript: transcript,
                                                        appName: model.appName(for: request.token))
                if decision.allowed {
                    try model.grant(request.token, decision: decision)
                }
                phase = .verdict(decision)
            } catch {
                self.error = error.localizedDescription
                phase = .listening
            }
        }
    }

    private func close() {
        if recorder.isRecording { recorder.stop() }
        model.finishPleading()
    }
}
