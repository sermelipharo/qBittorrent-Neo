import Foundation
import Testing

struct NameRuleLanguagesTests {
    private func matches(_ pattern: String, _ text: String, caseSensitive: Bool = false) -> Bool {
        let rule = NameRule(category: .other, pattern: pattern, isCaseSensitive: caseSensitive)
        guard case .success(let regex) = NameRuleValidator.checked(rule) else { return false }
        return regex.firstMatch(in: text, range: NSRange(location: 0, length: text.utf16.count)) != nil
    }

    @Test func codesAndNamesInAnyCase() {
        let languages = [
            "en", "EN", "eng", "ita", "fre", "fra", "ger", "deu", "jpn",
            "French", "français", "Deutsch", "日本語", "русский", "Ancient Greek", "ancient.greek",
        ]
        for language in languages {
            #expect(matches("^{lang}$", language), "\(language)")
        }
        #expect(matches("^{lang}$", "Deutsch", caseSensitive: true))
        #expect(matches("^{lang}$", "DEUTSCH", caseSensitive: true))
    }

    @Test func otherWordsAreNotLanguages() {
        for word in ["Kumo", "DB", "Subs", "xyz", "Englishh", "und"] {
            #expect(!matches("^{lang}$", word), "\(word)")
        }
    }

    @Test func escapedPlaceholderStaysLiteral() {
        #expect(NameRuleLanguages.expanded(#"\{lang}"#) == #"\{lang}"#)
        #expect(NameRuleLanguages.expanded("x{lang}y") == "x" + NameRuleLanguages.expression + "y")
        #expect(matches(#"\{lang\}"#, "{lang}"))
    }

    @Test func placeholderCountsAsWrittenTowardTheLengthLimit() {
        let pattern = String(repeating: "a", count: NameRuleValidator.maxPatternLength - 6) + "{lang}"
        #expect(NameRuleValidator.quickIssue(NameRule(category: .other, pattern: pattern)) == nil)
    }
}
