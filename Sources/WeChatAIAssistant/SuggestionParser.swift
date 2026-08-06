import Foundation

// Parse the model's raw reply text into individual suggestions.
// The prompt asks the model to separate suggestions with `delimiter`.
enum SuggestionParser {
    static let delimiter = "|||"

    static func parse(_ text: String) -> [String] {
        text.components(separatedBy: delimiter)
            .map { stripLeadingNumber($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            .filter { !$0.isEmpty }
    }

    // Remove a leading "1. " / "1、" style ordinal the model may add despite instructions.
    private static func stripLeadingNumber(_ s: String) -> String {
        guard let range = s.range(of: #"^\s*\d+\s*[.、)]\s*"#, options: .regularExpression) else { return s }
        return String(s[range.upperBound...])
    }
}
