import Foundation

// MARK: - Document model

struct ReportTable: Equatable {
    enum Alignment: Equatable {
        case leading, center, trailing
    }

    var headers: [String]
    var alignments: [Alignment]
    var rows: [[String]]

    var columnCount: Int { headers.count }
}

struct ReportChart: Equatable {
    enum Kind: String {
        case bar, line
    }

    let kind: Kind
    let title: String
    let subtitle: String?
    let unit: String?
    let labels: [String]
    let values: [Double]
    let caption: String?

    /// Short spoken summary so the chart is meaningful without sight.
    var accessibilitySummary: String {
        let pairs = zip(labels, values).map { label, value in
            "\(label): \(ReportFormat.value(value))\(unit.map { " \($0)" } ?? "")"
        }
        return "\(kind == .bar ? "Bar" : "Line") chart, \(title). " + pairs.joined(separator: "; ")
    }
}

struct ReportListItem: Equatable {
    let level: Int
    let marker: String
    let text: String
}

struct ReportListBlock: Equatable {
    let ordered: Bool
    let items: [ReportListItem]
}

enum ReportBlock: Equatable {
    case heading(level: Int, text: String)
    case paragraph(String)
    case list(ReportListBlock)
    case table(ReportTable)
    case quote([ReportBlock])
    case code(language: String?, text: String)
    case chart(ReportChart)
    case divider
}

enum ReportFormat {
    /// Group large counts so "212961" reads as "212,961" instead of a wall of digits.
    static func value(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = 0
        formatter.usesGroupingSeparator = true
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }
}

// MARK: - Parser

/// Block-level Markdown parser for the long reports the analysis agents write.
///
/// SwiftUI's `AttributedString(markdown:)` only understands inline styling: fed
/// a full report it returns one run of text, so headings, lists, tables and
/// paragraphs all collapse into a wall of prose. This parser reads the block
/// structure the reports actually use (headings, GFM tables, nested bullet and
/// numbered lists, block quotes, fenced code and the custom ```chart blocks)
/// and returns a tree the renderer can lay out as separate views.
enum ReportDocumentParser {
    static func parse(_ markdown: String) -> [ReportBlock] {
        let normalized = markdown
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.components(separatedBy: "\n")
        return parseBlocks(lines, start: 0, end: lines.count)
    }

    // MARK: Block loop

    private static func parseBlocks(_ lines: [String], start: Int, end: Int) -> [ReportBlock] {
        var blocks: [ReportBlock] = []
        var i = start

        while i < end {
            let raw = lines[i]
            let trimmed = raw.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                i += 1
                continue
            }

            // Fenced code (including ```chart blocks).
            if let fence = fenceStart(trimmed) {
                var body: [String] = []
                var j = i + 1
                while j < end {
                    let candidate = lines[j].trimmingCharacters(in: .whitespaces)
                    if candidate.hasPrefix(fence.marker) {
                        break
                    }
                    body.append(lines[j])
                    j += 1
                }
                let text = body.joined(separator: "\n")
                if fence.language?.lowercased() == "chart", let chart = decodeChart(text) {
                    blocks.append(.chart(chart))
                } else {
                    blocks.append(.code(language: fence.language, text: text))
                }
                i = min(j + 1, end)
                continue
            }

            if let heading = heading(trimmed) {
                blocks.append(.heading(level: heading.level, text: heading.text))
                i += 1
                continue
            }

            if isDivider(trimmed) {
                blocks.append(.divider)
                i += 1
                continue
            }

            // GFM table: a pipe row followed by a |---|---| separator row.
            if trimmed.contains("|"), i + 1 < end,
               let separator = tableSeparator(lines[i + 1]),
               splitTableRow(trimmed).count == separator.count {
                let headers = splitTableRow(trimmed)
                var rows: [[String]] = []
                var j = i + 2
                while j < end {
                    let rowRaw = lines[j]
                    let rowTrimmed = rowRaw.trimmingCharacters(in: .whitespaces)
                    if rowTrimmed.isEmpty || !rowTrimmed.contains("|") { break }
                    if heading(rowTrimmed) != nil || fenceStart(rowTrimmed) != nil { break }
                    var cells = splitTableRow(rowTrimmed)
                    if cells.count < headers.count {
                        cells += Array(repeating: "", count: headers.count - cells.count)
                    } else if cells.count > headers.count {
                        cells = Array(cells.prefix(headers.count))
                    }
                    rows.append(cells)
                    j += 1
                }
                blocks.append(.table(ReportTable(
                    headers: headers,
                    alignments: separator.map { $0.alignment },
                    rows: rows
                )))
                i = j
                continue
            }

            if trimmed.hasPrefix(">") {
                var quoted: [String] = []
                var j = i
                while j < end {
                    let q = lines[j].trimmingCharacters(in: .whitespaces)
                    guard q.hasPrefix(">") else { break }
                    var content = String(q.dropFirst())
                    if content.hasPrefix(" ") { content.removeFirst() }
                    quoted.append(content)
                    j += 1
                }
                blocks.append(.quote(parseBlocks(quoted, start: 0, end: quoted.count)))
                i = j
                continue
            }

            if let first = listMatch(raw) {
                let baseIndent = first.indent
                var items: [ReportListItem] = []
                let ordered = first.ordered
                var j = i
                while j < end {
                    let line = lines[j]
                    if let match = listMatch(line) {
                        let level = max(0, min(3, (match.indent - baseIndent) / 2))
                        let marker = match.ordered
                            ? String(match.rawMarker.dropLast())
                            : (level == 0 ? "•" : "◦")
                        items.append(ReportListItem(
                            level: level,
                            marker: match.ordered ? "\(marker)." : marker,
                            text: match.text
                        ))
                        j += 1
                        continue
                    }
                    let lineTrimmed = line.trimmingCharacters(in: .whitespaces)
                    if lineTrimmed.isEmpty {
                        // A blank line continues the list only when another list
                        // item follows; otherwise the list is finished.
                        var k = j + 1
                        while k < end, lines[k].trimmingCharacters(in: .whitespaces).isEmpty { k += 1 }
                        if k < end, listMatch(lines[k]) != nil, let next = listMatch(lines[k]),
                           next.indent >= baseIndent {
                            j = k
                            continue
                        }
                        break
                    }
                    if startsBlock(lines: lines, at: j) { break }
                    // Continuation of the previous item (wrapped line).
                    if !lineTrimmed.isEmpty, !items.isEmpty {
                        let previous = items.removeLast()
                        items.append(ReportListItem(
                            level: previous.level,
                            marker: previous.marker,
                            text: previous.text + " " + lineTrimmed
                        ))
                        j += 1
                        continue
                    }
                    break
                }
                blocks.append(.list(ReportListBlock(ordered: ordered, items: items)))
                i = j
                continue
            }

            // Paragraph: collect soft-wrapped lines until a blank line or a
            // line that begins a different block.
            var paragraph: [String] = []
            var j = i
            while j < end {
                let line = lines[j]
                let lineTrimmed = line.trimmingCharacters(in: .whitespaces)
                if lineTrimmed.isEmpty { break }
                if j > i, startsBlock(lines: lines, at: j) { break }
                paragraph.append(lineTrimmed)
                j += 1
            }
            let text = paragraph.joined(separator: " ")
            if !text.isEmpty {
                blocks.append(.paragraph(text))
            }
            i = max(j, i + 1)
        }

