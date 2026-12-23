import Foundation

let syntax = """
    Query syntax: words match any of them; a+b requires both; "exact phrase"; -word excludes; \
    feed:name; author:name; site:example.com; title:word; after:2026-12-01 or after:30d; before:2026-12-01; is:unread, is:read or is:starred. \
    Example: android+cve after:30d is:unread -sponsored
    """

let tools:
    [(
        name: String, description: String, properties: [String: Any],
        required: [String], run: ([String: Any]) -> Any
    )] = [
        (
            "search",
            "Search the titles, summaries and text of stored articles. Words match the start of words. With words, results are best matches first; with only operators or no query they are the newest first. With sort newest, results with a search word in the title come before body-only mentions, each group newest first. Each result has in_title, true when a search word is in the title and false when it only appears in the text, so a passing mention can be skipped. The same story from several feeds is shown once, with also_in and copies. Looks at the best 500 matches. When next_offset is returned, pass it as offset for the next page. \(syntax)",
            [
                "query": ["type": "string"],
                "limit": [
                    "type": "integer", "description": "Default 10, at most 50.",
                ],
                "offset": ["type": "integer"],
                "sort": [
                    "type": "string", "enum": ["best", "newest"],
                    "description": "Default best with words, newest without.",
                ],
                "snippet_words": [
                    "type": "integer",
                    "description": "Snippet length. Default 24, at most 64.",
                ],
            ],
            [], search
        ),
        (
            "read",
            "Get the text of up to 10 articles by the ids from a search.",
            [
                "ids": ["type": "array", "items": ["type": "integer"]],
                "max_chars": [
                    "type": "integer",
                    "description":
                        "Per article. Default 6000, at most 20000. truncated says if text was cut.",
                ],
                "find": [
                    "type": "string",
                    "description":
                        "Optional regular expression. Returns up to 5 excerpts around matches as excerpts.",
                ],
            ],
            ["ids"], article
        ),
        (
            "count",
            "Count unique matches of a regular expression in the title, summary and text of the articles that match the query, such as CVE ids with CVE-\\d{4}-\\d{4,}. The same story from several feeds counts once. Returns the top matches (limit, default 10) with the number of stories, a context excerpt and example article ids. \(syntax)",
            [
                "pattern": ["type": "string"], "query": ["type": "string"],
                "limit": [
                    "type": "integer",
                    "description":
                        "Top matches to return. Default 10, at most 50.",
                ],
            ],
            ["pattern"], count
        ),
    ]

let toolMeta: [String: (title: String, output: [String: Any])] = [
    "search": (
        "Search articles",
        [
            "articles": ["type": "array", "items": ["type": "object"]],
            "next_offset": ["type": "integer"],
            "corrected_to": ["type": "string"],
        ]
    ),
    "read": ("Read articles", ["articles": ["type": "array", "items": ["type": "object"]]]),
    "count": (
        "Count matches",
        [
            "articles_scanned": ["type": "integer"],
            "stories_scanned": ["type": "integer"],
            "stories_with_matches": ["type": "integer"],
            "unique_matches": ["type": "integer"],
            "top": ["type": "array", "items": ["type": "object"]],
        ]
    ),
]
