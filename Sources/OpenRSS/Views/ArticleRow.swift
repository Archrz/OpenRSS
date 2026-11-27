import SwiftUI

struct ArticleRow: View {
    let article: Article
    let badge: String?

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(article.read ? Color.clear : Color.accentColor)
                .frame(width: 8, height: 8)
                .padding(.top, 6)
            VStack(alignment: .leading, spacing: 4) {
                Text(article.title)
                    .fontWeight(article.read ? .regular : .semibold)
                    .foregroundStyle(article.read ? .secondary : .primary)
                    .lineLimit(2)
                if !article.summary.isEmpty {
                    Text(article.summary).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                }
                HStack(spacing: 8) {
                    Text(article.feedTitle).lineLimit(1)
                    if let date = article.pubDate {
                        Text(date, format: .dateTime.hour().minute())
                    }
                    if let badge {
                        Text(badge).foregroundStyle(.tint)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 8)
    }
}
