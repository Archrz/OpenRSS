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
    "yyyy-MM-dd", "dd MMM yyyy",
].map { format in
    let formatter = DateFormatter()
    formatter.timeZone = TimeZone(identifier: "UTC")
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = format
    return formatter
}

func parseDate(_ raw: String) -> Date? {
    let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        .replacingOccurrences(
            of: #"\s*\([^)]*\)$"#, with: "", options: .regularExpression)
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

extension String {
    private static let namedEntities = [
        "nbsp": "\u{A0}", "lt": "<", "gt": ">", "quot": "\"", "apos": "'",
        "amp": "&", "ndash": "–", "mdash": "—", "hellip": "…",
        "lsquo": "‘", "rsquo": "’", "ldquo": "“", "rdquo": "”",
        "copy": "©", "reg": "®", "trade": "™", "laquo": "«", "raquo": "»",
        "middot": "·", "bull": "•", "euro": "€", "times": "×", "rarr": "→",
        "larr": "←", "deg": "°", "aacute": "á", "eacute": "é", "iacute": "í",
        "oacute": "ó", "uacute": "ú", "agrave": "à", "egrave": "è",
        "auml": "ä", "ouml": "ö", "uuml": "ü", "ntilde": "ñ", "oslash": "ø",
        "zwnj": "\u{200C}", "zwj": "\u{200D}", "shy": "\u{AD}", "thinsp": "\u{2009}",
        "ensp": "\u{2002}", "emsp": "\u{2003}", "aring": "å", "ccedil": "ç", "szlig": "ß",
    ]

    var entitiesDecoded: String {
        guard contains("&") else { return self }
        var result = ""
        var rest = self[...]
        let pattern = #/&(#[0-9]+|#[xX][0-9a-fA-F]+|[a-zA-Z]+);/#
        while let match = rest.firstMatch(of: pattern) {
            result += rest[..<match.range.lowerBound]
            let name = String(match.output.1)
            var decoded: String?
            if name.hasPrefix("#") {
                let digits = name.dropFirst()
                let code =
                    digits.first == "x" || digits.first == "X"
                    ? UInt32(digits.dropFirst(), radix: 16)
                    : UInt32(digits)
                decoded = code.flatMap(Unicode.Scalar.init).map(String.init)
            } else {
                decoded = Self.namedEntities[name]
            }
            result += decoded ?? String(rest[match.range])
            rest = rest[match.range.upperBound...]
        }
        return result + rest
    }
}

func summarize(_ html: String, limit: Int = 220) -> String {
    let text = html.replacingOccurrences(
        of: "<[^>]*>", with: " ", options: .regularExpression
    ).entitiesDecoded.replacingOccurrences(
        of: #"\s+"#, with: " ", options: .regularExpression
    )
    .trimmingCharacters(in: .whitespaces)
    return text.count > limit ? String(text.prefix(limit)) + "…" : text
}
