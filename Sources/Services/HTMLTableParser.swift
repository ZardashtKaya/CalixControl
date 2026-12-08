import Foundation

/// Lightweight, dependency-free HTML table and text extractor for Calix 844G-1
/// CGI/CMD endpoints that return HTML fragments (e.g., QoS classifications,
/// NAT tables, routing tables, UPnP port mappings, or device logs).
enum HTMLTableParser: Sendable {

    struct ParsedTable: Sendable, Hashable {
        let headers: [String]
        let rows: [[String]]

        /// Maps each data row into a dictionary keyed by its corresponding header column.
        var keyedRows: [[String: String]] {
            guard !headers.isEmpty else { return [] }
            return rows.map { row in
                var dict: [String: String] = [:]
                for (index, header) in headers.enumerated() where index < row.count {
                    dict[header] = row[index]
                }
                return dict
            }
        }

        var isEmpty: Bool { rows.isEmpty }
    }

    /// Parses all `<table>...</table>` blocks found in the given HTML document or fragment.
    static func parseTables(from html: String) -> [ParsedTable] {
        let tableBlocks = matches(in: html, pattern: #"<table\b[^>]*>([\s\S]*?)</table>"#)
        if tableBlocks.isEmpty {
            // Fallback: HTML fragment containing raw <tr> rows without a <table> wrapper
            let parsed = parseSingleBlock(html)
            return (parsed.headers.isEmpty && parsed.rows.isEmpty) ? [] : [parsed]
        }
        return tableBlocks.map { parseSingleBlock($0) }
    }

    /// Parses the first `<table>` (or raw `<tr>` sequence) in the given HTML string.
    static func parseFirstTable(from html: String) -> ParsedTable? {
        parseTables(from: html).first
    }

    /// Extracts all `<tr>` rows (each as an array of cleaned cell strings) regardless of `<th>`/`<td>`.
    static func parseRows(from html: String) -> [[String]] {
        let rowBlocks = matches(in: html, pattern: #"<tr\b[^>]*>([\s\S]*?)</tr>"#)
        return rowBlocks.compactMap { rowHTML in
            let cells = matches(in: rowHTML, pattern: #"<(?:td|th)\b[^>]*>([\s\S]*?)</(?:td|th)>"#)
                .map { cleanCellText($0) }
            return cells.isEmpty ? nil : cells
        }
    }

    /// Extracts text inside `<pre>` or `<textarea>` tags if present, falling back to stripped plain text.
    static func extractLogText(from html: String) -> String {
        if let pre = matches(in: html, pattern: #"<pre\b[^>]*>([\s\S]*?)</pre>"#).first {
            return decodeHTMLEntities(pre).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let textarea = matches(in: html, pattern: #"<textarea\b[^>]*>([\s\S]*?)</textarea>"#).first {
            return decodeHTMLEntities(textarea).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return stripHTMLTags(html)
    }

    /// Strips HTML tags while preserving line breaks for `<br>` and block-level closing tags.
    static func stripHTMLTags(_ html: String) -> String {
        var text = html
        // Convert <br> and block endings to newlines before stripping tags
        text = text.replacingOccurrences(
            of: #"<br\s*/?>"#,
            with: "\n",
            options: [.regularExpression, .caseInsensitive]
        )
        text = text.replacingOccurrences(
            of: #"</(?:p|div|li|tr)>"#,
            with: "\n",
            options: [.regularExpression, .caseInsensitive]
        )
        // Remove <script> and <style> blocks completely
        text = text.replacingOccurrences(
            of: #"<(?:script|style)\b[^>]*>[\s\S]*?</(?:script|style)>"#,
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        // Strip remaining tags
        text = text.replacingOccurrences(
            of: #"<[^>]+>"#,
            with: "",
            options: .regularExpression
        )
        text = decodeHTMLEntities(text)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Decodes standard named and numeric HTML character entities.
    static func decodeHTMLEntities(_ input: String) -> String {
        var result = input
        let namedEntities: [(String, String)] = [
            ("&nbsp;", " "),
            ("&amp;", "&"),
            ("&lt;", "<"),
            ("&gt;", ">"),
            ("&quot;", "\""),
            ("&#39;", "'"),
            ("&apos;", "'"),
            ("&ndash;", "–"),
            ("&mdash;", "—")
        ]
        for (entity, replacement) in namedEntities {
            result = result.replacingOccurrences(of: entity, with: replacement)
        }

        // Decode decimal numeric entities: &#NNN;
        if result.contains("&#") {
            result = replaceRegex(in: result, pattern: #"&#(\d+);"#) { groups in
                guard let code = UInt32(groups[1]), let scalar = UnicodeScalar(code) else {
                    return groups[0]
                }
                return String(scalar)
            }
            // Decode hex numeric entities: &#xHHH;
            result = replaceRegex(in: result, pattern: #"&#[xX]([0-9A-Fa-f]+);"#) { groups in
                guard let code = UInt32(groups[1], radix: 16), let scalar = UnicodeScalar(code) else {
                    return groups[0]
                }
                return String(scalar)
            }
        }
        return result
    }

    // MARK: - Private Helpers

    private static func parseSingleBlock(_ blockHTML: String) -> ParsedTable {
        let rowBlocks = matches(in: blockHTML, pattern: #"<tr\b[^>]*>([\s\S]*?)</tr>"#)
        var headers: [String] = []
        var dataRows: [[String]] = []

        for rowHTML in rowBlocks {
            let thCells = matches(in: rowHTML, pattern: #"<th\b[^>]*>([\s\S]*?)</th>"#)
                .map { cleanCellText($0) }
            let tdCells = matches(in: rowHTML, pattern: #"<td\b[^>]*>([\s\S]*?)</td>"#)
                .map { cleanCellText($0) }

            if !thCells.isEmpty && tdCells.isEmpty {
                if headers.isEmpty {
                    headers = thCells
                }
            } else if !tdCells.isEmpty {
                dataRows.append(tdCells)
            } else if !thCells.isEmpty {
                // Mixed row containing both th and td
                let mixed = matches(in: rowHTML, pattern: #"<(?:td|th)\b[^>]*>([\s\S]*?)</(?:td|th)>"#)
                    .map { cleanCellText($0) }
                if !mixed.isEmpty {
                    dataRows.append(mixed)
                }
            }
        }

        return ParsedTable(headers: headers, rows: dataRows)
    }

    private static func cleanCellText(_ raw: String) -> String {
        let stripped = stripHTMLTags(raw)
        // Collapse horizontal whitespace runs while preserving single spaces
        let collapsed = stripped.replacingOccurrences(
            of: #"[ \t\r\n]+"#,
            with: " ",
            options: .regularExpression
        )
        return collapsed.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func matches(in text: String, pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(
            pattern: pattern,
            options: [.caseInsensitive]
        ) else {
            return []
        }
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.matches(in: text, options: [], range: nsRange).compactMap { match in
            guard match.numberOfRanges > 1,
                  let range = Range(match.range(at: 1), in: text) else {
                return nil
            }
            return String(text[range])
        }
    }

    private static func replaceRegex(
        in text: String,
        pattern: String,
        transform: ([String]) -> String
    ) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
            return text
        }
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        let allMatches = regex.matches(in: text, options: [], range: nsRange)
        guard !allMatches.isEmpty else { return text }

        var mutable = text
        for match in allMatches.reversed() {
            var groups: [String] = []
            for idx in 0..<match.numberOfRanges {
                if let range = Range(match.range(at: idx), in: mutable) {
                    groups.append(String(mutable[range]))
                } else {
                    groups.append("")
                }
            }
            if let fullRange = Range(match.range(at: 0), in: mutable) {
                mutable.replaceSubrange(fullRange, with: transform(groups))
            }
        }
        return mutable
    }
}
