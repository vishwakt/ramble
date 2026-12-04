import Foundation

/// Fixes small artifacts of converting spoken forms to written ones, so the text reads right
/// even with cleanup turned off.
enum TextTidy {
    static func apply(_ text: String) -> String {
        text
            // "France?." -> "France?" (a spoken "question mark" followed by the model's own period)
            .replacingOccurrences(of: #"([?!])\.(?=\s|$)"#, with: "$1", options: .regularExpression)
            // "France ?" -> "France?"
            .replacingOccurrences(of: #"[ \t]+([?!.,;:])(?=\s|$)"#, with: "$1", options: .regularExpression)
            // "France, ?" (a pause before a spoken "question mark") -> "France?"
            .replacingOccurrences(of: #"[,;:][ \t]*([?!.])(?=\s|$)"#, with: "$1", options: .regularExpression)
            // Trailing spaces at the end of a line.
            .replacingOccurrences(of: #"[ \t]+(?=\n)"#, with: "", options: .regularExpression)
            // "03:30 p.m." -> "3:30 p.m."
            .replacingOccurrences(of: #"(?<![\d:.])0(\d:\d\d)"#, with: "$1", options: .regularExpression)
            // "25 percent" -> "25%"
            .replacingOccurrences(of: #"(\d)\s+percent\b"#, with: "$1%", options: [.regularExpression, .caseInsensitive])
    }

    /// Small cleanup models sometimes hand the whole transcript back in quotes, as if quoting it.
    /// Drops quotes around the whole text unless the transcript itself started with one.
    static func unquote(_ output: String, input: String) -> String {
        for (open, close) in [("\"", "\""), ("\u{201C}", "\u{201D}")]
        where output.count > 2 && output.hasPrefix(open) && output.hasSuffix(close) && !input.hasPrefix(open) {
            let inner = output.dropFirst().dropLast()
            if !inner.contains(open) && !inner.contains(close) { return String(inner) }
        }
        return output
    }
}
