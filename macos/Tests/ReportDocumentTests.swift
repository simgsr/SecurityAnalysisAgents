import XCTest
import PDFKit
import SwiftUI
import AppKit
@testable import SecurityAnalysisAgents

final class ReportDocumentParserTests: XCTestCase {
    func testHeadingsAndParagraphsStaySeparateBlocks() {
        let blocks = ReportDocumentParser.parse("""
        # PDD — Technical Report

        First paragraph with **bold** text.

        ## 1. Trend

        Second paragraph.
        """)

        XCTAssertEqual(blocks.count, 4)
        guard case .heading(let level, let text) = blocks[0] else { return XCTFail("expected heading") }
        XCTAssertEqual(level, 1)
        XCTAssertEqual(text, "PDD — Technical Report")
        guard case .paragraph(let first) = blocks[1] else { return XCTFail("expected paragraph") }
        XCTAssertEqual(first, "First paragraph with **bold** text.")
        guard case .heading(let subLevel, let subText) = blocks[2] else { return XCTFail("expected heading") }
        XCTAssertEqual(subLevel, 2)
        XCTAssertEqual(subText, "1. Trend")
        guard case .paragraph = blocks[3] else { return XCTFail("expected paragraph") }
    }

    func testGfmTableParsesHeaderRowsAndAlignment() {
        let markdown = """
        | # | Indicator | Why it matters |
        |---|---|---:|
        | 1 | `close_10_ema` | Fast trend trigger |
        | 2 | **RSI** | Momentum health |
        """
        let blocks = ReportDocumentParser.parse(markdown)
        guard blocks.count == 1, case .table(let table) = blocks[0] else {
            return XCTFail("expected one table")
        }
        XCTAssertEqual(table.headers, ["#", "Indicator", "Why it matters"])
        XCTAssertEqual(table.alignments, [.leading, .leading, .trailing])
        XCTAssertEqual(table.rows.count, 2)
        XCTAssertEqual(table.rows[0][1], "`close_10_ema`")
    }

    func testTableStopsAtBlankLineAndKeepsFollowingParagraph() {
        let markdown = """
        | A | B |
        |---|---|
        | 1 | 2 |

        After the table.
        """
        let blocks = ReportDocumentParser.parse(markdown)
        XCTAssertEqual(blocks.count, 2)
        guard case .table(let table) = blocks[0] else { return XCTFail("expected table") }
        XCTAssertEqual(table.rows, [["1", "2"]])
        guard case .paragraph(let text) = blocks[1] else { return XCTFail("expected paragraph") }
        XCTAssertEqual(text, "After the table.")
    }

    func testEscapedPipeInsideTableCellSurvives() {
        XCTAssertEqual(
            ReportDocumentParser.splitTableRow("| A | B \\| C | `x | y` |"),
            ["A", "B | C", "`x | y`"]
        )
    }

    func testNestedAndOrderedListsCarryTheirLevels() {
        let markdown = """
        1. First point
        2. Second point
           - nested detail
           - another nested detail
        3. Third point
        """
        let blocks = ReportDocumentParser.parse(markdown)
        guard blocks.count == 1, case .list(let list) = blocks[0] else {
            return XCTFail("expected one list")
        }
        XCTAssertTrue(list.ordered)
        XCTAssertEqual(list.items.count, 5)
        XCTAssertEqual(list.items.map(\.level), [0, 0, 1, 1, 0])
        XCTAssertEqual(list.items[0].marker, "1.")
        XCTAssertEqual(list.items[2].marker, "◦")
    }

    func testWrappedListLineContinuesPreviousItem() {
        let blocks = ReportDocumentParser.parse("""
        - First item that wraps
          onto a second line.
        - Second item.
        """)
        guard case .list(let list) = blocks.first else { return XCTFail("expected list") }
        XCTAssertEqual(list.items.count, 2)
        XCTAssertTrue(list.items[0].text.contains("onto a second line."))
    }

