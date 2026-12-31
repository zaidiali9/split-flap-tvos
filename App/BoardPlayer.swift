import Observation
import QuartzCore
import SplitFlapCore

/// Chooses which board is showing and measures how smoothly it got there.
@MainActor
@Observable
final class BoardPlayer {
    var showsStats = false
    private(set) var stats = FrameStats()

    @ObservationIgnored private(set) var engine = FlipEngine(count: Board.count)
    @ObservationIgnored private var index = 0
    @ObservationIgnored private var running = FrameStats()
    @ObservationIgnored private var lastFrame: CFTimeInterval?
    @ObservationIgnored private var lastChange: CFTimeInterval = 0

    /// Called when there is something new to draw, so the view can stop drawing when idle.
    @ObservationIgnored var needsDisplay: () -> Void = {}

    init() {
        // The first board appears without a cascade.
        engine.show(Board.samples[0].faces, at: 0, animated: false)
    }

    func step(by offset: Int) {
        let count = Board.samples.count
        index = (index + offset + count) % count
        let now = CACurrentMediaTime()
        engine.show(Board.samples[index].faces, at: now)
        running = FrameStats()
        lastFrame = nil
        lastChange = now
        needsDisplay()
    }

    /// Moves to the next board every eight seconds unless the remote was just used.
    func cycle() async {
        lastChange = CACurrentMediaTime()
        while !Task.isCancelled {
            let wait = lastChange + 8 - CACurrentMediaTime()
            if wait > 0 {
                try? await Task.sleep(for: .seconds(wait))
            } else {
                step(by: 1)
            }
        }
    }

    /// Advances the cascade to the time this frame will be shown.
    /// Returns false once every flap has settled.
    func advance(to now: CFTimeInterval, frameInterval: CFTimeInterval) -> Bool {
        if let lastFrame { running.record(gap: now - lastFrame, expected: frameInterval) }
        lastFrame = now
        engine.advance(to: now)
        if engine.isMoving { return true }
        stats = running
        lastFrame = nil
        return false
    }
}

struct FrameStats {
    private(set) var frames = 0
    private(set) var dropped = 0
    private(set) var longestGap: CFTimeInterval = 0

    mutating func record(gap: CFTimeInterval, expected: CFTimeInterval) {
        frames += 1
        longestGap = max(longestGap, gap)
        dropped += max(0, Int((gap / expected).rounded()) - 1)
    }
}
