import AppKit
import PDFKit
import UniformTypeIdentifiers
import WebKit

enum ReportExportFormat: String, CaseIterable, Identifiable {
    case pdf
    case html
    case markdown

    var id: String { rawValue }

    var label: String {
        switch self {
        case .pdf: return "PDF…"
        case .html: return "HTML…"
        case .markdown: return "Markdown…"
        }
    }

    var longLabel: String {
        switch self {
        case .pdf: return "Export PDF…"
        case .html: return "Export HTML…"
        case .markdown: return "Export Markdown…"
        }
    }

    var fileExtension: String {
        switch self {
        case .pdf: return "pdf"
        case .html: return "html"
        case .markdown: return "md"
        }
    }

    var contentType: UTType {
        switch self {
        case .pdf: return .pdf
        case .html: return .html
        case .markdown: return UTType(filenameExtension: "md") ?? .plainText
        }
    }
}

enum ReportExportError: LocalizedError {
    case noReport
    case renderingFailed(String)
    case noWindow

    var errorDescription: String? {
        switch self {
        case .noReport: return "There is no completed report to export yet."
        case .renderingFailed(let detail): return "The report could not be rendered: \(detail)"
        case .noWindow: return "The Security Analysis Agents window is not available."
        }
    }
}

/// Save, copy and share a completed run. Every format is produced from the same
/// `ReportExportDocument` the Run screen displays, so headings, tables and
/// charts survive export instead of degrading to plain text.
@MainActor
enum ReportExporter {
    // MARK: Save panel

    /// Present a save panel and write the chosen format. Returns the saved URL,
    /// or nil when the user cancelled.
    static func export(document: ReportExportDocument, format: ReportExportFormat) async throws -> URL? {
        let panel = NSSavePanel()
        panel.title = "Export \(document.ticker) Report"
        panel.prompt = "Export"
        panel.nameFieldStringValue = "\(document.fileStem).\(format.fileExtension)"
        panel.canCreateDirectories = true
        panel.allowedContentTypes = [format.contentType]
        panel.isExtensionHidden = false
        guard panel.runModal() == .OK, let url = panel.url else { return nil }

        let data: Data
        switch format {
        case .markdown:
            data = Data(document.combinedMarkdown.utf8)
        case .html:
            data = Data(ReportHTMLRenderer.html(for: document).utf8)
        case .pdf:
            data = try await pdfData(for: document)
        }
        try data.write(to: url, options: .atomic)
        return url
    }

    // MARK: Read / share helpers

    static func html(document: ReportExportDocument) -> String {
        ReportHTMLRenderer.html(for: document)
    }

    static func markdown(document: ReportExportDocument) -> String {
        document.combinedMarkdown
    }

    /// Put the report on the pasteboard as rich HTML/RTF plus a Markdown
    /// fallback. Notes and Mail receive real headings, tables and emphasis.
    static func copy(document: ReportExportDocument) throws {
        let html = ReportHTMLRenderer.html(for: document)
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()

        let htmlData = Data(html.utf8)
        let rich = NSAttributedString(
            html: htmlData,
            options: [
                .documentType: NSAttributedString.DocumentType.html,
                .characterEncoding: String.Encoding.utf8.rawValue,
            ],
            documentAttributes: nil
        )
        if let rich {
            let rtf = try? rich.data(
                from: NSRange(location: 0, length: rich.length),
                documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]
            )
            if let rtf {
                pasteboard.setData(rtf, forType: .rtf)
            }
        }
        pasteboard.setString(html, forType: .html)
        pasteboard.setString(document.combinedMarkdown, forType: .string)
    }

    /// Render the exported document to PDF via WebKit. The HTML stylesheet
    /// carries a print layout so the PDF has the same headings, tables, and
    /// charts as the on-screen report.
    static func pdfData(for document: ReportExportDocument) async throws -> Data {
        let html = ReportHTMLRenderer.html(for: document)
        let host = PDFWebViewHost()
        return try await host.renderPaginated(html)
    }

    /// Write a share-ready PDF to a stable temporary location and return it.
    static func sharePDFURL(for document: ReportExportDocument) async throws -> URL {
        let data = try await pdfData(for: document)
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SecurityAnalysisAgentsShare", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("\(document.fileStem).pdf")
        try data.write(to: url, options: .atomic)
        return url
    }
}

// MARK: - Offscreen WebKit PDF renderer

@MainActor
private final class PDFWebViewHost: NSObject, WKNavigationDelegate {
    private let webView: WKWebView
    private var loadContinuation: CheckedContinuation<Void, Error>?

    override init() {
        let configuration = WKWebViewConfiguration()
        webView = WKWebView(
            frame: NSRect(x: 0, y: 0, width: 794, height: 1123),
            configuration: configuration
        )
        super.init()
        webView.navigationDelegate = self
    }