    func testChartFenceDecodesToChartBlock() {
        let markdown = """
        ```chart
        {"type":"bar","title":"Valuation multiples","subtitle":"TTM and forward","unit":"x",
         "labels":["P/E TTM","Forward P/E","P/B"],"values":[9.72,6.99,1.74],
         "caption":"Source: Fundamentals report, 2026-12-30"}
        ```
        """
        let blocks = ReportDocumentParser.parse(markdown)
        guard blocks.count == 1, case .chart(let chart) = blocks[0] else {
            return XCTFail("expected chart block")
        }
        XCTAssertEqual(chart.kind, .bar)
        XCTAssertEqual(chart.labels.count, 3)
        XCTAssertEqual(chart.values[0], 9.72, accuracy: 0.0001)
        XCTAssertEqual(chart.unit, "x")
        XCTAssertTrue(chart.accessibilitySummary.contains("P/E TTM"))
    }

    func testInvalidChartFallsBackToCodeBlockNotDroppedContent() {
        let blocks = ReportDocumentParser.parse("""
        ```chart
        {"type":"bar","title":"Broken","labels":["one","two"],"values":[1]}
        ```
        """)
        guard blocks.count == 1, case .code(let language, let text) = blocks[0] else {
            return XCTFail("expected code block fallback")
        }
        XCTAssertEqual(language, "chart")
        XCTAssertTrue(text.contains("Broken"))
    }

    func testBlockQuoteAndDividerParse() {
        let blocks = ReportDocumentParser.parse("> Quoted line\n\n---\n\nAfter")
        XCTAssertEqual(blocks.count, 3)
        guard case .quote(let inner) = blocks[0] else { return XCTFail("expected quote") }
        guard case .paragraph(let quoteText) = inner.first else { return XCTFail("expected quote paragraph") }
        XCTAssertEqual(quoteText, "Quoted line")
        XCTAssertEqual(blocks[1], .divider)
    }

    func testParseCacheReusesSameDocumentForSameContent() {
        let content = "# Same\n\nBody"
        let first = ReportDocumentStore.box(for: content)
        let second = ReportDocumentStore.box(for: content)
        XCTAssertTrue(first === second)
    }

    func testInlineMarkdownIsParsedPerRun() {
        let attributed = ReportDocumentStore.inline("**bold** and `code`")
        let runs = Array(attributed.runs)
        XCTAssertTrue(runs.contains { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true })
        XCTAssertTrue(runs.contains { $0.inlinePresentationIntent?.contains(.code) == true })
    }
}

final class ReportExportTests: XCTestCase {
    private func document() -> ReportExportDocument {
        ReportExportDocument(
            ticker: "PDD",
            analysisDate: "2026-12-30",
            provider: "Ollama · Local",
            signal: "Underweight",
            generatedAt: Date(timeIntervalSince1970: 1_800_000_000),
            sections: [
                ReportExportSection(
                    id: "final_report",
                    title: "Investment Committee Brief",
                    markdown: """
                    # PDD — Investment Committee Brief

                    *Analysis date · Rating: Underweight*

                    ## Executive Summary

                    **Trim** the position. P/E is 9.72x.

                    | Metric | Value |
                    |---|---:|
                    | P/E | 9.72x |
                    | Forward P/E | 6.99x |

                    ```chart
                    {"type":"bar","title":"Valuation multiples","subtitle":"TTM and forward","unit":"x","labels":["P/E TTM","Forward P/E"],"values":[9.72,6.99],"caption":"Source: Fundamentals report"}
                    ```
                    """
                ),
                ReportExportSection(
                    id: "market_report",
                    title: "Market Analysis",
                    markdown: "# Market\n\nPrice closed at **88.15**."
                ),
            ]
        )
    }

