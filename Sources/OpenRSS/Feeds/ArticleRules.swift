import Foundation

extension ArticleExtractor {
    static let minimumLength = 300
    static let browserAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"
    static let containerTags: Set<String> = [
        "article", "main", "div", "section", "body",
    ]
    static let droppedTags: Set<String> = [
        "script", "style", "form", "iframe", "noscript", "button", "svg",
        "select", "input", "dialog", "template", "video", "object",
        "embed",
    ]
    static let structuralTags: Set<String> = [
        "nav", "aside", "header", "footer",
    ]
    static let keptTags: Set<String> = ["article", "main", "body", "html"]
    static let noiseWords: Set<String> = [
        "ad", "ads", "advert", "advertisement", "sponsored", "promo",
        "newsletter", "related", "share", "social", "comments", "comment",
        "subscribe", "author", "byline", "avatar", "headshot", "outbrain",
        "taboola", "cookie", "consent", "gdpr", "popup", "modal",
    ]
    static let noiseFragments = [
        "productcard", "product-card", "product-offer", "buy-button",
        "affiliate", "shopping-module", "deal-widget", "ecom-root", "hawk-",
        "collectionwidget", "collection-widget", "display-card", "display-item",
    ]
    static let allowedTags: Set<String> = [
        "p", "h1", "h2", "h3", "h4", "h5", "h6", "ul", "ol", "li", "blockquote",
        "pre", "code", "em", "strong", "b", "i", "a", "img", "figure",
        "figcaption", "br", "hr", "table", "thead", "tbody", "tr", "th", "td",
        "sup", "sub", "audio",
    ]
    static let voidTags: Set<String> = ["br", "hr", "img"]
    static let blockTags: Set<String> = [
        "div", "ul", "ol", "li", "p", "section", "table", "tr", "td", "figure",
    ]
    static let accessPhrases = try! Regex(
        #"preview view of this article|thank you for your patience|already a subscriber|want all of the times|checking your access"#
    ).ignoresCase()
    static let paywallPhrases = try! Regex(
        #"må være abonnent|for å lese resten|resten av artikkelen|subscribe to (continue|read)|to continue reading|(sign|log) in to (continue|read)|subscribers only|subscriber-only"#
    ).ignoresCase()
}
