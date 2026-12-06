import CulinaryIntelligence
import SwiftUI

/// Chronological thread view of an agentic recipe generation session: the cook's prompts,
/// live tool calls, offered dish ideas, and generated recipe cards.
struct AgentThreadView: View {
    let items: [AgentThreadItem]
    let isBusy: Bool
    let status: String?
    let isDeciding: Bool
    let decisionsRemaining: Int?
    let decideError: String?
    let onSelectIdea: (RecipeIdea) -> Void
    let onDecide: () -> Void
    let onOpenRecipe: (Recipe) -> Void

    private var activeIdeasID: UUID? {
        guard let last = items.last, case .ideas = last.kind else { return nil }
        return last.id
    }

    private var hasRunningTool: Bool {
        guard let last = items.last, case let .tool(event) = last.kind else { return false }
        return event.status == .running
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(items) { item in
                        row(for: item)
                            .id(item.id)
                    }

                    if isBusy, !hasRunningTool {
                        HStack(spacing: 8) {
                            ProgressMarker(state: .working)
                            Text(verbatim: status ?? String(localized: "Generate.Planning"))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .cardBackground()
                        .id("working")
                    }

                    Color.clear
                        .frame(height: 1)
                        .id("bottom")
                }
                .padding(.horizontal, .listRowInset)
                .padding(.vertical, 16)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .onChange(of: items.count) { scrollToBottom(proxy) }
            .onChange(of: isBusy) { scrollToBottom(proxy) }
        }
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        withAnimation(.easeOut(duration: 0.25)) {
            proxy.scrollTo("bottom", anchor: .bottom)
        }
    }

    @ViewBuilder
    private func row(for item: AgentThreadItem) -> some View {
        switch item.kind {
        case let .user(text):
            HStack {
                Spacer(minLength: 48)
                Text(verbatim: text)
                    .font(.body)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }

        case let .assistant(text):
            Text(verbatim: text)
                .font(.subheadline)
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardBackground()

        case let .tool(event):
            toolRow(event)

        case let .ideas(ideas):
            ideasCard(ideas, isActive: item.id == activeIdeasID)

        case let .recipe(recipe):
            recipeCard(recipe)

        case let .error(message):
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .font(.subheadline)
                Text(verbatim: message)
                    .font(.subheadline)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.leading)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardBackground()
        }
    }

    private func toolRow(_ event: AgentThreadItem.ToolEvent) -> some View {
        HStack(spacing: 10) {
            switch event.status {
            case .running:
                ProgressMarker(state: .working)
            case .done:
                ProgressMarker(state: .done)
            case .failed:
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(.red)
                    .font(.subheadline)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: event.title)
                    .font(.subheadline.weight(.medium))
                if !event.detail.isEmpty {
                    Text(verbatim: event.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .cardBackground()
    }

    private func ideasCard(_ ideas: [RecipeIdea], isActive: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Generate.Ideas.Header")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)

            ForEach(ideas) { idea in
                Button {
                    onSelectIdea(idea)
                } label: {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: idea.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            if !idea.summary.isEmpty {
                                Text(verbatim: idea.summary)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer(minLength: 0)
                        if isActive {
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                .disabled(!isActive || isBusy)

                if idea.id != ideas.last?.id {
                    Divider()
                }
            }

            if isActive {
                if let decideError {
                    Text(verbatim: decideError)
                        .font(.caption)
                        .foregroundStyle(.red)
                } else if decisionsRemaining == 0 {
                    Text("Generate.Ideas.Decide.LimitReached")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Button {
                    onDecide()
                } label: {
                    HStack(spacing: 8) {
                        if isDeciding {
                            ProgressView()
                        } else {
                            Image(systemName: "dice")
                        }
                        Text("Generate.Ideas.Decide")
                        if let decisionsRemaining, decisionsRemaining > 0 {
                            Text(verbatim: String(
                                format: String(localized: "Generate.Ideas.Decide.Remaining"),
                                decisionsRemaining
                            ))
                            .fontWeight(.regular)
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
                .disabled(isBusy || decisionsRemaining == 0)
                .padding(.top, 4)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground()
        .opacity(isActive ? 1 : 0.72)
    }

    private func recipeCard(_ recipe: Recipe) -> some View {
        let ingredientCount = [
            recipe.ingredients.supermarket,
            recipe.ingredients.general,
            recipe.ingredients.optional,
        ].compactMap { $0 }.reduce(0) { $0 + $1.count }

        return Button {
            onOpenRecipe(recipe)
        } label: {
            HStack(spacing: 12) {
                DishIcon(recipe: recipe, size: 60)
                    .shadow(color: .black.opacity(0.12), radius: 6, y: 3)

                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: recipe.title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(2)

                    if !recipe.time.isEmpty || !recipe.serves.isEmpty {
                        Text(String(
                            format: String(localized: "Recipe.Row.Subtitle"),
                            recipe.formattedTime,
                            recipe.serves
                        ))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }

                    Text(String(
                        format: String(localized: "Generate.Thread.RecipeCounts"),
                        ingredientCount,
                        recipe.steps.count
                    ))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .multilineTextAlignment(.leading)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardBackground()
        }
        .buttonStyle(.plain)
    }
}