    func testCombinedMarkdownKeepsEverySectionAndChartFence() {
        let markdown = document().combinedMarkdown
        XCTAssertTrue(markdown.hasPrefix("# PDD — Security Analysis Report"))
        XCTAssertTrue(markdown.contains("*Analysis date 2026-12-30 · Ollama · Local · Signal: Underweight*"))
        XCTAssertTrue(markdown.contains("## Investment Committee Brief"))
        XCTAssertTrue(markdown.contains("## Market Analysis"))
        XCTAssertTrue(markdown.contains("```chart"))
        XCTAssertTrue(markdown.contains("Price closed at **88.15**."))
    }

    func testHTMLKeepsHeadingTableAndChartStructure() {
        let html = ReportHTMLRenderer.html(for: document())
        XCTAssertTrue(html.contains("<h3>PDD — Investment Committee Brief</h3>"))
        XCTAssertTrue(html.contains("<h4>Executive Summary</h4>"))
        XCTAssertTrue(html.contains("<table>"))
        XCTAssertTrue(html.contains("<td style=\"text-align:right\">9.72x</td>"))
        XCTAssertTrue(html.contains("<figure class=\"chart\">"))
        XCTAssertTrue(html.contains("<svg "))
        XCTAssertTrue(html.contains("<strong>Trim</strong>"))
        XCTAssertFalse(html.contains("```chart"))
        XCTAssertFalse(html.contains("|---"))
    }

    func testHTMLEscapesRawMarkup() {
        let doc = ReportExportDocument(
            ticker: "TEST",
            analysisDate: "",
            provider: "",
            signal: nil,
            generatedAt: Date(),
            sections: [
                ReportExportSection(id: "x", title: "Title <script>", markdown: "A & B <img src=x>")
            ]
        )
        let html = ReportHTMLRenderer.html(for: doc)
        XCTAssertTrue(html.contains("Title &lt;script&gt;"))
        XCTAssertTrue(html.contains("A &amp; B &lt;img src=x&gt;"))
        XCTAssertFalse(html.contains("<script>"))
    }

    @MainActor
    func testChartViewRendersANonEmptyImage() throws {
        let chart = ReportChart(
            kind: .bar,
            title: "Key price levels",
            subtitle: "HKD per unit",
            unit: "HKD",
            labels: ["Close", "50-DMA", "10 EMA", "VWMA", "Bollinger lower", "200-DMA"],
            values: [6.20, 6.199, 6.173, 6.1369, 6.03, 6.550],
            caption: "Source: Market Analyst report"
        )
        let renderer = ImageRenderer(
            content: ReportChartView(chart: chart)
                .frame(width: 620, height: 320)
                .background(Color.white)
                .environment(\.colorScheme, .light)
        )
        renderer.scale = 2
        let image = try XCTUnwrap(renderer.nsImage)
        let tiff = try XCTUnwrap(image.tiffRepresentation)
        let rep = try XCTUnwrap(NSBitmapImageRep(data: tiff))
        let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        XCTAssertGreaterThan(png.count, 1000)
        try png.write(to: URL(fileURLWithPath: "/tmp/report-chart-image.png"))
    }

    @MainActor
    func testPDFExportProducesPDFData() async throws {
        let data = try await ReportExporter.pdfData(for: document())
        XCTAssertGreaterThan(data.count, 1000)
        XCTAssertEqual(String(data: data.prefix(5), encoding: .ascii), "%PDF-")
        let pdf = try XCTUnwrap(PDFDocument(data: data))
        let firstPage = try XCTUnwrap(pdf.page(at: 0))
        let bounds = firstPage.bounds(for: .mediaBox)
        XCTAssertEqual(bounds.width, 612, accuracy: 0.5)
        XCTAssertEqual(bounds.height, 792, accuracy: 0.5)
        let text = pdf.string ?? ""
        XCTAssertTrue(text.contains("Investment Committee Brief"))
        XCTAssertTrue(text.contains("Executive Summary"))
        XCTAssertTrue(text.contains("9.72x"))
    }
}
