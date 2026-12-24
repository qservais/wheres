import ActivityKit
import SwiftUI
import WidgetKit

@available(iOS 16.2, *)
struct TourActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TourAttributes.self) { context in
            TourLockScreen(label: context.attributes.label, state: context.state, next: next(context))
                .activityBackgroundTint(Charte.crema)
                .activitySystemActionForegroundColor(Charte.espresso)
                .widgetURL(next(context)?.url ?? context.attributes.url)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Grain(size: 30) }
                DynamicIslandExpandedRegion(.trailing) { Ratio(state: context.state).font(.title3.bold()).accessibilityHidden(true) } // dit en toutes lettres dessous
                DynamicIslandExpandedRegion(.center) { Text("Coffee Tour").font(Charte.titre(16)).foregroundStyle(Charte.crema).lineLimit(1) }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 6) {
                        Text(context.state.count).font(.subheadline).foregroundStyle(Charte.crema)
                        Link(destination: next(context)?.url ?? context.attributes.url) {
                            Text(TourText.next(context.state, next(context))).font(.subheadline.bold()).foregroundStyle(Charte.espresso)
                                .lineLimit(1).minimumScaleFactor(0.75)
                                .padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 44).background(Charte.miel)
                        }
                    }
                }
            } compactLeading: {
                Grain(size: 20)
            } compactTrailing: {
                Ratio(state: context.state).font(.subheadline.bold())
            } minimal: {
                Grain(size: 20).accessibilityHidden(false).accessibilityLabel("Coffee Tour, \(context.state.count)")
            }
            .keylineTint(Charte.miel)
            .widgetURL(next(context)?.url ?? context.attributes.url)
        }
    }

    /// Périmé (il vient de fermer, ou le tour a expiré) : on ne le propose plus.
    private func next(_ context: ActivityViewContext<TourAttributes>) -> TourState.Stop? { context.isStale ? nil : context.state.next }
}

enum TourText {
    static func next(_ state: TourState, _ next: TourState.Stop?) -> String {
        if state.isFinished { return "Tour terminé" }
        return next.map { "Prochain café : \($0.name)" } ?? "Voir la suite dans l’app"
    }
}

private struct Grain: View {
    let size: CGFloat
    var color = Charte.miel
    var body: some View { Image("Grain").resizable().scaledToFit().frame(width: size, height: size).foregroundStyle(color).accessibilityHidden(true) }
}

private struct Ratio: View {
    let state: TourState
    var body: some View { Text("\(state.done)/\(state.total)").monospacedDigit().foregroundStyle(Charte.miel).accessibilityLabel("Coffee Tour, \(state.count)") }
}

private struct TourLockScreen: View {
    @Environment(\.dynamicTypeSize) private var textSize
    let label: String
    let state: TourState
    let next: TourState.Stop?

    var body: some View {
        HStack(spacing: 14) {
            if !textSize.isAccessibilitySize { Grain(size: 40, color: Charte.cobalt) } // en très grand texte, toute la largeur est pour les mots
            VStack(alignment: .leading, spacing: 4) {
                Text("Coffee Tour").font(Charte.titre(18)).foregroundStyle(Charte.cobalt)
                Text("\(label) · \(state.count)").font(.subheadline)
                Text(TourText.next(state, next)).font(.subheadline.bold())
            }
            .foregroundStyle(Charte.espresso)
            .lineLimit(1).minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .accessibilityElement(children: .combine)
    }
}
