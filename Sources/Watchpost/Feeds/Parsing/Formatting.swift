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
    "EEE, dd MMM yyyy HH:mm zzz", "dd MMM yyyy HH:mm:ss zzz",
    "EEEE, dd-MMM-yy HH:mm:ss zzz", "EEE, dd MMM yy HH:mm:ss Z",
    "yyyy-MM-dd HH:mm:ss Z", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm",
    "yyyy-MM-dd", "dd MMM yyyy", "MMM d, yyyy HH:mm:ssZ",
    "MMM d, yyyy HH:mm:ss Z", "MMM d, yyyy HH:mm:ss", "MMMM d, yyyy HH:mm:ss",
    "MMM d, yyyy", "MMMM d, yyyy", "EEE, dd MMM yyyy HH:mm:ss",
    "EEE, dd MMM yyyy HH:mm:ss 'Z'", "EEE, dd MMM yyyy HH:mm 'Z'",
    "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss.SSS",
].map { format in
    let formatter = DateFormatter()
    formatter.timeZone = TimeZone(identifier: "UTC")
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = format
    return formatter
}

private let dateComment = try! NSRegularExpression(pattern: #"\s*\([^)]*\)$"#)
private let dateNewlines = try! NSRegularExpression(pattern: #"\s*\n\s*"#)

func parseDate(_ raw: String) -> Date? {
    let text = dateNewlines.replace(
        in: dateComment.replace(in: raw.trimmingCharacters(in: .whitespacesAndNewlines)))
    guard
        let date = isoDate.date(from: text) ?? isoDateFractional.date(
            from: text)
            ?? rfcDates.lazy.compactMap({ $0.date(from: text) }).first
    else { return nil }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar.component(.year, from: date) < 100
        ? calendar.date(byAdding: .year, value: 2000, to: date) : date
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

extension String {
    private static let namedEntities = [
        "nbsp": "\u{A0}", "lt": "<", "gt": ">", "quot": "\"", "apos": "'",
        "amp": "&", "ndash": "–", "mdash": "—", "hellip": "…", "lsquo": "‘",
        "rsquo": "’", "ldquo": "“", "rdquo": "”", "copy": "©", "reg": "®",
        "trade": "™", "laquo": "«", "raquo": "»", "middot": "·", "bull": "•",
        "euro": "€", "times": "×", "rarr": "→", "larr": "←", "deg": "°",
        "aacute": "á", "eacute": "é", "iacute": "í", "oacute": "ó",
        "uacute": "ú", "agrave": "à", "egrave": "è", "auml": "ä", "ouml": "ö",
        "uuml": "ü", "ntilde": "ñ", "oslash": "ø", "aring": "å",
        "ccedil": "ç", "szlig": "ß", "zwnj": "\u{200C}", "zwj": "\u{200D}",
        "shy": "\u{AD}", "thinsp": "\u{2009}", "ensp": "\u{2002}",
        "emsp": "\u{2003}",
    ]

    var entitiesDecoded: String {
        guard contains("&") else { return self }
        return replacing(#/&(#[0-9]+|#[xX][0-9a-fA-F]+|[a-zA-Z]+);/#) { match in
            let name = String(match.output.1)
            guard name.hasPrefix("#") else {
                return Self.namedEntities[name] ?? String(match.output.0)
            }
            let digits = name.dropFirst()
            let code =
                digits.first?.lowercased() == "x"
                ? UInt32(digits.dropFirst(), radix: 16) : UInt32(digits)
            return code.flatMap(Unicode.Scalar.init).map(String.init)
                ?? String(match.output.0)
        }
    }

    var cleanedTitle: String {
        var text = self
        for _ in 0..<3 {
            let next = Self.titleTag.replace(in: text).entitiesDecoded
            if next == text { break }
            text = next
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var plainText: String {
        Self.whitespaceRuns.replace(
            in: Self.anyTag.replace(in: self, with: " ").entitiesDecoded, with: " "
        ).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let titleTag = try! NSRegularExpression(
        pattern: #"</?(?:i|em|b|strong|sub|sup|span|a|u|small|mark|code|br|div|p)\b[^>]*>"#,
        options: [.caseInsensitive])
    private static let anyTag = try! NSRegularExpression(pattern: "<[^>]*>")
    private static let whitespaceRuns = try! NSRegularExpression(pattern: #"\s+"#)
}

func summarize(_ html: String, limit: Int = 220) -> String {
    let text = html.plainText
    return text.count > limit ? String(text.prefix(limit)) + "…" : text
}
