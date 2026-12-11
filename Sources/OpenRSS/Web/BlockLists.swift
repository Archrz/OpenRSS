import Foundation

extension PageCleaner {
    static let ruleJSON: String = {
        let blocked = adDomains + consentDomains
        var rules: [[String: Any]] = blocked.map { domain in
            [
                "trigger": [
                    "url-filter": "^https?://([^/]+\\.)?"
                        + domain.replacingOccurrences(of: ".", with: "\\."),
                    "resource-type": [
                        "image", "style-sheet", "script", "font", "raw",
                        "svg-document", "media",
                        "popup",
                    ],
                ],
                "action": ["type": "block"],
            ]
        }
        rules.append([
            "trigger": ["url-filter": ".*"],
            "action": [
                "type": "css-display-none",
                "selector": hiddenSelectors.joined(separator: ", "),
            ],
        ])
        let data =
            (try? JSONSerialization.data(withJSONObject: rules))
            ?? Data("[]".utf8)
        return String(decoding: data, as: UTF8.self)
    }()

    private static let adDomains = [
        "doubleclick.net", "googlesyndication.com", "googleadservices.com",
        "googletagservices.com",
        "googletagmanager.com", "google-analytics.com", "adservice.google.com",
        "amazon-adsystem.com",
        "adnxs.com", "taboola.com", "outbrain.com", "criteo.com", "criteo.net",
        "rubiconproject.com",
        "pubmatic.com", "openx.net", "adsrvr.org", "scorecardresearch.com",
        "connect.facebook.net",
        "ads-twitter.com", "moatads.com", "doubleverify.com",
        "adsafeprotected.com",
        "casalemedia.com",
        "33across.com", "sharethrough.com", "teads.tv", "smartadserver.com",
        "media.net",
        "revcontent.com",
        "mgid.com", "zedo.com", "advertising.com", "quantserve.com",
        "chartbeat.com", "hotjar.com",
        "permutive.com", "bidswitch.net", "lijit.com", "yieldmo.com",
        "gumgum.com", "adform.net",
        "cafemedia.com", "videoplayerhub.com", "adthrive.com", "raptive.com",
        "mediavine.com",
        "ezoic.net", "ezoic.com",
    ]

    private static let consentDomains = [
        "cookielaw.org", "onetrust.com", "cookiebot.com", "consensu.org",
        "didomi.io",
        "usercentrics.eu",
        "sourcepoint.com", "cookie-script.com", "cookieyes.com", "trustarc.com",
        "termly.io",
        "iubenda.com", "osano.com", "cookiefirst.com", "civiccomputing.com",
        "btloader.com",
        "blockthrough.com", "btserve.com",
    ]

    private static let hiddenSelectors = [
        "#onetrust-consent-sdk", "#CybotCookiebotDialog", "#didomi-host",
        ".qc-cmp2-container",
        "[id^='sp_message_container']", "#usercentrics-root", "#cookie-banner",
        ".cookie-banner",
        "#cookie-consent", ".cookie-consent", ".gdpr-banner",
        "[id*='cookie-notice']",
        "[class*='cookie-notice']",
        ".ad", ".ads", ".advert", ".advertisement", "ins.adsbygoogle",
        "[class*='ad-container']",
        "[class*='ad-slot']", "[class*='sponsored']", "[id^='google_ads']",
        "[id^='div-gpt-ad']",
        "[id*='ad-slot']", "[data-ad]", "[aria-label='Advertisement']",
        ".taboola", ".outbrain",
        "[id^='taboola']", "[id^='outbrain']", "iframe[src*='doubleclick']",
        "iframe[src*='googlesyndication']",
    ]
}
