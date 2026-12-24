import CoreText
import MorningCore
import UIKit

/// Facts for the visit on one or more pages. Letter in the US, A4 elsewhere.
@MainActor
enum VisitPDF {
    static func write(_ s: VisitSummary, country: LeafletCountry) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Report", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("First-Sip-\(s.to).pdf")
        try render(s, country: country).write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }

    static func text(_ s: VisitSummary, country: LeafletCountry) -> [(heading: String?, line: String)] {
        var out: [(String?, String)] = []
        out.append((String(localized: "Tablet log"), "\(Fmt.day(s.from)) – \(Fmt.day(s.to))"))
        out.append((nil, String(localized: "Days taken: \(s.taken)")))
        out.append((nil, String(localized: "Days skipped: \(s.skipped)")))
        out.append((nil, String(localized: "Days not logged: \(s.notLogged)")))
        out.append((nil, String(localized: "Days with calcium or iron closer than the wait: \(s.closeMinerals)")))
        for (i, p) in s.doses.enumerated() {
            out.append((i == 0 ? String(localized: "Dose") : nil, "\(Fmt.day(p.from)): \(Fmt.schedule(p.schedule, country))"))
        }
        for (i, l) in s.labs.enumerated() {
            var line = "\(Fmt.day(l.day)): \(Fmt.lab(l.kind)) \(Fmt.number(l.value)) \(l.unit)"
            if let low = l.low, let high = l.high { line += " (" + String(localized: "Lab range \(Fmt.number(low)) to \(Fmt.number(high))") + ")" }
            out.append((i == 0 ? String(localized: "Blood tests, as entered from the lab report") : nil, line))
        }
        return out
    }

    static func render(_ s: VisitSummary, country: LeafletCountry) -> Data {
        let page = country == .us ? CGRect(x: 0, y: 0, width: 612, height: 792) : CGRect(x: 0, y: 0, width: 595, height: 842)
        let body: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 12), .foregroundColor: UIColor.black]
        let head: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 14), .foregroundColor: UIColor.black]
        let title: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 22), .foregroundColor: UIColor.black]
        let all = NSMutableAttributedString(string: String(localized: "Levothyroxine: summary for the visit") + "\n", attributes: title)
        for part in text(s, country: country) {
            if let h = part.heading { all.append(NSAttributedString(string: "\n\(h)\n", attributes: head)) }
            all.append(NSAttributedString(string: part.line + "\n", attributes: body))
        }
        all.append(NSAttributedString(string: "\n" + String(localized: "Entered by the user in First Sip. Not a medical assessment.") + "\n", attributes: body))

        let setter = CTFramesetterCreateWithAttributedString(all)
        let box = page.insetBy(dx: 54, dy: 54)
        return UIGraphicsPDFRenderer(bounds: page).pdfData { ctx in
            var start = 0
            while start < all.length {
                ctx.beginPage()
                let cg = ctx.cgContext
                cg.textMatrix = .identity
                cg.translateBy(x: 0, y: page.height)
                cg.scaleBy(x: 1, y: -1)
                let frame = CTFramesetterCreateFrame(setter, CFRange(location: start, length: 0), CGPath(rect: box, transform: nil), nil)
                CTFrameDraw(frame, cg)
                let shown = CTFrameGetVisibleStringRange(frame).length
                if shown == 0 { break }
                start += shown
            }
        }
    }
}
