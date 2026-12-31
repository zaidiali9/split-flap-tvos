import Metal
import simd

/// Draws the whole board with a single instanced draw call.
///
/// Each flap is three leaves: the next face's top half, the current face's bottom half,
/// and the leaf that is falling between them.
@MainActor
public final class BoardRenderer {
    /// Must match `Leaf` in the shader.
    private struct Leaf {
        var tile: SIMD4<Float>
        var glyph: SIMD4<Float>
        var fill: SIMD4<Float>
        var ink: SIMD4<Float>
        var side: Float
        var angle: Float
        var hasGlyph: Float
        var shade: Float
    }

    public static let background = MTLClearColor(red: 0.035, green: 0.04, blue: 0.05, alpha: 1)
    private static let framesInFlight = 3
    private static let flapFill = SIMD4<Float>(0.115, 0.125, 0.15, 1)
    private static let textInk = SIMD4<Float>(0.96, 0.95, 0.91, 1)
    private static let emojiInk = SIMD4<Float>(0, 0, 0, -1)

    private let device: MTLDevice
    private let pipeline: MTLRenderPipelineState
    private let buffers: [MTLBuffer]
    private let available = DispatchSemaphore(value: framesInFlight)
    private var frame = 0
    private var atlas: GlyphAtlas?

    public enum SetupError: Error { case outOfMemory }

    public init(device: MTLDevice, pixelFormat: MTLPixelFormat = .bgra8Unorm) throws {
        self.device = device
        let length = MemoryLayout<Leaf>.stride * Board.count * 3
        buffers = (0..<BoardRenderer.framesInFlight).compactMap { _ in
            device.makeBuffer(length: length, options: .storageModeShared)
        }
        let descriptor = MTLRenderPipelineDescriptor()
        let color = descriptor.colorAttachments[0]!
        color.pixelFormat = pixelFormat
        color.isBlendingEnabled = true
        color.sourceRGBBlendFactor = .one
        color.sourceAlphaBlendFactor = .one
        color.destinationRGBBlendFactor = .oneMinusSourceAlpha
        color.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        let library = try device.makeLibrary(source: shaderSource, options: nil)
        descriptor.vertexFunction = library.makeFunction(name: "leafVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "leafFragment")
        pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        guard buffers.count == BoardRenderer.framesInFlight else { throw SetupError.outOfMemory }
    }

    /// Encodes one frame. `size` is in pixels, so text is drawn at native resolution.
    public func encode(
        _ engine: FlipEngine, at now: Double, size: SIMD2<Float>,
        pass: MTLRenderPassDescriptor, into commands: MTLCommandBuffer
    ) {
        let layout = BoardLayout(size: size)
        guard layout.tile.x >= 1, layout.tile.y >= 1, let atlas = atlas(for: layout) else { return }

        available.wait()
        commands.addCompletedHandler { [available] _ in available.signal() }

        frame = (frame + 1) % BoardRenderer.framesInFlight
        let buffer = buffers[frame]
        let leaves = buffer.contents().bindMemory(to: Leaf.self, capacity: Board.count * 3)
        var moving = Board.count * 2

        // Falling leaves go last in the buffer so they are drawn over the still ones.
        for index in 0..<Board.count {
            let pose = engine.pose(of: index, at: now)
            let tile = layout.tile(at: index)
            let isFlipping = pose.progress > 0
            leaves[index * 2] = leaf(isFlipping ? pose.next : pose.current, side: 0, tile: tile, atlas: atlas)
            leaves[index * 2 + 1] = leaf(pose.current, side: 1, tile: tile, atlas: atlas)
            guard isFlipping else { continue }

            // Eased so the leaf accelerates as it falls.
            let fall = Float(pose.progress * pose.progress) * .pi
            let isUpper = fall < .pi / 2
            let angle = isUpper ? fall : .pi - fall
            leaves[moving] = leaf(
                isUpper ? pose.current : pose.next, side: isUpper ? 0 : 1, tile: tile, atlas: atlas,
                angle: angle, shade: 1 - 0.45 * sin(angle)
            )
            moving += 1
        }

        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        var viewport = size
        encoder.setRenderPipelineState(pipeline)
        encoder.setVertexBuffer(buffer, offset: 0, index: 0)
        encoder.setVertexBytes(&viewport, length: MemoryLayout<SIMD2<Float>>.size, index: 1)
        encoder.setFragmentBuffer(buffer, offset: 0, index: 0)
        encoder.setFragmentTexture(atlas.texture, index: 0)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: moving)
        encoder.endEncoding()
    }

    private func leaf(
        _ face: Face, side: Float, tile: SIMD4<Float>, atlas: GlyphAtlas, angle: Float = 0, shade: Float = 1
    ) -> Leaf {
        var leaf = Leaf(
            tile: tile, glyph: .zero, fill: BoardRenderer.flapFill, ink: BoardRenderer.textInk,
            side: side, angle: angle, hasGlyph: 0, shade: shade
        )
        switch face {
        case .blank:
            break
        case .block(let color):
            leaf.fill = color.rgba
        case .character(let character), .emoji(let character):
            if case .emoji = face { leaf.ink = BoardRenderer.emojiInk }
            if let coordinates = atlas.coordinates(for: character) {
                leaf.glyph = coordinates
                leaf.hasGlyph = 1
            }
        }
        return leaf
    }

    private func atlas(for layout: BoardLayout) -> GlyphAtlas? {
        let width = Int(layout.tile.x.rounded()), height = Int(layout.tile.y.rounded())
        if atlas?.slotWidth != width || atlas?.slotHeight != height {
            atlas = GlyphAtlas(device: device, tileWidth: width, tileHeight: height)
        }
        return atlas
    }
}

/// Everything is a proportion of the board width, so 1080p and 4K look the same.
struct BoardLayout {
    let tile: SIMD2<Float>
    private let origin: SIMD2<Float>
    private let gap: Float

    init(size: SIMD2<Float>) {
        let width = min(size.x, size.y * 16 / 9)
        let board = SIMD2(width, width * 9 / 16) * 0.955
        gap = width * 0.0036
        origin = (size - board) / 2
        let grid = SIMD2(Float(Board.columns), Float(Board.rows))
        tile = (board - gap * (grid - 1)) / grid
    }

    func tile(at index: Int) -> SIMD4<Float> {
        let position = SIMD2(Float(index % Board.columns), Float(index / Board.columns))
        let corner = origin + position * (tile + gap)
        return SIMD4(corner.x, corner.y, tile.x, tile.y)
    }
}

private extension BlockColor {
    var rgba: SIMD4<Float> {
        switch self {
        case .coral: SIMD4(0.93, 0.36, 0.33, 1)
        case .amber: SIMD4(0.96, 0.68, 0.22, 1)
        case .lime: SIMD4(0.55, 0.76, 0.29, 1)
        case .teal: SIMD4(0.10, 0.62, 0.58, 1)
        case .sky: SIMD4(0.27, 0.58, 0.90, 1)
        case .plum: SIMD4(0.56, 0.36, 0.72, 1)
        }
    }
}
