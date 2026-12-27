/// The `{lang}` placeholder in name rule patterns: any language as an ISO 639
/// code ("en", "eng", "fre"), its English name ("French") or its own name
/// ("Français"), in any case. It is replaced before the pattern is compiled,
/// so it counts as six characters toward the pattern length limit. The Web UI
/// replaces it with the same expression (`webui/src/languages.ts`).
enum NameRuleLanguages {
    static let placeholder = "{lang}"

    /// `pattern` with every unescaped placeholder replaced by the language expression.
    static func expanded(_ pattern: String) -> String {
        guard pattern.contains(placeholder) else { return pattern }
        var result = ""
        var index = pattern.startIndex
        while index < pattern.endIndex {
            if pattern[index] == "\\" {
                let next = pattern.index(after: index)
                let end = next < pattern.endIndex ? pattern.index(after: next) : next
                result += pattern[index..<end]
                index = end
            } else if pattern[index...].hasPrefix(placeholder) {
                result += expression
                index = pattern.index(index, offsetBy: placeholder.count)
            } else {
                result.append(pattern[index])
                index = pattern.index(after: index)
            }
        }
        return result
    }
}
