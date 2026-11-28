import FamilyControls
import ManagedSettings
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Group {
            if model.authorized {
                HomeView()
            } else {
                OnboardingView()
            }
        }
        .sheet(item: $model.pending) { request in
            PleadView(request: request)
                .interactiveDismissDisabled()
        }
    }
}

extension AccessRequest: Identifiable {
    var id: Date { createdAt }
}

private struct OnboardingView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "mic.circle.fill")
                .font(.system(size: 88))
                .foregroundStyle(.orange)
            Text("Gatekeeper")
                .font(.largeTitle.bold())
            Text("Pick apps to block. To open one, you'll have to say out loud why you need it, and an AI running only on this iPhone decides.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            if let error = model.setupError {
                Text(error).font(.footnote).foregroundStyle(.red).multilineTextAlignment(.center)
            }
            Spacer()
            Button {
                Task { await model.requestAuthorization() }
            } label: {
                Text("Allow Screen Time access").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(24)
    }
}

private struct HomeView: View {
    @Environment(AppModel.self) private var model
    @State private var picking = false
    @State private var draft = FamilyActivitySelection()

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Toggle("Gatekeeper on", isOn: Binding(get: { model.enabled }, set: { model.setEnabled($0) }))
                    Button("Choose blocked apps") {
                        draft = model.selection
                        picking = true
                    }
                } footer: {
                    if let problem = Judge.availabilityProblem {
                        Text(problem).foregroundStyle(.red)
                    }
                }

                Section("Blocked") {
                    if model.selection.applicationTokens.isEmpty && model.selection.categoryTokens.isEmpty {
                        Text("Nothing yet").foregroundStyle(.secondary)
                    }
                    ForEach(Array(model.selection.applicationTokens), id: \.self) { token in
                        HStack {
                            Label(token)
                            Spacer()
                            Button("Plead") { model.plead(for: token) }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                        }
                    }
                    ForEach(Array(model.selection.categoryTokens), id: \.self) { token in
                        Label(token)
                    }
                }

                if !model.grants.isEmpty {
                    Section("Unlocked now") {
                        ForEach(model.grants) { grant in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Label(grant.token)
                                    Spacer()
                                    Text(grant.expires, style: .timer)
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                }
                                Text(grant.reason).font(.footnote).foregroundStyle(.secondary)
                                Button("Relock now", role: .destructive) { model.relock(grant) }
                                    .font(.footnote)
                            }
                        }
                    }
                }

                Section {
                } footer: {
                    Text("Speech and the AI both run on this iPhone. Nothing is sent over the network. Apps blocked through a category can't be unlocked one by one, so select apps individually.")
                }
            }
            .navigationTitle("Gatekeeper")
            .familyActivityPicker(isPresented: $picking, selection: $draft)
            .onChange(of: picking) { _, open in
                if !open { model.saveSelection(draft) }
            }
        }
    }
}
