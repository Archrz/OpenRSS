import SwiftUI

struct ArticleRow: View {
    let article: Article
    let badge: String?
    @AppStorage(Prefs.compactListKey) private var compact = Prefs.Default
        .compactList
    @AppStorage(Prefs.showSummariesKey) private var showSummaries = Prefs
        .Default.showSummaries

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(article.read ? Color.clear : Color.accentColor)
                .frame(width: 8, height: 8)
                .padding(.top, 6)
            VStack(alignment: .leading, spacing: compact ? 2 : 4) {
                Text(article.title)
                    .fontWeight(article.read ? .regular : .semibold)
                    .foregroundStyle(article.read ? .secondary : .primary)
                    .lineLimit(compact ? 1 : 2)
                if showSummaries, !compact, !article.summary.isEmpty {
                    Text(article.summary).font(.ui(12)).foregroundStyle(
                        .secondary
                    ).lineLimit(2)
                }
                HStack(spacing: 8) {
                    if article.starred {
                        Image(systemName: "star.fill").foregroundStyle(.yellow)
                    }
                    Text(article.feedTitle).lineLimit(1)
                    if let date = article.pubDate {
                        Text(timeLabel(date))
                    }
                    if let badge {
                        Text(badge).foregroundStyle(.tint)
                    }
                }
                .font(.ui(11))
                .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, compact ? 2 : 8)
    }
}
