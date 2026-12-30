import Foundation

/// Export renderer: turns the same parsed report blocks the app shows into one
/// self-contained HTML file (for browser reading, printing to PDF, or sharing).
/// It is also the source for the rich-text clipboard and the PDF exporter, so
/// the exported document keeps the headings, tables and charts of the preview.
enum ReportHTMLRenderer {
    static func html(for document: ReportExportDocument) -> String {
        var sectionsHTML = ""
        let contents = document.sections.enumerated().map { index, section in
            "<li><a href=\"#section-\(index + 1)\">\(escape(section.title))</a></li>"
        }.joined()

        for (index, section) in document.sections.enumerated() {
            let blocks = ReportDocumentParser.parse(section.markdown)
            sectionsHTML += "<section class=\"report-section\" id=\"section-\(index + 1)\">\n"
            sectionsHTML += "<h2 class=\"section-title\">\(escape(section.title))</h2>\n"
            sectionsHTML += renderBlocks(blocks, headingShift: 2)
            sectionsHTML += "</section>\n"
        }

        let subtitle = document.subtitle.isEmpty
            ? ""
            : "<p class=\"meta\">\(escape(document.subtitle))</p>"

        return """
        <!doctype html>
        <html lang="en">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>\(escape(document.title))</title>
        <style>
        \(stylesheet)
        </style>
        </head>
        <body>
        <article>
        <header class="cover">
        <div class="eyebrow">Security Analysis Agents · Investment Research</div>
        <h1>\(escape(document.title))</h1>
        \(subtitle)
        <p class="meta">Generated \(escape(ReportExportDate.long(document.generatedAt)))</p>
        <p class="meta">Research, not financial advice.</p>
        </header>
        <nav class="contents"><div class="contents-title">Contents</div><ol>\(contents)</ol></nav>
        \(sectionsHTML)
        </article>
        </body>
        </html>
        """
    }

    // MARK: Blocks

    private static func renderBlocks(_ blocks: [ReportBlock], headingShift: Int) -> String {
        blocks.map { render($0, headingShift: headingShift) }.joined(separator: "\n")
    }

    private static func render(_ block: ReportBlock, headingShift: Int) -> String {
        switch block {
        case .heading(let level, let text):
            let tag = min(max(level + headingShift, 2), 6)
            return "<h\(tag)>\(inline(text))</h\(tag)>"
        case .paragraph(let text):
            return "<p>\(inline(text))</p>"
        case .list(let list):
            let tag = list.ordered ? "ol" : "ul"
            let items = list.items.map { item in
                let indent = item.level > 0
                    ? " style=\"margin-left:\(item.level * 14)px\""
                    : ""
                return "<li\(indent)>\(inline(item.text))</li>"
            }.joined(separator: "\n")
            return "<\(tag)>\n\(items)\n</\(tag)>"
        case .table(let table):
            return renderTable(table)
        case .quote(let inner):
            return "<blockquote>\(renderBlocks(inner, headingShift: 0))</blockquote>"
        case .code(let language, let text):
            let cls = language.map { " class=\"language-\(escapeAttribute($0))\"" } ?? ""
            return "<pre><code\(cls)>\(escape(text))</code></pre>"
        case .chart(let chart):
            return renderChart(chart)
        case .divider:
            return "<hr>"
        }
    }

    private static func renderTable(_ table: ReportTable) -> String {
        let head = table.headers.enumerated().map { column, header in
            "<th style=\"text-align:\(cssAlignment(column, table: table))\">\(inline(header))</th>"
        }.joined()
        let body = table.rows.map { row in
            let cells = row.enumerated().map { column, value in
                "<td style=\"text-align:\(cssAlignment(column, table: table))\">\(inline(value))</td>"
            }.joined()
            return "<tr>\(cells)</tr>"
        }.joined(separator: "\n")
        return """
        <div class="table-wrap"><table>
        <thead><tr>\(head)</tr></thead>
        <tbody>
        \(body)
        </tbody>
        </table></div>
        """
    }

