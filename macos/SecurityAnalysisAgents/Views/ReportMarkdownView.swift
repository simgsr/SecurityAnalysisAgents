import Charts
import SwiftUI

// MARK: - Entry point

/// Lay out a report as a real document: headings, paragraphs, lists, GFM tables,
/// quotes, code and native charts — each block its own SwiftUI view (and its own
/// accessibility element) instead of one collapsed `AttributedString`.
struct ReportMarkdownView: View {
    let content: String

    var body: some View {
        ReportBlocksView(blocks: ReportDocumentStore.box(for: content).blocks)
    }
}

struct ReportBlocksView: View {
    let blocks: [ReportBlock]

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                ReportBlockView(block: block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Blocks

struct ReportBlockView: View {
    let block: ReportBlock

    @ViewBuilder
    var body: some View {
        switch block {
        case .heading(let level, let text):
            heading(level: level, text: text)
        case .paragraph(let text):
            Text(ReportDocumentStore.inline(text))
                .font(.body)
                .lineSpacing(4)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .list(let list):
            listView(list)
        case .table(let table):
            ReportTableView(table: table)
        case .quote(let inner):
            HStack(alignment: .top, spacing: 12) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(Color.secondary.opacity(0.55))
                    .frame(width: 3)
                ReportBlocksView(blocks: inner)
                    .foregroundStyle(Color.readingSecondary)
            }
            .padding(.vertical, 2)
            .accessibilityElement(children: .contain)
        case .code(let language, let text):
            ReportCodeView(language: language, text: text)
        case .chart(let chart):
            ReportChartView(chart: chart)
        case .divider:
            Divider()
                .padding(.vertical, 4)
        }
    }

    private func heading(level: Int, text: String) -> some View {
        Text(ReportDocumentStore.inline(text))
            .font(headingFont(level))
            .fontWeight(level <= 3 ? .semibold : .medium)
            .lineSpacing(2)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, headingTopPadding(level))
            .accessibilityAddTraits(.isHeader)
    }

    private func headingFont(_ level: Int) -> Font {
        switch level {
        case 1: return .title2
        case 2: return .title3
        case 3: return .headline
        case 4: return .subheadline
        default: return .callout
        }
    }

    private func headingTopPadding(_ level: Int) -> CGFloat {
        switch level {
        case 1: return 0
        case 2: return 14
        case 3: return 6
        default: return 2
        }
    }

