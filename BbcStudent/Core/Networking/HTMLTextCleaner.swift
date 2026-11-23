import Foundation

/// Converts HTML fragments from Moodle course descriptions and announcements into readable plain text.
enum HTMLTextCleaner {
    static func plainText(from html: String?) -> String {
        guard let html, !html.isEmpty else { return "" }

        var text = html
        let blockReplacements: [(String, String)] = [
            ("(?i)<br\\s*/?>", "\n"),
            ("(?i)</p>", "\n\n"),
            ("(?i)</div>", "\n"),
            ("(?i)</li>", "\n"),
            ("(?i)<li[^>]*>", "• "),
            ("(?i)</h[1-6]>", "\n\n")
        ]

        for (pattern, replacement) in blockReplacements {
            text = text.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }

        // Strip remaining HTML tags cleanly.
        text = text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)

        // Decode common named and numeric HTML entities.
        let namedEntities: [String: String] = [
            "&nbsp;": " ",
            "&amp;": "&",
            "&lt;": "<",
            "&gt;": ">",
            "&quot;": "\"",
            "&#39;": "'",
            "&apos;": "'",
            "&auml;": "ä",
            "&ouml;": "ö",
            "&uuml;": "ü",
            "&Auml;": "Ä",
            "&Ouml;": "Ö",
            "&Uuml;": "Ü",
            "&szlig;": "ß",
            "&ndash;": "–",
            "&mdash;": "—",
            "&hellip;": "…"
        ]

        for (entity, decoded) in namedEntities {
            text = text.replacingOccurrences(of: entity, with: decoded)
        }

        text = decodeNumericEntities(in: text)

        // Collapse excessive blank lines and trailing whitespace.
        let lines = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }

        var collapsed: [String] = []
        var previousWasBlank = false
        for line in lines {
            if line.isEmpty {
                if !previousWasBlank && !collapsed.isEmpty {
                    collapsed.append("")
                }
                previousWasBlank = true
            } else {
                collapsed.append(line)
                previousWasBlank = false
            }
        }

        return collapsed.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func decodeNumericEntities(in text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: "&#(x?[0-9A-Fa-f]+);") else {
            return text
        }

        let nsText = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))
        guard !matches.isEmpty else { return text }

        let result = NSMutableString(string: text)
        for match in matches.reversed() {
            let codeRange = match.range(at: 1)
            let code = nsText.substring(with: codeRange)
            let scalarValue: UInt32?
            if code.lowercased().hasPrefix("x") {
                scalarValue = UInt32(code.dropFirst(), radix: 16)
            } else {
                scalarValue = UInt32(code, radix: 10)
            }
            if let scalarValue, let scalar = UnicodeScalar(scalarValue) {
                result.replaceCharacters(in: match.range, with: String(scalar))
            }
        }
        return result as String
    }
}
