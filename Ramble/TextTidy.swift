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

    /// Small cleanup models sometimes answer a dictated question or request instead of tidying it
    /// ("What are the key takeaways" -> "Key takeaways are not provided in the transcript."), or rephrase it
    /// as if replying ("the best way to pitch myself" -> "the best way to pitch yourself").
    /// Tidying only deletes and fixes a few words, so a real cleanup keeps most of what was said, adds
    /// little and never brings in a pronoun that was not said.
    static func isRewrite(_ output: String, of input: String) -> Bool {
        func words(_ text: String) -> [String] {
            text.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
                .split { !($0.isLetter || $0.isNumber || $0 == "'") }.map(String.init)
        }
        let said = Set(words(input)), wrote = words(output)
        guard said.count >= 3, !wrote.isEmpty else { return false }  // too short to judge; all fillers
        // Digits don't count as new: "twelve hundred" -> "1,200" is a normal edit.
        let added = wrote.filter { !said.contains($0) && !$0.allSatisfy(\.isNumber) }
        let kept = said.intersection(wrote).count
        return added.count > max(2, said.count / 4) || kept * 2 < said.count
            || added.contains { pronouns.contains(String($0.prefix { $0 != "'" })) }  // "you're" counts as "you"
    }

    private static let pronouns: Set<String> = [
        "i", "me", "my", "mine", "myself", "we", "us", "our", "ours", "ourselves",
        "you", "your", "yours", "yourself", "yourselves", "he", "him", "his", "himself",
        "she", "her", "hers", "herself", "they", "them", "their", "theirs", "themselves",
    ]
}
