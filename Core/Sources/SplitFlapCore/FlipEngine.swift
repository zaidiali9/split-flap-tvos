/// Moves every flap from what it shows now to what it should show.
///
/// The engine knows nothing about drawing. It is driven by timestamps, so a late frame
/// never slows a cascade down: the next frame simply lands further along.
public struct FlipEngine {
    public struct Timing: Sendable {
        /// Seconds for one flip. Each flip picks its own value, which creates the ripple.
        public var flipDuration: ClosedRange<Double> = 0.08...0.13
        /// Each flap waits up to this long before its first flip.
        public var startSpread: Double = 0.18
        /// Longer journeys skip characters so no flap needs more flips than this.
        public var maxFlips = 9
        public init() {}
    }

    /// One flap as it should be drawn. `progress` runs from 0 to 1 between the two faces.
    public struct Pose: Equatable, Sendable {
        public var current: Face
        public var next: Face
        public var progress: Double
    }

    private struct Flap {
        var current: Face = .blank
        var next: Face = .blank
        var target: Face = .blank
        var stride = 1
        var start = 0.0
        var duration = 0.1
        var isMoving = false
    }

    private var flaps: [Flap]
    private var random: SplitMix64
    private let timing: Timing

    public init(count: Int, timing: Timing = Timing(), seed: UInt64 = .random(in: 1...UInt64.max)) {
        flaps = Array(repeating: Flap(), count: count)
        random = SplitMix64(state: seed)
        self.timing = timing
    }

    public var isMoving: Bool { flaps.contains { $0.isMoving } }

    /// Sets a new board. Flaps already in motion finish their current flip and then head
    /// for the new target from there, so nothing snaps back or restarts.
    public mutating func show(_ faces: [Face], at now: Double, animated: Bool = true) {
        precondition(faces.count == flaps.count, "Expected \(flaps.count) faces, got \(faces.count)")
        if animated { advance(to: now) }

        for index in flaps.indices {
            flaps[index].target = faces[index]
            if !animated {
                flaps[index].current = faces[index]
                flaps[index].next = faces[index]
                flaps[index].isMoving = false
            } else if flaps[index].isMoving {
                flaps[index].stride = stride(from: flaps[index].next, to: faces[index])
            } else if flaps[index].current != faces[index] {
                flaps[index].stride = stride(from: flaps[index].current, to: faces[index])
                beginFlip(index, at: now + .random(in: 0...timing.startSpread, using: &random))
            }
        }
    }

    /// Moves every flap forward to `now`.
    public mutating func advance(to now: Double) {
        for index in flaps.indices {
            while flaps[index].isMoving, now >= flaps[index].start + flaps[index].duration {
                let landed = flaps[index].start + flaps[index].duration
                flaps[index].current = flaps[index].next
                if flaps[index].current == flaps[index].target {
                    flaps[index].isMoving = false
                } else {
                    beginFlip(index, at: landed)
                }
            }
        }
    }

    public func pose(of index: Int, at now: Double) -> Pose {
        let flap = flaps[index]
        guard flap.isMoving else { return Pose(current: flap.current, next: flap.current, progress: 0) }
        let progress = min(max((now - flap.start) / flap.duration, 0), 1)
        return Pose(current: flap.current, next: flap.next, progress: progress)
    }

    private mutating func beginFlip(_ index: Int, at start: Double) {
        flaps[index].next = step(from: flaps[index].current, to: flaps[index].target, stride: flaps[index].stride)
        flaps[index].start = start
        flaps[index].duration = .random(in: timing.flipDuration, using: &random)
        flaps[index].isMoving = true
    }

    /// Color blocks and emoji aren't on the drum, so flaps go straight to and from them.
    private func step(from current: Face, to target: Face, stride: Int) -> Face {
        guard let from = current.drumIndex, let to = target.drumIndex else { return target }
        let distance = forwardDistance(from, to)
        return Face(drumIndex: (from + min(stride, distance)) % Face.drum.count)
    }

    private func stride(from current: Face, to target: Face) -> Int {
        guard let from = current.drumIndex, let to = target.drumIndex else { return 1 }
        let distance = forwardDistance(from, to)
        return max(1, (distance + timing.maxFlips - 1) / timing.maxFlips)
    }

    private func forwardDistance(_ from: Int, _ to: Int) -> Int {
        (to - from + Face.drum.count) % Face.drum.count
    }
}

/// Small seedable generator, so tests and snapshots are repeatable.
struct SplitMix64: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
