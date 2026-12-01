import AppKit

/// Artwork for the two status items.
///
/// Neither image is ever stretched. An earlier design inflated the eye's own item
/// to 5,000pt, and macOS saves that inflated geometry as the item's preferred
/// position — which parks the item off the left edge of the screen afterwards. The
/// item that stretches now carries only the divider, and never the control.
enum StatusItemArtwork {

    /// Wide enough to be a comfortable ⌘-drag target, while drawing a hairlines.
    static let dividerWidth: CGFloat = 9
    static let eyeWidth: CGFloat = 24
    static let glyphSide: CGFloat = 18
    static let height: CGFloat = 22

    static func dividerImage(visible: Bool = true) -> NSImage {
        let size = NSSize(width: dividerWidth, height: height)

        let image = NSImage(size: size, flipped: false) { rect in
            guard visible else { return true }
            let lineHeight = min(rect.height - 6, 14)
            NSColor.black.setFill()
            NSBezierPath(rect: NSRect(
                x: rect.midX - 0.5,
                y: rect.midY - lineHeight / 2,
                width: 1,
                height: lineHeight
            )).fill()
            return true
        }

        image.isTemplate = true
        return image
    }

    static func eyeImage(_ symbolName: String) -> NSImage? {
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
        image?.isTemplate = true
        return image
    }
}