    private static func cssAlignment(_ column: Int, table: ReportTable) -> String {
        let alignment = column < table.alignments.count ? table.alignments[column] : .leading
        switch alignment {
        case .leading: return "left"
        case .center: return "center"
        case .trailing: return "right"
        }
    }

    // MARK: Inline text

    private static func inline(_ text: String) -> String {
        let attributed = ReportDocumentStore.inline(text)
        var result = ""
        for run in attributed.runs {
            var piece = escape(String(attributed[run.range].characters))
            let intent = run.inlinePresentationIntent
            if intent?.contains(.code) == true {
                piece = "<code>\(piece)</code>"
            }
            if intent?.contains(.stronglyEmphasized) == true {
                piece = "<strong>\(piece)</strong>"
            }
            if intent?.contains(.emphasized) == true {
                piece = "<em>\(piece)</em>"
            }
            if intent?.contains(.strikethrough) == true {
                piece = "<del>\(piece)</del>"
            }
            if let link = run.link {
                piece = "<a href=\"\(escapeAttribute(link.absoluteString))\">\(piece)</a>"
            }
            result += piece
        }
        return result
    }

    // MARK: Charts

    private static func renderChart(_ chart: ReportChart) -> String {
        var figure = "<figure class=\"chart\">"
        figure += "<figcaption><strong>\(escape(chart.title))</strong>"
        if let subtitle = chart.subtitle, !subtitle.isEmpty {
            figure += "<span>\(escape(subtitle))</span>"
        }
        figure += "</figcaption>"
        figure += svg(for: chart)
        if let caption = chart.caption, !caption.isEmpty {
            figure += "<p class=\"caption\">\(escape(caption))</p>"
        }
        figure += "</figure>"
        return figure
    }

