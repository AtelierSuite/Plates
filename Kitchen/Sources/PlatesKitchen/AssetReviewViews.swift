import SwiftUI

struct AssetSidebar: View {
    let recipes: [SVGSampleRecipe]
    @Binding var selection: String?
    let resultCount: (SVGSampleAsset) -> String

    var body: some View {
        List(selection: $selection) {
            Label("Gallery", systemImage: "square.grid.2x2").tag("gallery")
            ForEach(recipes) { recipe in
                Section(recipe.title) {
                    ForEach(recipe.assets) { asset in
                        HStack {
                            Image(systemName: asset.kind == .icon ? "fork.knife.circle" : "square.on.square")
                            Text(asset.kind == .icon ? "Recipe icon" : recipe.steps[asset.stepIndex!].title)
                            Spacer()
                            Text(resultCount(asset))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .tag(asset.id)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .frame(width: 280)
    }
}

struct AssetReviewForm: View {
    @Binding var review: SVGReview

    var body: some View {
        Text("Human review").font(.headline)
        Toggle("Subject matches", isOn: $review.subjectMatches)
        Toggle("Action matches", isOn: $review.actionMatches)
        Toggle("Readable at small size", isOn: $review.readableAtSmallSize)
        Toggle("Style is consistent", isOn: $review.consistentStyle)
        TextField("Review notes", text: $review.notes, axis: .vertical)
            .lineLimit(3...6)
        Button(review.reviewed ? "Reviewed" : "Mark reviewed") { review.reviewed = true }
            .disabled(review.reviewed)
    }
}
