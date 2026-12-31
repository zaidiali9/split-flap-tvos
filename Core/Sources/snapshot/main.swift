// Renders demo frames to PNG on a Mac and times them.
// Usage: swift run -c release snapshot <output folder>
import CoreGraphics
import Foundation
import ImageIO
import Metal
import SplitFlapCore
import UniformTypeIdentifiers

let folder = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? ".", isDirectory: true)
guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else {
    fatalError("Metal is not available")
}
let renderer = try BoardRenderer(device: device)

func makeTarget(_ width: Int, _ height: Int) -> MTLTexture {
    let descriptor = MTLTextureDescriptor.texture2DDescriptor(
        pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
    descriptor.usage = .renderTarget
    descriptor.storageMode = .shared
    return device.makeTexture(descriptor: descriptor)!
}

@MainActor func render(_ engine: FlipEngine, at now: Double, to target: MTLTexture) -> (cpu: Double, gpu: Double) {
    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = target
    pass.colorAttachments[0].loadAction = .clear
    pass.colorAttachments[0].storeAction = .store
    pass.colorAttachments[0].clearColor = BoardRenderer.background
    let commands = queue.makeCommandBuffer()!
    let start = CFAbsoluteTimeGetCurrent()
    renderer.encode(engine, at: now, size: SIMD2(Float(target.width), Float(target.height)), pass: pass, into: commands)
    let cpu = CFAbsoluteTimeGetCurrent() - start
    commands.commit()
    commands.waitUntilCompleted()
    return (cpu, commands.gpuEndTime - commands.gpuStartTime)
}

func image(of texture: MTLTexture) -> CGImage {
    let bytesPerRow = texture.width * 4
    var pixels = [UInt8](repeating: 0, count: bytesPerRow * texture.height)
    texture.getBytes(&pixels, bytesPerRow: bytesPerRow,
                     from: MTLRegionMake2D(0, 0, texture.width, texture.height), mipmapLevel: 0)
    let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
    return pixels.withUnsafeMutableBytes { buffer in
        CGContext(data: buffer.baseAddress, width: texture.width, height: texture.height, bitsPerComponent: 8,
                  bytesPerRow: bytesPerRow, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info)!.makeImage()!
    }
}

func save(_ texture: MTLTexture, as name: String) {
    let url = folder.appendingPathComponent(name)
    let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image(of: texture), nil)
    guard CGImageDestinationFinalize(destination) else { fatalError("Could not write \(url.path)") }
}

let hd = makeTarget(1920, 1080), uhd = makeTarget(3840, 2160)
for (index, board) in Board.samples.enumerated() {
    var engine = FlipEngine(count: Board.count, seed: 7)
    engine.show(board.faces, at: 0, animated: false)
    _ = render(engine, at: 0, to: hd)
    save(hd, as: "board-\(index + 1).png")
}

var engine = FlipEngine(count: Board.count, seed: 7)
engine.show(Board.samples[3].faces, at: 0, animated: false)
engine.show(Board.samples[4].faces, at: 0)
engine.advance(to: 0.5)
_ = render(engine, at: 0.5, to: uhd)
save(uhd, as: "cascade-4k.png")

// All 192 flaps moving, one frame every 1/60 s.
for (name, target) in [("1080p", hd), ("4K", uhd)] {
    var cpu: [Double] = [], gpu: [Double] = []
    var engine = FlipEngine(count: Board.count, seed: 7)
    engine.show(Board.samples[3].faces, at: 0, animated: false)
    for round in 0..<8 {
        let start = Double(round) * 2
        engine.show(Board.samples[round % 2 == 0 ? 4 : 3].faces, at: start)
        for frame in 0..<60 {
            let now = start + Double(frame) / 60
            engine.advance(to: now)
            let time = render(engine, at: now, to: target)
            cpu.append(time.cpu * 1000)
            gpu.append(time.gpu * 1000)
        }
    }
    cpu.sort(); gpu.sort()
    print(String(format: "%@ on %@: CPU median %.2f ms, worst %.2f ms. GPU median %.2f ms, worst %.2f ms. Budget 16.67 ms.",
                 name, device.name, cpu[cpu.count / 2], cpu.last!, gpu[gpu.count / 2], gpu.last!))
}

// A short looping preview for the README.
@MainActor func savePreview(as name: String) {
    let target = makeTarget(960, 540)
    let boards = [Board.samples[0], Board.samples[1], Board.samples[2], Board.samples[0]]
    let framesPerSecond = 25, secondsPerBoard = 2.4
    let framesPerBoard = Int(secondsPerBoard * Double(framesPerSecond))
    let url = folder.appendingPathComponent(name)
    let total = (boards.count - 1) * framesPerBoard
    let gif = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, total, nil)!
    let loop = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]]
    CGImageDestinationSetProperties(gif, loop as CFDictionary)
    let delay = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 1 / Double(framesPerSecond)]]

    var engine = FlipEngine(count: Board.count, seed: 7)
    engine.show(boards[0].faces, at: 0, animated: false)
    for (index, board) in boards.dropFirst().enumerated() {
        let start = Double(index) * secondsPerBoard
        engine.show(board.faces, at: start)
        for frame in 0..<framesPerBoard {
            let now = start + Double(frame) / Double(framesPerSecond)
            engine.advance(to: now)
            _ = render(engine, at: now, to: target)
            CGImageDestinationAddImage(gif, image(of: target), delay as CFDictionary)
        }
    }
    guard CGImageDestinationFinalize(gif) else { fatalError("Could not write \(url.path)") }
}
savePreview(as: "preview.gif")
