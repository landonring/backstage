import AppKit

/// Artwork for the single status item: a thin divider line followed by the eye.
///
/// The line marks where the hidden section begins — everything to its left is what
/// disappears. Drawing it inside the eye's own item (rather than as a second status
/// item) means the marker can never be separated from the control: they move
/// together when dragged, and a stretched item cannot push a line that lives inside
/// it off the bar.
///
/// When the bar is collapsed the item covers the whole status area, so the line and
/// glyph are drawn against the item's right end, the one place an item's position
/// stays put while it grows.
enum StatusItemArtwork {

    static let glyphSide: CGFloat = 18
    static let lineWidth: CGFloat = 1
    static let lineGap: CGFloat = 4
    static let height: CGFloat = 22

    private static let edgeInset: CGFloat = 3

    /// Width of the expanded item: padding, line, gap, glyph.
    static var expandedWidth: CGFloat {
        edgeInset + lineWidth + lineGap + glyphSide + edgeInset
    }

    static func expandedImage(_ symbolName: String) -> NSImage {
        let size = NSSize(width: expandedWidth, height: height)

        let image = NSImage(size: size, flipped: false) { rect in
            drawLine(in: rect, atX: edgeInset)
            drawGlyph(symbolName, in: rect, atX: rect.maxX - glyphSide - edgeInset)
            return true
        }

        image.isTemplate = true
        return image
    }

    /// A template image `width` points wide whose only opaque pixels are the divider
    /// line and the glyph, both against its right end.
    static func collapsedImage(symbolName: String, width: CGFloat, height: CGFloat = height) -> NSImage {
        let minimum = edgeInset + glyphSide + lineGap + lineWidth + edgeInset
        let size = NSSize(width: max(width, minimum), height: height)

        let image = NSImage(size: size, flipped: false) { rect in
            let glyphX = rect.maxX - glyphSide - edgeInset
            drawLine(in: rect, atX: glyphX - lineGap - lineWidth)
            drawGlyph(symbolName, in: rect, atX: glyphX)
            return true
        }

        image.isTemplate = true
        return image
    }

    // MARK: - Drawing

    private static func drawGlyph(_ symbolName: String, in rect: NSRect, atX x: CGFloat) {
        guard let glyph = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) else {
            return
        }
        glyph.isTemplate = true
        glyph.draw(in: NSRect(x: x, y: rect.midY - glyphSide / 2, width: glyphSide, height: glyphSide))
    }

    private static func drawLine(in rect: NSRect, atX x: CGFloat) {
        let lineHeight = min(rect.height - 8, 13)
        NSColor.black.setFill()
        NSBezierPath(rect: NSRect(
            x: x,
            y: rect.midY - lineHeight / 2,
            width: lineWidth,
            height: lineHeight
        )).fill()
    }
}
