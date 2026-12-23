//
//  IconCanvas.swift
//  TokenWatch
//

import AppKit

/// Drawing surface for the menu bar icon renderers.
///
/// Normally exactly `lockFocus()` / `unlockFocus()`, which rasterise at the screen's own scale.
/// Inside `withPixelScale` they draw into a denser bitmap instead, so the settings preview can show
/// the real icons enlarged without them going soft. Main thread only, like `lockFocus` itself.
enum IconCanvas {
    fileprivate static var pixelScale: CGFloat?
    fileprivate static var open: [NSBitmapImageRep?] = []

    static func withPixelScale<T>(_ scale: CGFloat, _ body: () -> T) -> T {
        let previous = pixelScale
        pixelScale = scale
        defer { pixelScale = previous }
        return body()
    }
}

extension NSImage {
    func lockIconFocus() {
        guard let scale = IconCanvas.pixelScale,
              let rep = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: max(1, Int(ceil(size.width * scale))),
                pixelsHigh: max(1, Int(ceil(size.height * scale))),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
              ) else {
            IconCanvas.open.append(nil)
            lockFocus()
            return
        }
        // Points, so the drawing code keeps its own coordinates
        rep.size = size
        IconCanvas.open.append(rep)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    }

    func unlockIconFocus() {
        guard let rep = IconCanvas.open.popLast() ?? nil else {
            unlockFocus()
            return
        }
        NSGraphicsContext.current?.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()
        addRepresentation(rep)
    }
}