        return blocks
    }

    /// True when the line at `index` begins a block-level construct (and a
    /// paragraph running into it must stop).
    private static func startsBlock(lines: [String], at index: Int) -> Bool {
        guard index < lines.count else { return false }
        let trimmed = lines[index].trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return true }
        if heading(trimmed) != nil { return true }
        if fenceStart(trimmed) != nil { return true }
        if trimmed.hasPrefix(">") { return true }
        if isDivider(trimmed) { return true }
        if listMatch(lines[index]) != nil { return true }
        if trimmed.contains("|"), index + 1 < lines.count,
           tableSeparator(lines[index + 1]) != nil { return true }
        return false
    }

    // MARK: Line recognisers

    private static func fenceStart(_ trimmed: String) -> (marker: String, language: String?)? {
        for marker in ["```", "~~~"] where trimmed.hasPrefix(marker) {
            let info = trimmed.dropFirst(marker.count).trimmingCharacters(in: .whitespaces)
            return (marker, info.isEmpty ? nil : info)
        }
        return nil
    }

    private static func heading(_ trimmed: String) -> (level: Int, text: String)? {
        var count = 0
        for char in trimmed {
            if char == "#" { count += 1 } else { break }
        }
        guard (1...6).contains(count) else { return nil }
        let remainder = trimmed.dropFirst(count)
        guard remainder.first == " " || remainder.isEmpty else { return nil }
        var text = remainder.trimmingCharacters(in: .whitespaces)
        while text.hasSuffix("#") { text.removeLast() }
        text = text.trimmingCharacters(in: .whitespaces)
        return (count, text)
    }

    private static func isDivider(_ trimmed: String) -> Bool {
        let compact = trimmed.filter { $0 != " " }
        guard compact.count >= 3 else { return false }
        guard let first = compact.first, ["-", "*", "_"].contains(first) else { return false }
        return compact.allSatisfy { $0 == first }
    }

    private struct ListMatch {
        let indent: Int
        let ordered: Bool
        let rawMarker: String
        let text: String
    }

    private static func listMatch(_ line: String) -> ListMatch? {
        var indent = 0
        for char in line {
            if char == " " { indent += 1 }
            else if char == "\t" { indent += 4 }
            else { break }
        }
        let body = String(line.dropFirst(min(indent, line.count)))
        var marker = ""
        var ordered = false
        if let first = body.first, "-*+".contains(first) {
            marker = String(first)
        } else {
            var digits = ""
            for char in body {
                if char.isNumber { digits.append(char) } else { break }
            }
            guard !digits.isEmpty, digits.count <= 3 else { return nil }
            let rest = body.dropFirst(digits.count)
            guard let suffix = rest.first, suffix == "." || suffix == ")" else { return nil }
            marker = digits + String(suffix)
            ordered = true
        }
        var rest = body.dropFirst(marker.count)
        guard let space = rest.first, space == " " || space == "\t" else { return nil }
        rest = rest.dropFirst()
        if rest.first == " " { rest = rest.dropFirst() }
        let text = rest.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        return ListMatch(indent: indent, ordered: ordered, rawMarker: marker, text: text)
    }

    // MARK: Tables

    private struct TableSeparatorCell {
        let alignment: ReportTable.Alignment
    }

    private static func tableSeparator(_ line: String) -> [TableSeparatorCell]? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.contains("-") else { return nil }
        let cells = splitTableRow(trimmed)
        guard !cells.isEmpty else { return nil }
        var result: [TableSeparatorCell] = []
        for cell in cells {
            let text = cell.trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty else { return nil }
            let startsColon = text.hasPrefix(":")
            let endsColon = text.hasSuffix(":")
            var core = text
            if startsColon { core.removeFirst() }
            if endsColon, !core.isEmpty { core.removeLast() }
            guard !core.isEmpty, core.allSatisfy({ $0 == "-" }) else { return nil }
            let alignment: ReportTable.Alignment
            switch (startsColon, endsColon) {
            case (true, true): alignment = .center
            case (true, false): alignment = .leading
            case (false, true): alignment = .trailing
            default: alignment = .leading
            }
            result.append(TableSeparatorCell(alignment: alignment))
        }
        return result
    }

    /// Split one GFM table row, tolerating `\|` escapes and pipes inside `code`.
    static func splitTableRow(_ line: String) -> [String] {
        var trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("|") { trimmed.removeFirst() }
        if trimmed.hasSuffix("|") { trimmed.removeLast() }

        var cells: [String] = []
        var current = ""
        var inCode = false
        let chars = Array(trimmed)
        var index = 0
        while index < chars.count {
            let char = chars[index]
            if char == "\\", index + 1 < chars.count, chars[index + 1] == "|" {
                current.append("|")
                index += 2
                continue
            }
            if char == "`" {
                inCode.toggle()
                current.append(char)
                index += 1
                continue
            }
            if char == "|", !inCode {
                cells.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            } else {
                current.append(char)
            }
            index += 1
        }
        cells.append(current.trimmingCharacters(in: .whitespaces))
        return cells
    }

    // MARK: Charts

    private struct RawChart: Decodable {
        let type: String
        let title: String
        let subtitle: String?
        let unit: String?
        let labels: [String]
        let values: [Double]
        let caption: String?
    }

    static func decodeChart(_ text: String) -> ReportChart? {
        guard let data = text.data(using: .utf8),
              let raw = try? JSONDecoder().decode(RawChart.self, from: data),
              let kind = ReportChart.Kind(rawValue: raw.type.lowercased()) else { return nil }
        guard raw.labels.count == raw.values.count,
              (2...7).contains(raw.labels.count),
              raw.labels.allSatisfy({ !$0.trimmingCharacters(in: .whitespaces).isEmpty }),
              raw.values.allSatisfy({ $0.isFinite }) else { return nil }
        return ReportChart(
            kind: kind,
            title: raw.title,
            subtitle: raw.subtitle,
            unit: raw.unit,
            labels: raw.labels,
            values: raw.values,
            caption: raw.caption
        )
    }
}

