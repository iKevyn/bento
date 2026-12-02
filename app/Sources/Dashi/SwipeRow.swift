import SwiftUI
import AppKit

/// Arrastar pra esquerda numa conversa = concluir.
/// Trackpad: dois dedos na horizontal (monitor de scrollWheel). Mouse: clicar e arrastar.
@MainActor
final class SwipeTracker: ObservableObject {
    static let shared = SwipeTracker()
    @Published var activeId: String?
    @Published var offset: CGFloat = 0
    var hoveredId: String?
    var handlers: [String: () -> Void] = [:]

    private enum Lock { case none, horizontal, vertical }
    private var lock = Lock.none
    private var eatMomentum = false
    private var monitor: Any?

    static let threshold: CGFloat = 90

    private init() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { e in
            MainActor.assumeIsolated { SwipeTracker.shared.handle(e) }
        }
    }

    private func handle(_ e: NSEvent) -> NSEvent? {
        // inércia depois de um arraste horizontal: engole pra lista não rolar
        if e.momentumPhase != [] { return eatMomentum ? nil : e }
        guard e.hasPreciseScrollingDeltas else { return e }  // rodinha de mouse comum: ignora
        if e.phase == .began || e.phase == .mayBegin {
            lock = .none; eatMomentum = false
            if e.phase == .mayBegin { return e }
        }
        if e.phase == .ended || e.phase == .cancelled {
            let was = lock == .horizontal
            lock = .none
            if was { eatMomentum = true; finish(); return nil }
            return e
        }
        if lock == .none {
            let dx = abs(e.scrollingDeltaX), dy = abs(e.scrollingDeltaY)
            guard dx + dy > 1.5 else { return e }
            if dx > dy * 1.3, let h = hoveredId, handlers[h] != nil {
                lock = .horizontal; activeId = h; offset = 0
            } else {
                lock = .vertical
            }
        }
        guard lock == .horizontal else { return e }
        move(to: offset + e.scrollingDeltaX)
        return nil
    }

    private var crossed = false
    func move(to x: CGFloat) {
        offset = rubber(min(0, x))
        let past = -offset > Self.threshold
        if past != crossed {
            crossed = past
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
    }

    /// resiste um pouco depois do limite
    private func rubber(_ x: CGFloat) -> CGFloat {
        let lim: CGFloat = 220
        return x < -lim ? -lim - (-x - lim) * 0.25 : x
    }

    func finish() {
        guard let id = activeId else { return }
        if -offset > Self.threshold, let act = handlers[id] {
            withAnimation(.easeIn(duration: 0.18)) { offset = -420 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.17) {
                MainActor.assumeIsolated {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { act() }
                    self.activeId = nil; self.offset = 0; self.crossed = false
                }
            }
        } else {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) { offset = 0 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                MainActor.assumeIsolated { if self.offset == 0 { self.activeId = nil } }
            }
            crossed = false
        }
    }
}

struct SwipeRow<Content: View>: View {
    let id: String
    let p: Pal
    let onConclude: () -> Void
    @ViewBuilder var content: () -> Content
    @ObservedObject private var t = SwipeTracker.shared

    private var x: CGFloat { t.activeId == id ? t.offset : 0 }
    private var progress: CGFloat { min(1, -x / SwipeTracker.threshold) }
    private var past: Bool { -x > SwipeTracker.threshold }

    var body: some View {
        ZStack(alignment: .trailing) {
            if x < 0 {
                RoundedRectangle(cornerRadius: 14).fill(p.ok.opacity(past ? 1 : 0.35 + 0.5 * progress))
                HStack(spacing: 6) {
                    Image(systemName: "checkmark").font(.system(size: 13, weight: .bold))
                        .scaleEffect(past ? 1.15 : 0.7 + 0.3 * progress)
                    Text("Concluir").font(.system(size: 12.5, weight: .semibold))
                }
                .foregroundStyle(.white)
                .opacity(Double(progress))
                .padding(.trailing, 18)
                .animation(.spring(response: 0.25, dampingFraction: 0.6), value: past)
            }
            content().offset(x: x)
        }
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .onHover { h in
            if h { t.hoveredId = id } else if t.hoveredId == id { t.hoveredId = nil }
        }
        .onAppear { t.handlers[id] = onConclude }
        .onDisappear { if t.handlers[id] != nil, t.activeId != id { t.handlers[id] = nil } }
        .gesture(
            DragGesture(minimumDistance: 12)
                .onChanged { g in
                    guard abs(g.translation.width) > abs(g.translation.height) else { return }
                    t.handlers[id] = onConclude
                    t.activeId = id
                    t.move(to: g.translation.width)
                }
                .onEnded { _ in if t.activeId == id { t.finish() } }
        )
    }
}
