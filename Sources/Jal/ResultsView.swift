import SwiftUI

struct ResultsView: View {
    let model: LauncherModel
    let open: (Application) -> Void
    fileprivate static let rowHeight: CGFloat = 40
    private let visibleRows = 6
    private let listPadding: CGFloat = 6

    var height: CGFloat {
        if model.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return 0 }
        let rows = max(1, min(visibleRows, model.results.count))
        return CGFloat(rows) * Self.rowHeight + 2 * listPadding + 1
    }

    var body: some View {
        VStack(spacing: 0) {
            if height > 0 {
                Divider().padding(.horizontal, 16)
                if model.results.isEmpty {
                    Text(model.isLoading ? "Finding apps…" : "No matching apps")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    resultList.padding(listPadding)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
    }

    private var resultList: some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(model.results) { app in
                        ResultRow(app: app, selected: model.selectedApp?.id == app.id, open: open)
                            .id(app.id)
                    }
                }
            }
            .scrollDisabled(model.results.count <= visibleRows)
            .onChange(of: model.query) {
                if let first = model.results.first { scroll.scrollTo(first.id, anchor: .top) }
            }
            .onChange(of: model.selection) {
                if let app = model.selectedApp { scroll.scrollTo(app.id) }
            }
        }
    }
}

private struct ResultRow: View {
    let app: Application
    let selected: Bool
    let open: (Application) -> Void

    var body: some View {
        Button { open(app) } label: {
            HStack(spacing: 8) {
                Image(nsImage: AppIcons.shared.image(for: app)).resizable().frame(width: 26, height: 26)
                Text(app.name).font(.system(size: 14, weight: .medium)).lineLimit(1)
                Spacer()
                if selected {
                    Image(systemName: "return").font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: ResultsView.rowHeight)
            .background(.primary.opacity(selected ? 0.09 : 0), in: RoundedRectangle(cornerRadius: 9))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
