import ActivityKit
import SwiftUI
import WidgetKit

struct TripLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TripActivityAttributes.self) { context in
            let s = context.state
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(s.line).font(.headline.bold()).padding(.horizontal, 8).padding(.vertical, 2)
                        .background(.blue, in: RoundedRectangle(cornerRadius: 6))
                    Text(s.from).font(.headline).lineLimit(1)
                    Spacer()
                    countdown(s)
                }
                Text(detail(s)).font(.subheadline).foregroundStyle(.secondary)
            }
            .padding()
        } dynamicIsland: { context in
            let s = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Text(s.line).font(.headline.bold()) }
                DynamicIslandExpandedRegion(.trailing) { countdown(s).font(.headline) }
                DynamicIslandExpandedRegion(.bottom) { Text(detail(s)).font(.subheadline) }
            } compactLeading: {
                Text(s.line).font(.caption.bold())
            } compactTrailing: {
                countdown(s).font(.caption).frame(maxWidth: 48)
            } minimal: {
                Text(s.line).font(.caption2.bold())
            }
        }
    }

    private func countdown(_ s: TripActivityAttributes.ContentState) -> some View {
        Group {
            if s.departure > Date() {
                Text(timerInterval: Date()...s.departure, countsDown: true).monospacedDigit().multilineTextAlignment(.trailing)
            } else {
                Text("Unterwegs")
            }
        }
    }

    private func detail(_ s: TripActivityAttributes.ContentState) -> String {
        let time = s.arrival.formatted(date: .omitted, time: .shortened)
        let gleis = s.platform.isEmpty ? "" : String(localized: "Gleis/Steig \(s.platform) · ")
        return gleis + String(localized: "Ankunft \(time) in \(s.to)")
    }
}
