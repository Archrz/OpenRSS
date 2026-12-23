import Foundation

func plain(_ html: String) -> String {
    var result = html.replacingOccurrences(
        of: "<[^>]+>", with: " ", options: .regularExpression
    ).replacingOccurrences(
        of: "<[^>]*$", with: " ", options: .regularExpression
    )
    .replacingOccurrences(
        of: "^[^<>]*>", with: " ", options: .regularExpression)
    for (entity, character) in [
        ("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""),
        ("&#39;", "'"), ("&amp;", "&"),
    ] {
        result = result.replacingOccurrences(of: entity, with: character)
    }
    return result.replacingOccurrences(
        of: "\\s+", with: " ", options: .regularExpression
    ).trimmingCharacters(in: .whitespaces)
}

func context(_ body: String, _ range: Range<String.Index>, _ radius: Int)
    -> String
{
    let start =
        body.index(
            range.lowerBound, offsetBy: -radius, limitedBy: body.startIndex)
        ?? body.startIndex
    let end =
        body.index(range.upperBound, offsetBy: radius, limitedBy: body.endIndex)
        ?? body.endIndex
    return String(body[start..<end])
}
