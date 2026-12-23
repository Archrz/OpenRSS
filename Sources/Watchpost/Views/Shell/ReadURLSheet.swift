import AppKit
import SwiftUI

struct ReadURLSheet: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var address = Style.clipboardURL(
        NSPasteboard.general.string(forType: .string)) ?? ""
    @State private var error: String?
    @State private var loading = false
    @State private var task: Task<Void, Never>?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Style.space16) {
            Text("Read Article from URL").font(.ui(15, .semibold))
            TextField("https://example.com/article", text: $address)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit(read)
                .disabled(loading)
            if let error {
                Text(error).font(.ui(12)).foregroundStyle(.red)
            }
            HStack {
                if loading { ProgressView().controlSize(.small) }
                Spacer()
                Button("Cancel") {
                    task?.cancel()
                    dismiss()
                }
                    .keyboardShortcut(.cancelAction)
                Button("Read", action: read)
                    .keyboardShortcut(.defaultAction)
                    .disabled(loading || address.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(Style.space24)
        .frame(width: 440)
        .onAppear { focused = true }
    }

    private func read() {
        guard !loading else { return }
        loading = true
        error = nil
        task = Task {
            let message = await library.readArticle(address)
            guard !Task.isCancelled else { return }
            error = message
            loading = false
            if error == nil { dismiss() }
        }
    }
}
