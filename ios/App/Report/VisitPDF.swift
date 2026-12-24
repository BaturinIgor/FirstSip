import CoreText
import MorningCore
import SwiftUI
import UIKit

/// Facts for the appointment as plain text on one or more pages. Letter in the US, A4 elsewhere. Free.
@MainActor
enum VisitPDF {
    static func pageSize(_ country: LeafletCountry) -> CGRect {
        country == .us ? CGRect(x: 0, y: 0, width: 612, height: 792) : CGRect(x: 0, y: 0, width: 595, height: 842)
    }

    static func write(_ s: VisitSummary, country: LeafletCountry, questions: [String] = []) throws -> URL {
        try save(render(s, country: country, questions: questions), name: "Morgentakt-\(s.to).pdf")
    }

    static func save(_ data: Data, name: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Report", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name)
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }

    static func text(_ s: VisitSummary, country: LeafletCountry, questions: [String] = []) -> [(heading: String?, line: String)] {
        var out: [(String?, String)] = []
        out.append((String(localized: "Tablet log"), "\(Fmt.day(s.from)) – \(Fmt.day(s.to))"))
        out.append((nil, String(localized: "Days taken: \(s.taken)")))
        out.append((nil, String(localized: "Days skipped: \(s.skipped)")))
        out.append((nil, String(localized: "Days not logged: \(s.notLogged)")))
        out.append((nil, String(localized: "Days with calcium or iron within the entered wait: \(s.closeMinerals)")))
        for (i, p) in s.doses.enumerated() {
            out.append((i == 0 ? String(localized: "Dose") : nil, "\(Fmt.day(p.from)): \(Fmt.schedule(p.schedule, country))"))
        }
        for (i, l) in s.labs.enumerated() {
            var line = "\(Fmt.day(l.day)): \(Fmt.lab(l.kind)) \(Fmt.number(l.value)) \(l.unit)"
            if let low = l.low, let high = l.high { line += " (" + String(localized: "Lab range \(Fmt.number(low)) to \(Fmt.number(high))") + ")" }
            out.append((i == 0 ? String(localized: "Blood tests, as entered from the lab report") : nil, line))
        }
        for (i, q) in questions.enumerated() {
            out.append((i == 0 ? String(localized: "My questions") : nil, "– \(q)"))
        }
        return out
    }

    static func render(_ s: VisitSummary, country: LeafletCountry, questions: [String] = []) -> Data {
        let page = pageSize(country)
        let body: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 12), .foregroundColor: UIColor.black]
        let head: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 14), .foregroundColor: UIColor.black]
        let title: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 22), .foregroundColor: UIColor.black]
        let all = NSMutableAttributedString(string: String(localized: "Thyroid tablet: summary for the appointment") + "\n", attributes: title)
        for part in text(s, country: country, questions: questions) {
            if let h = part.heading { all.append(NSAttributedString(string: "\n\(h)\n", attributes: head)) }
            all.append(NSAttributedString(string: part.line + "\n", attributes: body))
        }
        all.append(NSAttributedString(string: "\n" + String(localized: "Entered by the user in the Morgentakt app. Not a medical assessment.") + "\n", attributes: body))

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

/// Plus: the same facts laid out with charts. Two pages, drawn as vectors.
@MainActor
enum ChartReport {
    static func write(_ store: Store) throws -> URL {
        try VisitPDF.save(render(store), name: "Morgentakt-\(DayKey.of(Date()))-charts.pdf")
    }

    static func render(_ store: Store) throws -> Data {
        var box = VisitPDF.pageSize(store.profile.country)
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData), let pdf = CGContext(consumer: consumer, mediaBox: &box, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let size = box.size
        let pages = [AnyView(ReportFacts(store: store)), AnyView(ReportCharts(store: store))]
        for page in pages {
            let renderer = ImageRenderer(content: page.frame(width: size.width, height: size.height, alignment: .topLeading)
                .background(Color.white).environment(\.colorScheme, .light))
            renderer.proposedSize = ProposedViewSize(size)
            pdf.beginPDFPage(nil)
            renderer.render { _, draw in draw(pdf) }
            pdf.endPDFPage()
        }
        pdf.closePDF()
        return data as Data
    }
}

