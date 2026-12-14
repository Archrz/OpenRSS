import SwiftUI

extension SidebarView {
    var addFeedField: some View {
        VStack(alignment: .leading, spacing: Style.space4) {
            HStack(spacing: Style.space8) {
                Image(systemName: "plus").font(.ui(11))
                    .foregroundStyle(.secondary)
                TextField("Add feed or site…", text: $newFeedURL)
                    .textFieldStyle(.plain)
                    .font(.ui(12))
                    .focused($addFocused)
                    .onSubmit(addFeed)
                    .disabled(isAdding)
                if isAdding {
                    ProgressView().controlSize(.small)
                }
            }
            .padding(.horizontal, Style.space8)
            .frame(height: Style.barHeight)
            .background(
                RoundedRectangle(cornerRadius: Style.radius)
                    .fill(Color.primary.opacity(Style.washSoft)))
            if let addError {
                Text(addError).font(.ui(11)).foregroundStyle(.red)
                    .padding(.horizontal, Style.space8)
            }
        }
        .padding(Style.space8)
    }

    func addFeed() {
        let input = newFeedURL
        guard !isAdding, !input.trimmingCharacters(in: .whitespaces).isEmpty
        else { return }
        isAdding = true
        addError = nil
        Task {
            addError = await library.addFeed(input)
            if addError == nil { newFeedURL = "" }
            isAdding = false
        }
    }

    func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        var handled = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier("public.file-url") {
                handled = true
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url,
                        ["opml", "xml"].contains(
                            url.pathExtension.lowercased()),
                        let data = try? Data(contentsOf: url)
                    else { return }
                    Task { @MainActor in _ = await library.importOPML(data) }
                }
            } else if provider.canLoadObject(ofClass: String.self) {
                handled = true
                _ = provider.loadObject(ofClass: String.self) { text, _ in
                    guard let url = Style.clipboardURL(text) else { return }
                    Task { @MainActor in addError = await library.addFeed(url) }
                }
            }
        }
        return handled
    }
}
