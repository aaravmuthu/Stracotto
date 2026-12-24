import AppKit
// Composes the README pictures from `Stracotto --snapshot <dir>` output.
//   swift tools/readme-images.swift <snapshot dir> docs/images [screenshot of the History page] [screenshot of the Dashboard]
let args = CommandLine.arguments
guard args.count >= 3 else { print("usage: readme-images.swift <snapshot dir> <output dir> [history png] [dashboard png]"); exit(1) }

func load(_ path: String) -> NSBitmapImageRep {
    guard let data = FileManager.default.contents(atPath: path), let rep = NSBitmapImageRep(data: data) else { print("can't read \(path)"); exit(1) }
    return rep
}
func shot(_ name: String) -> NSBitmapImageRep { load("\(args[1])/\(name).png") }

/// Draws on the braise-red backdrop with an amber glow rising from the bottom.
func canvas(_ name: String, _ w: CGFloat, _ h: CGFloat, _ draw: () -> Void) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(w), pixelsHigh: Int(h), bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = context
    context.imageInterpolation = .high
    NSGradient(starting: NSColor(srgbRed: 0.14, green: 0.06, blue: 0.05, alpha: 1), ending: NSColor(srgbRed: 0.50, green: 0.15, blue: 0.11, alpha: 1))!
        .draw(in: NSRect(x: 0, y: 0, width: w, height: h), angle: 90)
    NSGradient(starting: NSColor(srgbRed: 0.60, green: 0.36, blue: 0.10, alpha: 0.85), ending: NSColor(srgbRed: 0.60, green: 0.36, blue: 0.10, alpha: 0))!
        .draw(fromCenter: NSPoint(x: w / 2, y: 0), radius: 0, toCenter: NSPoint(x: w / 2, y: 0), radius: w * 0.38, options: [])
    draw()
    context.flushGraphics()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(args[2])/\(name).png"))
}

/// One image, rounded, with a drop shadow. `crop` is in pixels from the top-left.
func place(_ image: NSBitmapImageRep, in rect: NSRect, radius: CGFloat, crop: NSRect? = nil) {
    let shape = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = .black.withAlphaComponent(0.55); shadow.shadowBlurRadius = 46; shadow.shadowOffset = NSSize(width: 0, height: -18)
    shadow.set()
    NSColor(white: 0.115, alpha: 1).setFill(); shape.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGraphicsContext.saveGraphicsState()
    shape.addClip()
    let c = crop ?? NSRect(x: 0, y: 0, width: image.pixelsWide, height: image.pixelsHigh)
    let cg = image.cgImage!.cropping(to: c)!
    NSGraphicsContext.current!.cgContext.interpolationQuality = .high
    NSGraphicsContext.current!.cgContext.draw(cg, in: rect)
    NSGraphicsContext.restoreGraphicsState()
    NSColor.white.withAlphaComponent(0.14).setStroke(); shape.lineWidth = 2; shape.stroke()
}

/// Images side by side at one scale, centred, aligned along their tops.
func row(_ names: [String], width: CGFloat, gap: CGFloat, canvas size: NSSize) {
    let images = names.map(shot)
    let heights = images.map { width * CGFloat($0.pixelsHigh) / CGFloat($0.pixelsWide) }
    let top = size.height - (size.height - heights.max()!) / 2
    var x = (size.width - width * CGFloat(names.count) - gap * CGFloat(names.count - 1)) / 2
    for (image, h) in zip(images, heights) {
        place(image, in: NSRect(x: x, y: top - h, width: width, height: h), radius: width * 0.045)
        x += width + gap
    }
}

canvas("hero", 2400, 1500) { row(["charging", "battery"], width: 740, gap: 170, canvas: NSSize(width: 2400, height: 1500)) }
canvas("states", 2400, 1400) { row(["live", "draining", "low"], width: 640, gap: 110, canvas: NSSize(width: 2400, height: 1400)) }
canvas("power-flow", 2400, 900) {
    let crop = NSRect(x: 0, y: 316, width: 760, height: 402), w: CGFloat = 1080, h = w * crop.height / crop.width
    for (i, name) in ["battery", "charging"].enumerated() {
        place(shot(name), in: NSRect(x: 90 + CGFloat(i) * (w + 60), y: (900 - h) / 2, width: w, height: h), radius: 44, crop: crop)
    }
}
canvas("welcome", 2400, 510) {
    let images = (0..<5).map { shot("onboarding-\($0)") }, w = CGFloat(2400 - 4 * 6) / 5
    for (i, image) in images.enumerated() {
        let h = w * CGFloat(image.pixelsHigh) / CGFloat(image.pixelsWide)
        image.draw(in: NSRect(x: CGFloat(i) * (w + 6), y: (510 - h) / 2, width: w, height: h))
    }
}
canvas("menubar", 2400, 520) {
    let images = ["menubar-charging", "menubar-paused", "menubar-battery-low", "menubar-timer-charging", "menubar-timer-battery"].map(shot)
    let h: CGFloat = 156, widths = images.map { h * CGFloat($0.pixelsWide) / CGFloat($0.pixelsHigh) }, gap: CGFloat = 104
    var x = (2400 - widths.reduce(0, +) - gap * 4) / 2
    for (image, w) in zip(images, widths) { place(image, in: NSRect(x: x, y: (520 - h) / 2, width: w, height: h), radius: 26); x += w + gap }
}
for (name, i) in [("history", 3), ("window", 4)] where args.count > i {
    canvas(name, 2400, 1500) {
        let image = load(args[i]), w: CGFloat = 1780, h = w * CGFloat(image.pixelsHigh) / CGFloat(image.pixelsWide)
        place(image, in: NSRect(x: (2400 - w) / 2, y: (1500 - h) / 2, width: w, height: h), radius: 46)
    }
}