private struct ReportHeader: View {
    let subtitle: Text

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Thyroid tablet: summary for the appointment").font(.system(size: 20, weight: .semibold)).fontWidth(.expanded)
            subtitle.font(.system(size: 11)).foregroundStyle(Color(white: 0.35))
            Rectangle().fill(Color(red: 0.93, green: 0.77, blue: 0.35)).frame(height: 3)
        }
    }
}

private struct ReportFooter: View {
    var body: some View {
        Text("Entered by the user in the Morgentakt app. Not a medical assessment.").font(.system(size: 9)).foregroundStyle(Color(white: 0.35))
    }
}

private struct ReportFacts: View {
    let store: Store

    var body: some View {
        let s = store.summary(length: 180)
        let country = store.profile.country
        let questions = store.questions.filter { $0.doneAt == nil }
        VStack(alignment: .leading, spacing: 14) {
            ReportHeader(subtitle: Text(verbatim: "\(Fmt.day(s.from)) – \(Fmt.day(s.to))"))
            group(Text("Tablet log")) {
                Text("Days taken: \(s.taken)")
                Text("Days skipped: \(s.skipped)")
                Text("Days not logged: \(s.notLogged)")
                Text("Days with calcium or iron within the entered wait: \(s.closeMinerals)")
            }
            group(Text("Dose")) {
                ForEach(Array(store.doses.compactMap { row in row.period.map { (row, $0) } }.suffix(8).enumerated()), id: \.offset) { _, pair in
                    Text(verbatim: "\(Fmt.day(pair.1.from)): \(Fmt.schedule(pair.1.schedule, country))" + (pair.0.maker.isEmpty ? "" : " (\(pair.0.maker))"))
                }
            }
            if !s.labs.isEmpty {
                group(Text("Blood tests, as entered from the lab report")) {
                    ForEach(Array(s.labs.prefix(14).enumerated()), id: \.offset) { _, l in
                        HStack {
                            Text(verbatim: Fmt.day(l.day)).frame(width: 90, alignment: .leading)
                            Text(verbatim: Fmt.lab(l.kind)).frame(width: 110, alignment: .leading)
                            Text(verbatim: "\(Fmt.number(l.value)) \(l.unit)").frame(width: 100, alignment: .leading)
                            if let low = l.low, let high = l.high { Text("Lab range \(Fmt.number(low)) to \(Fmt.number(high))") }
                        }
                    }
                }
            }
            if !questions.isEmpty {
                group(Text("My questions")) {
                    ForEach(Array(questions.prefix(8).enumerated()), id: \.offset) { _, q in Text(verbatim: "– \(q.text)") }
                }
            }
            Spacer(minLength: 0)
            ReportFooter()
        }
        .font(.system(size: 11))
        .foregroundStyle(.black)
        .padding(48)
    }

    private func group<C: View>(_ title: Text, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            title.font(.system(size: 13, weight: .semibold))
            content()
        }
    }
}

private struct ReportCharts: View {
    let store: Store

    var body: some View {
        let notes = store.checkIns.values.filter { !$0.note.isEmpty }.sorted { $0.day > $1.day }.prefix(6)
        VStack(alignment: .leading, spacing: 14) {
            ReportHeader(subtitle: Text("The last twelve months, as entered"))
            TimelineCharts(store: store, kind: .tsh, from: Calendar.current.date(byAdding: .year, value: -1, to: Date()), ink: .paper)
            if !notes.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Notes").font(.system(size: 13, weight: .semibold))
                    ForEach(Array(notes.enumerated()), id: \.offset) { _, c in
                        Text(verbatim: "\(Fmt.day(c.day)): \(c.note)").lineLimit(2)
                    }
                }
            }
            Spacer(minLength: 0)
            Text("The charts show what was entered. They do not say that one thing caused another.").font(.system(size: 9)).foregroundStyle(Color(white: 0.35))
            ReportFooter()
        }
        .font(.system(size: 11))
        .foregroundStyle(.black)
        .padding(48)
    }
}
