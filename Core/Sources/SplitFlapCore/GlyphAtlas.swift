import CoreGraphics
import CoreText
import Foundation
import Metal
#if canImport(UIKit)
import UIKit
private typealias SystemFont = UIFont
#else
import AppKit
private typealias SystemFont = NSFont
#endif

/// Every character is drawn once, at the exact pixel size it will appear, into one texture.
/// Emoji are added the first time a board uses them.
final class GlyphAtlas {
    let texture: MTLTexture
    let slotWidth: Int
    let slotHeight: Int

    private static let columns = 16
    private static let rows = 12
    private var slots: [Character: Int] = [:]
    private let font: CTFont

    init?(device: MTLDevice, tileWidth: Int, tileHeight: Int) {
        slotWidth = tileWidth
        slotHeight = tileHeight
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: tileWidth * GlyphAtlas.columns,
            height: tileHeight * GlyphAtlas.rows,
            mipmapped: false
        )
        descriptor.usage = .shaderRead
        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        self.texture = texture
        let size = min(CGFloat(tileHeight) * 0.62, CGFloat(tileWidth) * 1.12)
        // The system font ships on every platform. Named fonts such as Avenir Next Condensed are
        // missing on tvOS, and Core Text swaps in another one without reporting it.
        font = SystemFont.systemFont(ofSize: size, weight: .semibold, width: .condensed) as CTFont
        for character in Face.drum.dropFirst() { _ = slot(for: character) }
    }

    /// Texture coordinates for a character as (left, top, right, bottom).
    /// Returns nil only if the atlas is full, in which case the flap is drawn blank.
    func coordinates(for character: Character) -> SIMD4<Float>? {
        guard let slot = slot(for: character) else { return nil }
        let x = Float(slot % GlyphAtlas.columns), y = Float(slot / GlyphAtlas.columns)
        let size = SIMD2(Float(GlyphAtlas.columns), Float(GlyphAtlas.rows))
        return SIMD4(x / size.x, y / size.y, (x + 1) / size.x, (y + 1) / size.y)
    }

    private func slot(for character: Character) -> Int? {
        if let slot = slots[character] { return slot }
        let slot = slots.count
        guard slot < GlyphAtlas.columns * GlyphAtlas.rows else { return nil }
        draw(character, into: slot)
        slots[character] = slot
        return slot
    }

    private func draw(_ character: Character, into slot: Int) {
        let bytesPerRow = slotWidth * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * slotHeight)
        pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress, width: slotWidth, height: slotHeight,
                bitsPerComponent: 8, bytesPerRow: bytesPerRow,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
            ) else { return }

            let isText = Face.drum.contains(character)
            let drawFont = isText ? font : CTFontCreateCopyWithAttributes(font, CGFloat(slotWidth) * 0.72, nil, nil)
            let attributes: [CFString: Any] = [
                kCTFontAttributeName: drawFont,
                kCTForegroundColorAttributeName: CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1),
            ]
            let string = CFAttributedStringCreate(nil, String(character) as CFString, attributes as CFDictionary)!
            let line = CTLineCreateWithAttributedString(string)
            let width = CTLineGetTypographicBounds(line, nil, nil, nil)
            // Text shares one baseline, so punctuation sits where it should. Emoji are centered.
            let baseline: CGFloat
            if isText {
                baseline = (CGFloat(slotHeight) - CTFontGetCapHeight(font)) / 2
            } else {
                let bounds = CTLineGetImageBounds(line, context)
                baseline = (CGFloat(slotHeight) - bounds.height) / 2 - bounds.minY
            }
            context.textPosition = CGPoint(x: (CGFloat(slotWidth) - width) / 2, y: baseline)
            CTLineDraw(line, context)
        }
        let origin = MTLOrigin(
            x: slot % GlyphAtlas.columns * slotWidth, y: slot / GlyphAtlas.columns * slotHeight, z: 0
        )
        texture.replace(
            region: MTLRegion(origin: origin, size: MTLSize(width: slotWidth, height: slotHeight, depth: 1)),
            mipmapLevel: 0, withBytes: pixels, bytesPerRow: bytesPerRow
        )
    }
}