// MARK: - Parse cache

/// Parsing seven 10–15k-character reports is real work; the run view re-renders
/// on every streamed progress event. Cache the parsed tree by content so the
/// body only lays out views instead of re-parsing the whole document.
final class ReportDocumentBox {
    let blocks: [ReportBlock]

    init(blocks: [ReportBlock]) {
        self.blocks = blocks
    }
}

enum ReportDocumentStore {
    private static let cache: NSCache<NSString, ReportDocumentBox> = {
        let cache = NSCache<NSString, ReportDocumentBox>()
        cache.countLimit = 24
        cache.totalCostLimit = 12 * 1024 * 1024
        return cache
    }()

    static func box(for markdown: String) -> ReportDocumentBox {
        let key = "\(markdown.count)-\(markdown.hashValue)" as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }
        let box = ReportDocumentBox(blocks: ReportDocumentParser.parse(markdown))
        cache.setObject(box, forKey: key, cost: markdown.count * 2)
        return box
    }

    // MARK: Inline text cache

    final class InlineBox {
        let value: AttributedString

        init(_ value: AttributedString) {
            self.value = value
        }
    }

    private static let inlineCache: NSCache<NSString, InlineBox> = {
        let cache = NSCache<NSString, InlineBox>()
        cache.countLimit = 4000
        return cache
    }()

    /// Parse inline Markdown (bold, italics, code, links) without letting the
    /// parser swallow block boundaries — only single inline runs reach here.
    static func inline(_ text: String) -> AttributedString {
        let key = text as NSString
        if let cached = inlineCache.object(forKey: key) {
            return cached.value
        }
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace
        )
        let parsed = (try? AttributedString(markdown: text, options: options))
            ?? AttributedString(text)
        inlineCache.setObject(InlineBox(parsed), forKey: key)
        return parsed
    }
}
