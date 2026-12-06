import SwiftUI

/// "Updated 08:41" with a live dot, dimmed once the time is older than
/// `staleAfter` so riders can tell fresh live times from old ones.
struct LiveUpdatedLabel: View {
    let updatedAt: Date
    var staleAfter: TimeInterval = 2 * 60

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let isStale = context.date.timeIntervalSince(updatedAt) > staleAfter
            HStack(spacing: 6) {
                Circle()
                    .fill(isStale ? Color.secondary : Color.green)
                    .frame(width: 7, height: 7)
                    .accessibilityHidden(true)
                Text("Updated \(updatedAt, format: .dateTime.hour().minute())")
                if isStale {
                    Text("· may be out of date")
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .accessibilityElement(children: .combine)
        }
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 12) {
        LiveUpdatedLabel(updatedAt: .now)
        LiveUpdatedLabel(updatedAt: .now.addingTimeInterval(-5 * 60))
    }
    .padding()
}