    /// Render the HTML into normal 612 × 792 pt (US Letter) pages.
    ///
    /// `WKWebView.createPDF` with no rect returns one enormous page (we
    /// measured 794 × 14,400 pt for a seven-section report), which is not a
    /// document anybody can page through. We instead ask the page for its
    /// top-level block positions, cut only at block boundaries (never through a
    /// line of prose), capture each slice with `WKPDFConfiguration.rect`, and
    /// place the slices on Letter-sized pages. Text stays vector/selectable.
    func renderPaginated(_ html: String) async throws -> Data {
        try await load(html)
        let rects = try await pageRects()
        guard !rects.isEmpty else {
            throw ReportExportError.renderingFailed("The report has no printable content.")
        }
        var pages: [PDFPage] = []
        for rect in rects {
            let data = try await snapshot(rect)
            if let document = PDFDocument(data: data), let page = document.page(at: 0) {
                pages.append(page)
            }
        }
        guard !pages.isEmpty else {
            throw ReportExportError.renderingFailed("WebKit returned no PDF pages.")
        }
        return try assembleLetter(pages)
    }

    // MARK: Load

    private func load(_ html: String) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            self.loadContinuation = continuation
            webView.loadHTMLString(html, baseURL: nil)
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loadContinuation?.resume()
        loadContinuation = nil
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finish(with: error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finish(with: error)
    }

    private func finish(with error: Error) {
        loadContinuation?.resume(throwing: error)
        loadContinuation = nil
    }

    // MARK: Slicing

    /// Ask the DOM for its top-level block boxes, then greedily group whole
    /// blocks into page-sized slices. A page never starts with an orphaned
    /// heading: the heading is carried to the next page with its content.
    private func pageRects() async throws -> [CGRect] {
        let script = """
        (() => {
          const H = 900;
          const blocks = Array.from(document.querySelectorAll('article > header, article > nav, article section > *'))
            .map(el => {
              const r = el.getBoundingClientRect();
              return { el, top: r.top + window.scrollY, bottom: r.bottom + window.scrollY };
            })
            .filter(b => b.bottom - b.top > 0.5);
          if (!blocks.length) return [];
          const isHeading = el => /^H[1-6]$/.test(el.tagName);
          const pages = [];
          let start = blocks[0].top;
          let end = start;
          for (let i = 0; i < blocks.length; i++) {
            const b = blocks[i];
            if (b.bottom - start > H && end > start) {
              let breakIndex = i;
              while (breakIndex > 0 && isHeading(blocks[breakIndex - 1].el) &&
                     blocks[breakIndex - 1].top > start) {
                breakIndex -= 1;
              }
              const breakTop = blocks[breakIndex].top;
              pages.push([start, Math.max(breakTop, start + 1)]);
              start = breakTop;
              end = b.bottom;
            } else {
              end = Math.max(end, b.bottom);
            }
          }
          pages.push([start, end]);
          return pages.map(p => ({
            x: 0,
            y: p[0],
            width: window.innerWidth,
            height: Math.max(p[1] - p[0], 1)
          }));
        })()
        """
        let value = try await webView.evaluateJavaScript(script)
        guard let dictionaries = value as? [[String: Any]] else { return [] }
        return dictionaries.compactMap { entry in
            guard let x = entry["x"] as? Double,
                  let y = entry["y"] as? Double,
                  let width = entry["width"] as? Double,
                  let height = entry["height"] as? Double,
                  width > 0, height > 0 else { return nil }
            return CGRect(x: x, y: y, width: width, height: height)
        }
    }

    private func snapshot(_ rect: CGRect) async throws -> Data {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, Error>) in
            let configuration = WKPDFConfiguration()
            configuration.rect = rect
            webView.createPDF(configuration: configuration) { result in
                continuation.resume(with: result)
            }
        }
    }

    /// Place each captured slice on a 612 × 792 pt page, top-aligned and centred
    /// horizontally. Tall slices (a single table can be longer than a page) are
    /// scaled down to fit instead of being clipped.
    private func assembleLetter(_ pages: [PDFPage]) throws -> Data {
        let pageWidth: CGFloat = 612
        let pageHeight: CGFloat = 792
        let topMargin: CGFloat = 36
        let bottomMargin: CGFloat = 44
        let availableHeight = pageHeight - topMargin - bottomMargin

        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &box, nil) else {
            throw ReportExportError.renderingFailed("Could not create a PDF context.")
        }
        for page in pages {
            guard let pageRef = page.pageRef else { continue }
            let source = pageRef.getBoxRect(.mediaBox)
            guard source.width > 0, source.height > 0 else { continue }
            let scale = min(pageWidth / source.width, availableHeight / source.height)
            let drawnWidth = source.width * scale
            let drawnHeight = source.height * scale
            context.beginPDFPage(nil)
            context.saveGState()
            context.clip(to: CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight))
            context.translateBy(x: (pageWidth - drawnWidth) / 2, y: pageHeight - topMargin - drawnHeight)
            context.scaleBy(x: scale, y: scale)
            context.drawPDFPage(pageRef)
            context.restoreGState()
            context.endPDFPage()
        }
        context.closePDF()
        return data as Data
    }
}
