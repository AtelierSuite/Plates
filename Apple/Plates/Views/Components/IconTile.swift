import CulinaryIntelligence
import SwiftUI

/// A card in one of the carousels: the icon, the name, and the amount or short note when there is one.
struct IconTile: View {
    let item: TileInfo

    private var subtitle: String? {
        if let detail = item.detail, !detail.isEmpty { return detail }
        if let note = item.note, !note.isEmpty { return note }
        return nil
    }

    private var hasHiddenNote: Bool {
        let hasDetail = !(item.detail ?? "").isEmpty
        let hasNote = !(item.note ?? "").isEmpty
        return hasDetail && hasNote
    }

    var body: some View {
        HStack(spacing: 10) {
            RecipeIcon(path: item.icon, size: 36)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: item.name)
                    .font(.subheadline)
                    .lineLimit(2)
                if let subtitle {
                    Text(verbatim: subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if hasHiddenNote {
                Image(systemName: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, minHeight: 68, maxHeight: 68, alignment: .leading)
        .cardBackground()
    }
}
