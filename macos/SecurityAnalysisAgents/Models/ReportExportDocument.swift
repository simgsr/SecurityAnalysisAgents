import Foundation

struct ReportExportSection: Identifiable {
    let id: String
    let title: String
    let markdown: String
}

/// The reader-facing document used by Export, Copy and Share.
/// It is assembled from the same sections the Run screen shows, in the same
/// order (Investment Committee Brief first).
struct ReportExportDocument {
    let ticker: String
    let analysisDate: String
    let provider: String
    let signal: String?
    let generatedAt: Date
    let sections: [ReportExportSection]

    var title: String {
        "\(ticker) — Security Analysis Report"
    }

    var subtitle: String {
        var parts: [String] = []
        if !analysisDate.isEmpty { parts.append("Analysis date \(analysisDate)") }
        if !provider.isEmpty { parts.append(provider) }
        if let signal, !signal.isEmpty { parts.append("Signal: \(signal)") }
        return parts.joined(separator: " · ")
    }

    var fileStem: String {
        let tickerPart = ticker.replacingOccurrences(of: "/", with: "-")
        let datePart = analysisDate.isEmpty ? "" : "_\(analysisDate)"
        return "\(tickerPart)\(datePart)_report"
    }

    /// One Markdown file with every section. Chart fences are kept intact so
    /// the document can be re-rendered by any Markdown reader that knows them.
    var combinedMarkdown: String {
        var parts: [String] = []
        parts.append("# \(title)")
        if !subtitle.isEmpty {
            parts.append("*\(subtitle)*")
        }
        parts.append("_Generated \(ReportExportDate.long(generatedAt)) by Security Analysis Agents. Research, not financial advice._")
        parts.append("## Contents")
        parts.append(sections.enumerated().map { index, section in
            "\(index + 1). \(section.title)"
        }.joined(separator: "\n"))
        for section in sections {
            parts.append("---")
            parts.append("## \(section.title)")
            parts.append(section.markdown.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return parts.joined(separator: "\n\n") + "\n"
    }
}

enum ReportExportDate {
    static func long(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}
