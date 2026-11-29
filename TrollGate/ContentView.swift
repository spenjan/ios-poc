import SwiftUI

@main
struct TrollGateApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.dark)
                .statusBarHidden()
        }
    }
}

struct ContentView: View {
    @State private var brain = TrollBrain()
    @State private var page: Int? = Self.launchPage

    private static var launchPage: Int {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-page"), i + 1 < args.count else { return 0 }
        return Int(args[i + 1]) ?? 0
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(TrollScene.all) { scene in
                        SceneHost(index: scene.id,
                                  active: (page ?? 0) == scene.id,
                                  mounted: abs((page ?? 0) - scene.id) <= 1,
                                  brain: brain)
                            .containerRelativeFrame([.horizontal, .vertical])
                            .clipped()
                            .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                                // A cube turn between environments.
                                content
                                    .rotation3DEffect(.degrees(phase.value * 70),
                                                      axis: (x: 0, y: 1, z: 0),
                                                      anchor: phase.value < 0 ? .trailing : .leading,
                                                      perspective: 0.45)
                                    .brightness(-abs(phase.value) * 0.45)
                            }
                            .id(scene.id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $page)
            .scrollIndicators(.hidden)
            .ignoresSafeArea()
            .task {
                guard Self.launchPage > 0 else { return }
                try? await Task.sleep(for: .seconds(0.3))
                proxy.scrollTo(Self.launchPage)
            }
            }

            HUD(brain: brain, page: page ?? 0)
        }
        .onChange(of: page) { _, new in brain.select(scene: new ?? 0) }
        .task { await runLaunchArguments() }
    }

    /// Simulator testing hooks: `-page N`, `-poke`, `-relent`.
    private func runLaunchArguments() async {
        let args = ProcessInfo.processInfo.arguments
        brain.select(scene: page ?? 0)
        try? await Task.sleep(for: .seconds(1.5))
        if args.contains("-poke") { brain.poke() }
        if args.contains("-relent") { brain.debugRelent() }
    }
}

/// Mounts the heavy renderers only for the visible page and its neighbors,
/// and tells each one whether it is the page on screen so the others pause.
struct SceneHost: View {
    let index: Int
    let active: Bool
    let mounted: Bool
    let brain: TrollBrain

    var body: some View {
        ZStack {
            if mounted {
                switch index {
                case 0: BridgeScene(brain: brain, active: active)
                case 1: CaveScene(brain: brain, active: active)
                case 2: PeakSceneView(brain: brain, active: active)
                case 3: SwampScene(brain: brain, active: active)
                default: ForgeSceneView(brain: brain, active: active)
                }
            } else {
                LinearGradient(colors: [.black, .gray.opacity(0.3)], startPoint: .top, endPoint: .bottom)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { brain.poke() }
    }
}

// MARK: - HUD

struct HUD: View {
    let brain: TrollBrain
    let page: Int

    var body: some View {
        let scene = TrollScene.all[page]
        VStack(spacing: 0) {
            header(scene)
            Spacer(minLength: 0)
            bubble
                .padding(.horizontal, 20)
                .padding(.bottom, 14)
            if !brain.heard.isEmpty {
                Text("“\(brain.heard)”")
                    .font(.footnote.italic())
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(2)
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .background(.black.opacity(0.35), in: Capsule())
                    .padding(.bottom, 10)
                    .transition(.opacity)
            }
            if let notice = brain.notice {
                Text(notice)
                    .font(.caption)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.yellow)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 8)
            }
            MicButton(brain: brain)
                .padding(.bottom, 26)
        }
        .animation(.spring(duration: 0.35), value: brain.heard)
    }

