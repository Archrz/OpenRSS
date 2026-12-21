import WebKit

enum PageCleaner {
    static var rules: WKContentRuleList?

    static func prepare() {
        WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: "reader", encodedContentRuleList: ruleJSON
        ) { list, _ in
            rules = list
        }
    }

    static func install(in controller: WKUserContentController) {
        if let rules {
            controller.add(rules)
        }
    }
}
