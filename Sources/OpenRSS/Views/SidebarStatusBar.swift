import SwiftUI

struct SidebarStatusBar: View {
    @Environment(Library.self) private var library

    var body: some View {
        VStack(spacing: 0) {
            Hairline()
            HStack(spacing: Style.space8) {
                SettingsLink { Image(systemName: "gearshape") }
                    .buttonStyle(.borderless)
                    .help("Settings")
                status
                Spacer()
                Button {
                    Task { await library.refreshAll() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .disabled(library.isRefreshing)
                .help("Refresh All")
            }
            .font(.ui(11))
            .foregroundStyle(.secondary)
            .padding(.horizontal, Style.space16)
            .frame(height: Style.barHeight)
        }
    }

    @ViewBuilder
    private var status: some View {
        if library.isRefreshing {
            ProgressView().controlSize(.small).scaleEffect(0.7)
            Text("Refreshing…")
        } else if let updated = library.lastRefreshed {
            Text("Updated \(updated, format: .relative(presentation: .named))")
        }
    }
}