    private static func svg(for chart: ReportChart) -> String {
        let width = 680.0
        let height = 230.0
        let left = 54.0
        let right = 14.0
        let top = 16.0
        let bottom = 40.0
        let plotWidth = width - left - right
        let plotHeight = height - top - bottom
        let values = chart.values
        let count = max(values.count, 1)

        var yMin = 0.0
        var yMax = values.max() ?? 1
        if chart.kind == .line {
            let low = values.min() ?? 0
            let high = values.max() ?? 1
            let range = max(high - low, abs(high) * 0.05, 0.000001)
            yMin = low - range * 0.12
            yMax = high + range * 0.12
            if low >= 0, yMin < 0 { yMin = 0 }
        } else {
            yMin = min(0, values.min() ?? 0)
            yMax = max(yMax, 0)
        }
        if yMax - yMin < 0.000001 { yMax = yMin + 1 }
        let span = yMax - yMin

        func y(_ value: Double) -> Double {
            top + plotHeight - ((value - yMin) / span) * plotHeight
        }

        func coordinate(_ value: Double) -> String {
            String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), value)
        }

        var svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 \(Int(width)) \(Int(height))\" "
        svg += "role=\"img\" aria-label=\"\(escapeAttribute(chart.accessibilitySummary))\">"
        svg += "<title>\(escape(chart.title))</title>"

        // Gridlines and y-axis labels.
        let gridLines = 4
        for line in 0...gridLines {
            let value = yMin + span * Double(line) / Double(gridLines)
            let lineY = y(value)
            svg += "<line x1=\"\(coordinate(left))\" y1=\"\(coordinate(lineY))\" x2=\"\(coordinate(width - right))\" y2=\"\(coordinate(lineY))\" stroke=\"currentColor\" stroke-opacity=\"0.12\" stroke-width=\"1\"/>"
            svg += "<text x=\"\(coordinate(left - 8))\" y=\"\(coordinate(lineY + 3.5))\" text-anchor=\"end\" font-size=\"10\" fill=\"currentColor\" fill-opacity=\"0.55\">\(escape(axisTick(value)))</text>"
        }

        let slot = plotWidth / Double(count)
        let baseline = y(0)
        let points = values.enumerated().map { index, value in
            (x: left + (Double(index) + 0.5) * slot, y: y(value))
        }

        if chart.kind == .bar {
            let barWidth = slot * 0.62
            for (index, value) in values.enumerated() {
                let point = points[index]
                let rectTop = min(point.y, baseline)
                let rectHeight = abs(point.y - baseline)
                svg += "<rect x=\"\(coordinate(point.x - barWidth / 2))\" y=\"\(coordinate(rectTop))\" width=\"\(coordinate(barWidth))\" height=\"\(coordinate(max(rectHeight, 0.5)))\" rx=\"3\" fill=\"#2f6fed\"/>"
                svg += "<text x=\"\(coordinate(point.x))\" y=\"\(coordinate(rectTop - 5))\" text-anchor=\"middle\" font-size=\"10\" fill=\"currentColor\" fill-opacity=\"0.62\">\(escape(ReportFormat.value(value)))</text>"
            }
        } else {
            let pointString = points.map { "\(coordinate($0.x)),\(coordinate($0.y))" }.joined(separator: " ")
            svg += "<polyline fill=\"none\" stroke=\"#2f6fed\" stroke-width=\"2.5\" stroke-linejoin=\"round\" stroke-linecap=\"round\" points=\"\(pointString)\"/>"
            for point in points {
                svg += "<circle cx=\"\(coordinate(point.x))\" cy=\"\(coordinate(point.y))\" r=\"3.5\" fill=\"#2f6fed\"/>"
            }
        }

        // X-axis labels: the label is centred under its slot. Short strings fit;
        // longer labels are shortened visually and kept complete in <title>.
        for (index, label) in chart.labels.enumerated() {
            let point = points[index]
            let display = label.count > 13 ? String(label.prefix(12)) + "…" : label
            svg += "<text x=\"\(coordinate(point.x))\" y=\"\(coordinate(height - bottom + 20))\" text-anchor=\"middle\" font-size=\"10\" fill=\"currentColor\" fill-opacity=\"0.62\"><title>\(escape(label))</title>\(escape(display))</text>"
        }

        svg += "</svg>"
        return svg
    }

    private static func axisTick(_ value: Double) -> String {
        if abs(value) >= 10000 {
            return String(format: "%.0fk", locale: Locale(identifier: "en_US_POSIX"), value / 1000)
        }
        if abs(value) >= 1000 {
            return String(format: "%.1fk", locale: Locale(identifier: "en_US_POSIX"), value / 1000)
        }
        let rounded = (value * 100).rounded() / 100
        return ReportFormat.value(rounded)
    }

    // MARK: Escaping

    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    private static func escapeAttribute(_ text: String) -> String {
        escape(text)
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }

    // MARK: Stylesheet

    private static let stylesheet = """
    :root {
      color-scheme: light dark;
      --bg: #f1f2f5;
      --page: #ffffff;
      --text: #1b1c1f;
      --muted: #5c6068;
      --line: #d8dae0;
      --soft: #f2f3f6;
      --accent: #0a55c7;
    }
    @media (prefers-color-scheme: dark) {
      :root {
        --bg: #0f1012;
        --page: #1b1c1f;
        --text: #f2f2f4;
        --muted: #b3b6bf;
        --line: #3a3d44;
        --soft: #25272b;
        --accent: #74acff;
      }
    }
    * { box-sizing: border-box; }
    html, body { margin: 0; padding: 0; }
    body {
      background: var(--bg);
      color: var(--text);
      font: 15px/1.62 -apple-system, BlinkMacSystemFont, "SF Pro Text", "Helvetica Neue", Arial, sans-serif;
      -webkit-font-smoothing: antialiased;
    }
    article {
      max-width: 780px;
      margin: 32px auto;
      padding: 56px 64px 72px;
      border-radius: 16px;
      background: var(--page);
      box-shadow: 0 2px 22px rgba(0, 0, 0, 0.08);
    }
    .eyebrow {
      color: var(--accent);
      font-size: 11px;
      font-weight: 700;
      letter-spacing: 0.08em;
      text-transform: uppercase;
    }
    header.cover { padding-bottom: 22px; margin-bottom: 30px; border-bottom: 1px solid var(--line); }
    header.cover h1 { margin: 7px 0 10px; font-size: 31px; line-height: 1.18; letter-spacing: -0.02em; }
    header.cover .meta { margin: 2px 0 0; color: var(--muted); font-size: 13px; }
    nav.contents { margin: 0 0 14px; padding: 14px 18px; border: 1px solid var(--line); border-radius: 10px; background: var(--soft); }
    nav.contents .contents-title { font-size: 11px; font-weight: 700; letter-spacing: 0.08em; text-transform: uppercase; color: var(--muted); }
    nav.contents ol { margin: 6px 0 0; padding-left: 22px; font-size: 13px; }
    nav.contents a { color: var(--text); text-decoration: none; }
    section.report-section { margin-top: 38px; }
    h2.section-title {
      margin: 0 0 14px;
      color: var(--accent);
      font-size: 12px;
      font-weight: 700;
      letter-spacing: 0.07em;
      text-transform: uppercase;
    }
    h3 { margin: 26px 0 10px; font-size: 24px; line-height: 1.25; letter-spacing: -0.015em; }
    h4 { margin: 24px 0 8px; font-size: 18px; line-height: 1.3; }
    h5 { margin: 20px 0 6px; font-size: 15.5px; }
    h6 { margin: 16px 0 6px; font-size: 14px; }
    p { margin: 0 0 14px; }
    ul, ol { margin: 8px 0 14px; padding-left: 24px; }
    li { margin: 4px 0; }
    blockquote { margin: 14px 0; padding: 4px 0 4px 16px; border-left: 3px solid var(--line); color: var(--muted); }
    code {
      font: 0.92em ui-monospace, SFMono-Regular, Menlo, monospace;
      background: var(--soft);
      padding: 1px 4px;
      border-radius: 4px;
    }
    pre { margin: 12px 0 16px; padding: 12px 14px; overflow-x: auto; border-radius: 8px; background: var(--soft); }
    pre code { padding: 0; background: transparent; }
    .table-wrap { margin: 10px 0 16px; overflow-x: auto; border: 1px solid var(--line); border-radius: 8px; }
    table { width: 100%; border-collapse: collapse; font-size: 13px; }
    th, td { padding: 7px 10px; vertical-align: top; border-bottom: 1px solid var(--line); text-align: left; }
    th { background: var(--soft); font-weight: 600; }
    tr:last-child td { border-bottom: none; }
    figure.chart { margin: 14px 0 18px; padding: 14px 16px; border: 1px solid var(--line); border-radius: 10px; page-break-inside: avoid; break-inside: avoid; }
    figure.chart figcaption strong { display: block; font-size: 14.5px; }
    figure.chart figcaption span { display: block; margin-top: 2px; color: var(--muted); font-size: 12.5px; }
    figure.chart svg { display: block; width: 100%; height: auto; margin-top: 8px; color: var(--text); }
    figure.chart .caption { margin: 8px 0 0; color: var(--muted); font-size: 12px; }
    hr { margin: 26px 0; border: 0; border-top: 1px solid var(--line); }
    a { color: var(--accent); }
    @media print {
      :root { --bg: #ffffff; --page: #ffffff; --text: #17181b; --muted: #555962; --line: #d0d3d9; --soft: #f0f1f4; --accent: #0a43a0; }
      body { background: #ffffff; font-size: 10.5pt; line-height: 1.55; }
      article { max-width: none; margin: 0; padding: 0; border-radius: 0; box-shadow: none; }
      nav.contents { break-inside: avoid; }
      section.report-section { margin-top: 26pt; }
      h2.section-title, h3, h4, h5 { break-after: avoid; }
      .table-wrap, figure.chart { break-inside: avoid; }
      .table-wrap { overflow: visible; }
      table { font-size: 9pt; }
      @page { margin: 18mm 16mm 20mm; }
    }
    """
}
