import Cocoa

// 生成 macOS 应用图标：渐变圆角方块 + 白色对勾
// 输出 assets/AppIcon.iconset 各尺寸 PNG，并打包成 assets/AppIcon.icns

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconsetURL = root.appendingPathComponent("assets/AppIcon.iconset")
try? FileManager.default.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

func drawIcon(pixels: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let s = CGFloat(pixels)
    NSColor.clear.setFill()
    NSRect(x: 0, y: 0, width: s, height: s).fill()

    let inset = s * 0.085
    let rect = NSRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let radius = rect.width * 0.225
    let body = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)

    let gradient = NSGradient(starting: NSColor(srgbRed: 0.557, green: 0.796, blue: 1.0, alpha: 1),
                              ending: NSColor(srgbRed: 0.184, green: 0.455, blue: 0.753, alpha: 1))!
    gradient.draw(in: body, angle: -60)

    NSColor(white: 1, alpha: 0.18).setStroke()
    let highlight = NSBezierPath(roundedRect: rect.insetBy(dx: s * 0.006, dy: s * 0.006),
                                 xRadius: radius, yRadius: radius)
    highlight.lineWidth = s * 0.01
    highlight.stroke()

    let check = NSBezierPath()
    check.move(to: NSPoint(x: s * 0.300, y: s * 0.485))
    check.line(to: NSPoint(x: s * 0.435, y: s * 0.345))
    check.line(to: NSPoint(x: s * 0.715, y: s * 0.645))
    check.lineWidth = s * 0.085
    check.lineCapStyle = .round
    check.lineJoinStyle = .round

    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor(white: 0, alpha: 0.22)
    shadow.shadowBlurRadius = s * 0.022
    shadow.shadowOffset = NSSize(width: 0, height: -s * 0.008)
    shadow.set()
    NSColor.white.setStroke()
    check.stroke()
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024)
]

for (name, px) in specs {
    let rep = drawIcon(pixels: px)
    let data = rep.representation(using: .png, properties: [:])!
    try! data.write(to: iconsetURL.appendingPathComponent(name))
}

let icnsURL = root.appendingPathComponent("assets/AppIcon.icns")
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconsetURL.path, "-o", icnsURL.path]
try! iconutil.run()
iconutil.waitUntilExit()
print(iconutil.terminationStatus == 0 ? "图标已生成: \(icnsURL.path)" : "图标生成失败")