    private func listView(_ list: ReportListBlock) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            ForEach(Array(list.items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Text(item.marker)
                        .font(.body.monospacedDigit())
                        .foregroundStyle(Color.readingSecondary)
                        .frame(minWidth: item.marker.count > 1 ? 22 : 10, alignment: .trailing)
                    Text(ReportDocumentStore.inline(item.text))
                        .font(.body)
                        .lineSpacing(3)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.leading, CGFloat(item.level) * 16)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

// MARK: - Tables

private struct ReportTableView: View {
    let table: ReportTable

    private let maxCellWidth: CGFloat = 280

    var body: some View {
        ScrollView(.horizontal, showsIndicators: true) {
            Grid(alignment: .topLeading, horizontalSpacing: 0, verticalSpacing: 0) {
                GridRow {
                    ForEach(Array(table.headers.enumerated()), id: \.offset) { column, header in
                        cell(
                            header,
                            alignment: alignment(column),
                            isHeader: true,
                            stripe: 0,
                            header: nil
                        )
                    }
                }
                ForEach(Array(table.rows.enumerated()), id: \.offset) { rowIndex, row in
                    GridRow {
                        ForEach(Array(row.enumerated()), id: \.offset) { column, value in
                            cell(
                                value,
                                alignment: alignment(column),
                                isHeader: false,
                                stripe: rowIndex % 2 == 0 ? 0 : 1,
                                header: column < table.headers.count
                                    ? plainText(table.headers[column])
                                    : nil
                            )
                        }
                    }
                }
            }
            .padding(.vertical, 2)
        }
        .background(Color.primary.opacity(0.025), in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.55), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .contain)
    }

    private func alignment(_ column: Int) -> ReportTable.Alignment {
        column < table.alignments.count ? table.alignments[column] : .leading
    }

    private func frameAlignment(_ alignment: ReportTable.Alignment) -> Alignment {
        switch alignment {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }

    private func textAlignment(_ alignment: ReportTable.Alignment) -> TextAlignment {
        switch alignment {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }

    private func cell(
        _ text: String,
        alignment: ReportTable.Alignment,
        isHeader: Bool,
        stripe: Int,
        header: String?
    ) -> some View {
        Text(ReportDocumentStore.inline(text))
            .font(isHeader ? .callout.weight(.semibold) : .callout)
            .multilineTextAlignment(textAlignment(alignment))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: maxCellWidth, alignment: frameAlignment(alignment))
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(cellBackground(isHeader: isHeader, stripe: stripe))
            .textSelection(.enabled)
            .accessibilityAddTraits(isHeader ? .isHeader : [])
            // VoiceOver sees a Grid as flat text; qualify each body cell with
            // its column heading so "6.199" is read as "Verified value: 6.199".
            .accessibilityLabel(
                Text(header.map { "\($0): \(plainText(text))" } ?? plainText(text))
            )
    }

    private func plainText(_ text: String) -> String {
        String(ReportDocumentStore.inline(text).characters)
    }

    private func cellBackground(isHeader: Bool, stripe: Int) -> Color {
        if isHeader { return Color.primary.opacity(0.07) }
        return stripe == 1 ? Color.primary.opacity(0.025) : Color.clear
    }
}

// MARK: - Code

private struct ReportCodeView: View {
    let language: String?
    let text: String

    var body: some View {
        ScrollView(.horizontal, showsIndicators: true) {
            Text(text)
                .font(.system(.callout, design: .monospaced))
                .textSelection(.enabled)
                .padding(12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.4), lineWidth: 1)
        )
    }
}

// MARK: - Charts

struct ReportChartView: View {
    let chart: ReportChart

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: chart.kind == .bar ? "chart.bar.fill" : "chart.xyaxis.line")
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(chart.title)
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    if let subtitle = chart.subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(Color.readingSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            Chart(Array(chart.values.enumerated()), id: \.offset) { pair in
                let label = chart.labels[pair.offset]
                switch chart.kind {
                case .bar:
                    BarMark(
                        x: .value("Category", label),
                        y: .value("Value", pair.element)
                    )
                    .foregroundStyle(Color.accentColor)
                    .cornerRadius(3)
                case .line:
                    LineMark(
                        x: .value("Category", label),
                        y: .value("Value", pair.element)
                    )
                    .foregroundStyle(Color.accentColor)
                    .interpolationMethod(.monotone)
                    PointMark(
                        x: .value("Category", label),
                        y: .value("Value", pair.element)
                    )
                    .foregroundStyle(Color.accentColor)
                }
            }
            .chartLegend(.hidden)
            .frame(height: 220)
            .accessibilityLabel(chart.accessibilitySummary)
            .accessibilityElement(children: .ignore)

            if let caption = chart.caption, !caption.isEmpty {
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(Color.readingSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.45), lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Paper

/// One report section rendered as a readable page: a small section label (so the
/// author's own H1 can be the document title), then the structured document.
struct ReportPaper: View {
    let section: ReportSection
    let content: String

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 7) {
                Image(systemName: section.icon)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.readingSecondary)
                    .accessibilityHidden(true)
                Text(section.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.readingSecondary)
                Spacer(minLength: 8)
                Text(wordCountText)
                    .font(.caption)
                    .foregroundStyle(Color.readingSecondary)
            }
            ReportMarkdownView(content: content)
        }
        .padding(.horizontal, 26)
        .padding(.vertical, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
    }

    private var wordCountText: String {
        let words = content.split(whereSeparator: { $0.isWhitespace }).count
        guard words > 0 else { return "" }
        let minutes = max(1, Int((Double(words) / 220.0).rounded(.up)))
        return "\(words.formatted()) words · \(minutes) min read"
    }
}
