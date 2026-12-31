import Metal
import Testing
@testable import SplitFlapCore

@MainActor
struct BoardRendererTests {
    private static let width = 960, height = 540

    /// Draws one frame and returns its pixels as BGRA bytes.
    private func draw(_ engine: FlipEngine, at now: Double) throws -> [UInt8] {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let queue = try #require(device.makeCommandQueue())
        let renderer = try BoardRenderer(device: device)
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: Self.width, height: Self.height, mipmapped: false)
        descriptor.usage = .renderTarget
        descriptor.storageMode = .shared
        let target = try #require(device.makeTexture(descriptor: descriptor))
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        let commands = try #require(queue.makeCommandBuffer())
        renderer.encode(engine, at: now, size: SIMD2(Float(Self.width), Float(Self.height)), pass: pass, into: commands)
        commands.commit()
        commands.waitUntilCompleted()
        #expect(commands.error == nil)
        var pixels = [UInt8](repeating: 0, count: Self.width * Self.height * 4)
        target.getBytes(&pixels, bytesPerRow: Self.width * 4,
                        from: MTLRegionMake2D(0, 0, Self.width, Self.height), mipmapLevel: 0)
        return pixels
    }

    /// Brightest green value inside one flap. Text is far brighter than an empty flap.
    private func brightest(_ pixels: [UInt8], flap: Int) -> UInt8 {
        let tile = BoardLayout(size: SIMD2(Float(Self.width), Float(Self.height))).tile(at: flap)
        var result: UInt8 = 0
        for y in Int(tile.y)..<Int(tile.y + tile.w) {
            for x in Int(tile.x)..<Int(tile.x + tile.z) {
                result = max(result, pixels[(y * Self.width + x) * 4 + 1])
            }
        }
        return result
    }

    @Test func textIsDrawnOnlyWhereItBelongs() throws {
        var board = Board()
        board[3, 10] = Face("W")
        var engine = FlipEngine(count: Board.count, seed: 1)
        engine.show(board.faces, at: 0, animated: false)
        let pixels = try draw(engine, at: 0)
        for flap in 0..<Board.count {
            if flap == 3 * Board.columns + 10 {
                #expect(brightest(pixels, flap: flap) > 180)
            } else {
                #expect(brightest(pixels, flap: flap) < 80)
            }
        }
    }

    @Test func aFlipChangesThePictureOnTheWay() throws {
        var engine = FlipEngine(count: Board.count, seed: 1)
        engine.show(Board.stressA.faces, at: 0, animated: false)
        let before = try draw(engine, at: 0)
        engine.show(Board.stressB.faces, at: 0)
        engine.advance(to: 0.4)
        let during = try draw(engine, at: 0.4)
        engine.advance(to: 5)
        let after = try draw(engine, at: 5)
        #expect(before != during)
        #expect(during != after)
        #expect(before != after)
    }
}
