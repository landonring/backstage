import AppKit

/// Artwork for the single status item.
///
/// When the bar is collapsed the item is stretched to cover the whole status
/// area. A status item's button centres its image, which would put the glyph
/// thousands of points off the left edge of the screen. Instead of relying on
/// button alignment, the collapsed artwork is a transparent strip exactly as
/// wide as the item with the glyph drawn against its right end — so the eye
/// stays at the one place an item's position is stable while it grows.
enum StatusItemArtwork {

    static func symbolImage(_ symbolName: String) -> NSImage? {
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
        image?.isTemplate = true
        return image
    }

    /// A template image `width` points wide whose only opaque pixels are the
    /// glyph, inside the rightmost `glyphInset` points.
    static func collapsedImage(symbolName: String, width: CGFloat, height: CGFloat = 22) -> NSImage {
        let size = NSSize(width: max(width, glyphSide + 2), height: height)

        let image = NSImage(size: size, flipped: false) { rect in
            guard let glyph = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) else {
                return false
            }
            glyph.isTemplate = true

            let side = self.glyphSide
            let glyphRect = NSRect(
                x: rect.maxX - side - 4,
                y: rect.midY - side / 2,
                width: side,
                height: side
            )
            glyph.draw(in: glyphRect)
            return true
        }

        image.isTemplate = true
        return image
    }

    /// Width of the drawn glyph, and therefore how much space it needs at the
    /// right end of the collapsed strip.
    static let glyphSide: CGFloat = 18
}
