import SwiftUI

extension SettingsView {
    var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        header
                        Text(query.isEmpty ? category.rawValue : "Results")
                            .font(.ui(22, .semibold)).padding(.bottom, 16)
                            .id("top")
                        if let problem = settingsFile.error {
                            Text(problem).font(.ui(12)).foregroundStyle(.red)
                                .padding(.bottom, 16)
                        }
                        generalSection
                        appearanceSection
                        readingSection
                        librarySection
                    }
                    .padding(.horizontal, Style.space24)
                    .padding(.bottom, Style.space24)
                }
                .task(id: "\(category.rawValue)/\(target)") {
                    try? await Task.sleep(for: .milliseconds(60))
                    guard !Task.isCancelled else { return }
                    proxy.scrollTo(
                        target.isEmpty ? "top" : target, anchor: .top)
                }
            }
        }
    }

    private var header: some View {
        HStack {
            Spacer()
            Button("Edit in settings.json", action: settingsFile.open)
                .buttonStyle(.bordered)
        }
        .frame(height: Style.titlebar)
    }

    func choice<T: Hashable>(
        _ selection: Binding<T>, _ options: [(String, T)], width: CGFloat = 150
    ) -> some View {
        Picker("", selection: selection) {
            ForEach(options, id: \.1) { Text($0.0).tag($0.1) }
        }
        .frame(width: width)
    }

    func switchToggle(_ isOn: Binding<Bool>) -> some View {
        Toggle("", isOn: isOn).toggleStyle(.switch)
    }

    @ViewBuilder
    func heading(_ owner: SettingsCategory, _ title: String) -> some View {
        if query.isEmpty && category == owner {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).foregroundStyle(.secondary).padding(
                    .top, Style.space32)
                Hairline()
            }
            .id(title)
        }
    }

    @ViewBuilder
    func row<Control: View>(
        _ owner: SettingsCategory, _ title: String, _ detail: String,
        @ViewBuilder control: () -> Control
    ) -> some View {
        if query.isEmpty
            ? category == owner : fuzzyMatches(query, title + " " + detail)
        {
            HStack(alignment: .center, spacing: Style.space24) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                    Text(detail).font(.ui(12)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 16)
                control().labelsHidden()
            }
            .padding(.vertical, 16)
            Hairline().opacity(0.5)
        }
    }
}
