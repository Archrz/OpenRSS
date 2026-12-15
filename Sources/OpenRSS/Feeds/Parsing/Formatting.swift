import Foundation

private let isoDate = ISO8601DateFormatter()

private let isoDateFractional: ISO8601DateFormatter = {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter
}()

private let rfcDates: [DateFormatter] = [
    "EEE, dd MMM yyyy HH:mm:ss Z", "EEE, d MMM yyyy HH:mm:ss Z",
    "EEE, dd MMM yyyy HH:mm:ss zzz",
    "dd MMM yyyy HH:mm:ss Z", "EEE, dd MMM yyyy HH:mm Z",
].map { format in
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = format
    return formatter
}

func parseDate(_ raw: String) -> Date? {
    let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if let date = isoDate.date(from: text) ?? isoDateFractional.date(from: text)
    {
        return date
    }
    return rfcDates.lazy.compactMap { $0.date(from: text) }.first
}

extension String {
    var htmlEscaped: String {
        replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(
            of: "<", with: "&lt;"
        )
        .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(
            of: "\"", with: "&quot;")
    }
}

func summarize(_ html: String, limit: Int = 220) -> String {
    let entities = [
        "&nbsp;": " ", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'",
        "&apos;": "'",
        "&amp;": "&",
    ]
    var text = html.replacingOccurrences(
        of: "<[^>]*>", with: " ", options: .regularExpression)
    for (entity, replacement) in entities {
        text = text.replacingOccurrences(of: entity, with: replacement)
    }
    text = text.replacingOccurrences(
        of: #"\s+"#, with: " ", options: .regularExpression
    )
    .trimmingCharacters(in: .whitespaces)
    return text.count > limit ? String(text.prefix(limit)) + "…" : text
}
