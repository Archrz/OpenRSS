import SwiftUI

struct SidebarStatusBar: View {
    @Environment(Library.self) private var library

    var body: some View {
        VStack(spacing: 0) {
            Hairline()
            HStack(spacing: Style.space8) {
                Button {
                    Task { await library.refreshAll() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .disabled(library.isRefreshing)
                .help("Refresh All")
                status
                Spacer()
            }
            .font(.ui(11))
            .foregroundStyle(.secondary)
            .padding(.horizontal, Style.space16)
            .frame(height: Style.barHeight)
        }
    }

    @ViewBuilder
    private var status: some View {
        switch (library.isRefreshing, library.lastRefreshed) {
        case (true, _):
            ProgressView().controlSize(.small).scaleEffect(0.7)
            Text("Refreshing…")
        case (false, let updated?):
            Text("Updated \(updated, format: .relative(presentation: .named))")
        case (false, nil):
            EmptyView()
        }
    }
}
