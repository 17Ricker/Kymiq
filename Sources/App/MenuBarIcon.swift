import AppKit

/// Generates matching template `NSImage` icons for the menu bar and popover header,
/// drawing an SF Symbols-style diagonal slash over `slider.horizontal.3` when disabled.
enum MenuBarIcon {
    private static let enabledImage: NSImage = renderStatusBarImage(slashed: false)
    private static let disabledImage: NSImage = renderStatusBarImage(slashed: true)

    static func statusBarImage(isEnabled: Bool) -> NSImage {
        isEnabled ? enabledImage : disabledImage
    }

    private static func renderStatusBarImage(slashed: Bool) -> NSImage {
        let canvasSize = NSSize(width: 18, height: 18)
        let image = NSImage(size: canvasSize, flipped: false) { rect in
            let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
            if let symbol = NSImage(systemSymbolName: "slider.horizontal.3", accessibilityDescription: "Kymiq")?
                .withSymbolConfiguration(config) {
                let symSize = symbol.size
                let drawRect = NSRect(
                    x: (rect.width - symSize.width) / 2.0,
                    y: (rect.height - symSize.height) / 2.0,
                    width: symSize.width,
                    height: symSize.height
                )
                symbol.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
            }

            if slashed {
                let slashPath = NSBezierPath()
                slashPath.move(to: NSPoint(x: 2.5, y: 15.5))
                slashPath.line(to: NSPoint(x: 15.5, y: 2.5))
                slashPath.lineCapStyle = .round

                if let ctx = NSGraphicsContext.current {
                    ctx.saveGraphicsState()
                    ctx.compositingOperation = .clear
                    slashPath.lineWidth = 3.2
                    NSColor.black.setStroke()
                    slashPath.stroke()
                    ctx.restoreGraphicsState()
                }

                slashPath.lineWidth = 1.6
                NSColor.black.setStroke()
                slashPath.stroke()
            }

            return true
        }
        image.isTemplate = true
        return image
    }
}