    private func header(_ scene: TrollScene) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(scene.name)
                    .font(.system(size: 34, weight: .black, design: .rounded))
                Spacer()
                HStack(spacing: 6) {
                    ForEach(0..<TrollScene.all.count, id: \.self) { i in
                        Capsule()
                            .fill(.white.opacity(i == page ? 0.95 : 0.35))
                            .frame(width: i == page ? 18 : 7, height: 7)
                    }
                }
                .animation(.spring(duration: 0.3), value: page)
            }
            Text(scene.place)
                .font(.headline)
                .foregroundStyle(.white.opacity(0.85))
            Text(scene.technique)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(.ultraThinMaterial, in: Capsule())
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.6), radius: 6)
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .contentTransition(.numericText())
        .animation(.snappy, value: page)
        .allowsHitTesting(false)
    }

    @ViewBuilder private var bubble: some View {
        if brain.state == .thinking {
            ThinkingDots()
                .padding(.horizontal, 22).padding(.vertical, 14)
                .background(BubbleShape().fill(.white))
                .transition(.scale(scale: 0.4, anchor: .top).combined(with: .opacity))
        } else if !brain.line.isEmpty && (brain.state == .speaking || brain.state == .idle) {
            TypewriterText(text: brain.line, start: brain.stateSince, typing: brain.state == .speaking)
                .id(brain.lineID)
                .font(.system(size: 20, weight: .heavy, design: .rounded))
                .foregroundStyle(.black)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20).padding(.vertical, 14)
                .frame(maxWidth: .infinity)
                .background(BubbleShape().fill(.white).shadow(color: .black.opacity(0.35), radius: 10, y: 4))
                .transition(.scale(scale: 0.6, anchor: .top).combined(with: .opacity))
                .allowsHitTesting(false)
        }
    }
}

struct TypewriterText: View {
    let text: String
    let start: CFTimeInterval
    let typing: Bool

    var body: some View {
        TimelineView(.animation(paused: !typing)) { _ in
            let elapsed = CACurrentMediaTime() - start
            let shown = typing ? min(text.count, Int(elapsed * 17) + 1) : text.count
            // Keep the full text laid out (hidden) so the bubble doesn't resize while typing.
            ZStack {
                Text(text).hidden()
                Text(text.prefix(shown)) + Text(text.dropFirst(shown)).foregroundStyle(.clear)
            }
        }
    }
}

struct ThinkingDots: View {
    var body: some View {
        TimelineView(.animation) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            HStack(spacing: 8) {
                ForEach(0..<3) { i in
                    Circle()
                        .fill(.black.opacity(0.75))
                        .frame(width: 10, height: 10)
                        .offset(y: -abs(sin(t * 5 - Double(i) * 0.6)) * 7)
                }
            }
        }
    }
}

/// Speech bubble with a tail pointing up toward the troll.
struct BubbleShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path(roundedRect: rect, cornerRadius: 22, style: .continuous)
        let x = rect.midX
        p.move(to: CGPoint(x: x - 14, y: rect.minY + 1))
        p.addQuadCurve(to: CGPoint(x: x + 6, y: rect.minY - 18), control: CGPoint(x: x - 2, y: rect.minY - 4))
        p.addQuadCurve(to: CGPoint(x: x + 14, y: rect.minY + 1), control: CGPoint(x: x + 6, y: rect.minY - 4))
        p.closeSubpath()
        return p
    }
}

struct MicButton: View {
    let brain: TrollBrain

    var body: some View {
        let listening = brain.state == .listening
        let busy = brain.state == .thinking
        VStack(spacing: 8) {
            Button {
                brain.micTapped()
            } label: {
                ZStack {
                    Circle()
                        .fill(listening ? Color.red.opacity(0.35) : Color.white.opacity(0.12))
                        .frame(width: 96, height: 96)
                        .scaleEffect(listening ? 1 + brain.listener.level * 0.45 : 1)
                        .animation(.spring(duration: 0.12), value: brain.listener.level)
                    Circle()
                        .fill(listening ? Color.red : Color.white)
                        .frame(width: 72, height: 72)
                        .shadow(color: .black.opacity(0.4), radius: 8, y: 3)
                    Image(systemName: listening ? "stop.fill" : "mic.fill")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(listening ? .white : .black)
                        .contentTransition(.symbolEffect(.replace))
                }
            }
            .buttonStyle(.plain)
            .disabled(busy)
            .opacity(busy ? 0.5 : 1)
            .sensoryFeedback(.impact(weight: .light), trigger: listening)

            Text(caption)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white.opacity(0.85))
                .shadow(color: .black, radius: 4)
                .contentTransition(.opacity)
        }
        .animation(.spring(duration: 0.3), value: brain.state)
    }

    private var caption: String {
        switch brain.state {
        case .idle: "Tap to speak to the troll · tap the troll to poke it"
        case .listening: "Listening… tap when you're done"
        case .thinking: "The troll is considering…"
        case .speaking: "Tap to interrupt"
        }
    }
}
