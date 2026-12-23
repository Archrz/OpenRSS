import Foundation

extension ArticleExtractor {
    @TaskLocal static var lenient = false
    static var minimumLength: Int { lenient ? 80 : 300 }
    static let version = 9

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
    static let junkSources: [(name: String, pattern: String, sample: String)] =
        [
            (
                "subscribe prompts",
                #"please subscribe|unlimited access to|subscribe to my|sign in to your|exclusive subscriber content"#,
                "Please subscribe to read more"
            ),
            (
                "follow prompts",
                #"follow me on|you can reach out to|keep up with|add to favorites|add us as a preferred source"#,
                "Follow me on Mastodon"
            ),
            (
                "newsletter prompt",
                #"get more [^.]{0,80}(google feed|newsletter|stories)"#,
                "Get more of the best stories in our newsletter"
            ),
            (
                "affiliate disclosure",
                #"income earning auto affiliate|worth checking out on amazon|endorsed nor approved by future|we test and review vpn services|mystery gifts available"#,
                "We test and review VPN services"
            ),
            (
                "publisher blurb",
                #"serving tech enthusiasts for over|expand collapse|see full bio$"#,
                "Serving tech enthusiasts for over 20 years"
            ),
        ]
    private static func icu(_ pattern: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }
    static let junkSource = junkSources.map(\.pattern).joined(separator: "|")
    static let junkPhrases = try! Regex(junkSource).ignoresCase()
    static let junkPhrasesICU = icu(junkSource)
    static let accessPhrasesSource = #"preview view of this article|thank you for your patience|already a subscriber|want all of the times|checking your access"#
    static let accessPhrases = try! Regex(accessPhrasesSource).ignoresCase()
    static let accessPhrasesICU = icu(accessPhrasesSource)
    static let paywallPhrases = try! Regex(
        #"må være abonnent|allerede abonnent|læs videre for|for å lese resten|resten av artikkelen|subscribe to (continue|read)|to continue reading|(sign|log) in to (continue|read)|subscribers only|subscriber-only"#
    ).ignoresCase()
    static let authorBioSource = #"\b(is|was) (an?|the) [^.]{0,60}\b(writer|reporter|editor|journalist|columnist|contributor|correspondent)\b|\b(has|have) (been )?(reporting|writing|published over|covered)\b|\bI cover\b"#
    static let authorBio = try! Regex(authorBioSource).ignoresCase()
    static let authorBioICU = icu(authorBioSource)
    static let boilerplateSource = #"^(if you buy something from a link|we may (earn|receive) a commission|as an amazon associate)|^(published|updated|posted)\b[^.]{0,60}\b20\d\d|^(advertisement|sponsored|promoted|story continues|subscribe\b|sign up (for|to)|join (our|the) (newsletter|community)|join [\d,+]+|follow us|free daily newsletter|get our newsletter|read (more|next):?|related (articles|stories|posts|reading)\b|like this:|← back)"#
    static let boilerplate = try! Regex(boilerplateSource).ignoresCase()
    static let boilerplateICU = icu(boilerplateSource)
}
