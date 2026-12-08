import Foundation

func htmlToMarkdown(_ html: String) -> String {
    var text = html
    func sub(_ pattern: String, _ template: String) {
        text = text.replacingOccurrences(
            of: pattern, with: template, options: .regularExpression)
    }
    sub(#"(?is)<(script|style)[^>]*>.*?</\1>"#, "")
    sub(#"(?is)<a\s[^>]*?href\s*=\s*"([^"]*)"[^>]*>(.*?)</a>"#, "[$2]($1)")
    for level in 1...6 {
        sub(
            "(?is)<h\(level)[^>]*>(.*?)</h\(level)>",
            "\n\n" + String(repeating: "#", count: level) + " $1\n\n")
    }
    sub(#"(?is)<(strong|b)(\s[^>]*)?>(.*?)</\1>"#, "**$3**")
    sub(#"(?is)<(em|i)(\s[^>]*)?>(.*?)</\1>"#, "*$3*")
    sub(#"(?i)<li(\s[^>]*)?>"#, "\n- ")
    sub(#"(?i)<br\s*/?>"#, "\n")
    sub(#"(?i)</(p|div|ul|ol|blockquote|figure|pre|tr)>"#, "\n\n")
    sub(#"<[^>]*>"#, "")
    for (entity, replacement) in [
        ("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""),
        ("&#39;", "'"), ("&apos;", "'"),
        ("&amp;", "&"),
    ] {
        text = text.replacingOccurrences(of: entity, with: replacement)
    }
    sub(#"[ \t]+\n"#, "\n")
    sub(#"\n{3,}"#, "\n\n")
    return text.trimmingCharacters(in: .whitespacesAndNewlines)
}

func articleMarkdown(title: String, link: String, html: String) -> String {
    "# \(title)\n\n\(link)\n\n\(htmlToMarkdown(html))\n"
}
