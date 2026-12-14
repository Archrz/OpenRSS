import SwiftUI

extension SettingsView {
    var sidebar: some View {
        VStack(alignment: .leading, spacing: 8) {
            Color.clear.frame(height: 28)
            searchField
            ForEach(SettingsCategory.allCases, id: \.self) { item in
                categoryRow(item)
                if expanded.contains(item) {
                    ForEach(item.subsections, id: \.self) { name in
                        subsectionRow(item, name)
                    }
                }
            }
            Spacer()
        }
        .padding(16)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search settings…", text: $query).textFieldStyle(.plain)
        }
        .padding(8)
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.quaternary))
        .padding(.bottom, 8)
    }

    private func subsectionRow(_ item: SettingsCategory, _ name: String)
        -> some View
    {
        Button {
            open(item, name)
        } label: {
            Text(name)
                .foregroundStyle(
                    query.isEmpty && category == item && target == name
                        ? .primary : .secondary
                )
                .padding(.vertical, 4)
                .padding(.leading, Style.space32)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func categoryRow(_ item: SettingsCategory) -> some View {
        let isExpanded = expanded.contains(item)
        return Button {
            open(item, "")
            if isExpanded {
                expanded.remove(item)
            } else {
                expanded.insert(item)
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "chevron.right")
                    .font(.ui(11))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                Text(item.rawValue)
                Spacer()
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                query.isEmpty && category == item && target.isEmpty
                    ? Color.accentColor.opacity(0.18) : .clear,
                in: RoundedRectangle(cornerRadius: 6)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func open(_ item: SettingsCategory, _ name: String) {
        query = ""
        category = item
        target = name
    }
}
