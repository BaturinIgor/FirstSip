import SwiftUI

/// Colors shared by the app and the widgets. "First light on a table": petrol and morning yellow.
enum Palette {
    static let page = pair(0xF4F6F8, 0x0D151C)
    static let card = pair(0xFFFFFF, 0x18232D)
    static let text = pair(0x14222E, 0xEEF3F7)
    static let soft = pair(0x3D4D5A, 0xB4C2CD)
    static let outline = pair(0x7C8D9B, 0x6B7E8D)
    static let action = pair(0x0B5C7A, 0x74C3E0)
    static let onAction = pair(0xFFFFFF, 0x0D151C)
    /// The light that fills a lane. Text on it uses `text`.
    static let light = pair(0xEDC45A, 0x5C4A14)
    static let lightEdge = pair(0xB98A00, 0xF2C75C)
    static let note = pair(0xFBF1D3, 0x2E2A1A)
    static let onNote = pair(0x5E4300, 0xF2C75C)

    private static func pair(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? ui(dark) : ui(light) })
    }

    private static func ui(_ hex: UInt32) -> UIColor {
        UIColor(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

/// Light entering from the left. The leading edge is a shallow arc, like light crossing a table.
struct LightFill: Shape {
    /// 0 empty, 1 full.
    var fraction: Double

    var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let f = min(1, max(0, fraction))
        guard f > 0 else { return p }
        if f >= 1 { p.addRect(rect); return p }
        let bulge = min(18, rect.height * 0.25)
        let x = rect.minX + (rect.width + bulge) * f - bulge
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: x, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: x, y: rect.maxY), control: CGPoint(x: x + bulge * 2, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

enum Clock {
    static func time(_ d: Date) -> String { d.formatted(date: .omitted, time: .shortened) }
}
