import Foundation

/// SpeechTranscriber's Chinese finals often end without `。` (2 of 6 sentences kept it on the gap sample) and carry a space
/// before full-width punctuation (`路线图 ，请…`). A sentence on screen, in the transcript and sent to translation should
/// read as one, so finished Chinese sentences get both fixed. Interims are left alone: they change faster than the eye reads.
public enum ChinesePunctuation {
    /// Marks that already end a sentence (half-width ones appear after a Latin word such as `OK?`).
    private static let endMarks: Set<Character> = ["。", "！", "？", "…", "!", "?", "."]
    /// A pause written as a comma at the very end: the sentence ended there.
    private static let trailingPauses: Set<Character> = ["，", "、", ",", "；", ";"]
    /// Closing quotes and brackets that may follow the end mark (`他说“好的。”`).
    private static let closers: Set<Character> = ["”", "’", "」", "』", "）", ")", "】", "》", "\""]

    private static let spaceBefore = try! NSRegularExpression(pattern: "\\s+(?=[，。！？、；：）」』”】》])")
    private static let spaceAfter = try! NSRegularExpression(pattern: "(?<=[，。！？、；：（「『“【《])\\s+")

    /// `text` as a finished sentence in `language` (two-letter code). Anything other than Chinese is returned unchanged.
    public static func finalized(_ text: String, language: String) -> String {
        guard language == "zh", !text.isEmpty else { return text }
        var result = text
        for pattern in [spaceBefore, spaceAfter] {
            result = pattern.stringByReplacingMatches(in: result, range: NSRange(result.startIndex..., in: result), withTemplate: "")
        }
        let closing = result.reversed().prefix { closers.contains($0) }.count
        let body = result.dropLast(closing)
        guard let last = body.last, !endMarks.contains(last) else { return result }
        let sentence = trailingPauses.contains(last) ? body.dropLast() : body
        return String(sentence) + "。" + String(result.suffix(closing))
    }

    /// Whether a sentence ends with a sentence mark (benchmark statistic).
    public static func endsSentence(_ text: String) -> Bool {
        let body = text.reversed().drop { closers.contains($0) || $0.isWhitespace }
        return body.first.map(endMarks.contains) ?? false
    }

    /// Spaces next to full-width punctuation (benchmark statistic).
    public static func straySpaces(_ text: String) -> Int {
        [spaceBefore, spaceAfter].reduce(0) { $0 + $1.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text)) }
    }
}
