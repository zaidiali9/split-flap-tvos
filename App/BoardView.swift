import Metal
import QuartzCore
import SplitFlapCore
import SwiftUI

struct BoardView: UIViewRepresentable {
    let player: BoardPlayer

    func makeUIView(context: Context) -> BoardMetalView { BoardMetalView(player: player) }
    func updateUIView(_ view: BoardMetalView, context: Context) {}
}

/// A Metal layer driven by the display's own refresh. It only draws while flaps are moving.
final class BoardMetalView: UIView {
    override class var layerClass: AnyClass { CAMetalLayer.self }
    private var metalLayer: CAMetalLayer { layer as! CAMetalLayer }

    private let player: BoardPlayer
    private let queue: MTLCommandQueue
    private let renderer: BoardRenderer
    private var displayLink: CADisplayLink?

    init(player: BoardPlayer) {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else {
            fatalError("Every supported Apple TV has Metal, so this should never happen")
        }
        self.player = player
        self.queue = queue
        do {
            renderer = try BoardRenderer(device: device)
        } catch {
            fatalError("Could not set up the board renderer: \(error)")
        }
        super.init(frame: .zero)
        metalLayer.device = device
        metalLayer.pixelFormat = .bgra8Unorm
        metalLayer.isOpaque = true
        player.needsDisplay = { [weak self] in self?.displayLink?.isPaused = false }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Not used from a storyboard") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        displayLink?.invalidate()
        displayLink = nil
        guard let window else { return }
        contentScaleFactor = window.screen.nativeScale
        let link = CADisplayLink(target: self, selector: #selector(drawFrame))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // Native pixels, so a 4K TV gets 4K text rather than an enlarged 1080p image.
        metalLayer.drawableSize = CGSize(
            width: bounds.width * contentScaleFactor, height: bounds.height * contentScaleFactor
        )
        displayLink?.isPaused = false
    }

    @objc private func drawFrame(_ link: CADisplayLink) {
        let size = metalLayer.drawableSize
        guard size.width > 0, size.height > 0,
              let drawable = metalLayer.nextDrawable(), let commands = queue.makeCommandBuffer() else { return }

        let now = link.targetTimestamp
        let isMoving = player.advance(to: now, frameInterval: link.targetTimestamp - link.timestamp)

        let pass = MTLRenderPassDescriptor()
        let color = pass.colorAttachments[0]!
        color.texture = drawable.texture
        color.loadAction = .clear
        color.storeAction = .store
        color.clearColor = BoardRenderer.background
        renderer.encode(
            player.engine, at: now, size: SIMD2(Float(size.width), Float(size.height)), pass: pass, into: commands
        )
        commands.present(drawable)
        commands.commit()

        if !isMoving { link.isPaused = true }
    }
}
