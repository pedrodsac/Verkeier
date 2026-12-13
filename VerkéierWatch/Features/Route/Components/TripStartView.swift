import SwiftUI

/// Shown while iPhone plans a route from the wrist to a favourite, and when
/// it could not.
struct TripStartView: View {
    @Environment(HomeModel.self) private var model
    @Environment(\.watchPhoneLink) private var phoneLink
    @Environment(WatchLocationService.self) private var location

    var body: some View {
        if let stop = model.trip.stop {
            ScrollView {
                VStack(spacing: 10) {
                    Image(systemName: icon)
                        .font(.title2)
                        .foregroundStyle(model.trip.isBusy ? Color.accentColor : .orange)
                        .symbolEffect(.pulse, isActive: model.trip.isBusy)
                        .accessibilityHidden(true)
                    Text("To \(stop.displayName)")
                        .font(.headline)
                        .multilineTextAlignment(.center)
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    if case .failed = model.trip {
                        Button("Try Again") {
                            Task { await model.retryTrip(to: stop, link: phoneLink, location: location) }
                        }
                        .padding(.top, 4)
                    } else {
                        ProgressView()
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .interactiveDismissDisabled(model.trip.isBusy)
        }
    }

    private var icon: String {
        switch model.trip {
        case .failed: "exclamationmark.triangle.fill"
        case .locating: "location.fill"
        default: "iphone.radiowaves.left.and.right"
        }
    }

    private var message: String {
        switch model.trip {
        case .locating: "Finding where you are"
        case .planning: "Planning the route from here on iPhone"
        case .failed(_, let message): message
        case .idle: ""
        }
    }
}
