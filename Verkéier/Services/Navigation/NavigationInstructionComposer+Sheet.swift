import Foundation

/// Words for the card at the bottom of the navigation screen.
nonisolated extension NavigationInstructionComposer {
    func sheet(for state: NavigationState, at now: Date) -> NavigationSheetContent {
        var content = NavigationSheetContent()
        if state.phase == .arrived {
            content.summary = summary(state, at: now)
            return content
        }
        switch state.step {
        case .walk:
            if let bike = nextBike(state) {
                content.bike = pickup(bike)
            } else if let next = state.nextRide?.ride {
                content.ride = rideToReach(next, in: state, at: now)
            } else {
                content.destination = destinationName(state)
            }
        case let .ride(ride) where state.phase == .riding:
            content.mode = ride.mode
            content.stops = stops(of: ride, in: state)
            content.ride = state.upcomingRide.map { rideToReach($0.ride, in: state, at: now) }
            content.button = .init(
                action: .gotOff,
                title: text(NavigationText.gotOff),
                isProminent: false,
                isPinned: state.ride.isStopNear
            )
        case let .ride(ride):
            content.ride = rideToTake(ride)
            let isLeaving = ride.departure.map { $0.timeIntervalSince(now) <= tuning.boardNowLead } ?? true
            content.button = .init(action: .boarded, title: text(NavigationText.onBoard), isProminent: isLeaving)
        case let .bike(bike) where state.phase == .biking:
            content.bike = .init(
                count: bike.dropoff.docksAvailable,
                title: text(NavigationText.docksFree(bike.dropoff.docksAvailable)),
                subtitle: text(NavigationText.bikeTurns)
            )
            content.button = .init(action: .returnedBike, title: text(NavigationText.returnedBike), isProminent: false)
        case let .bike(bike):
            content.bike = pickup(bike)
            content.button = .init(action: .tookBike, title: text(NavigationText.haveBike), isProminent: false)
        case nil: break
        }
        if state.location == .off {
            content.showsSteps = true
            content.canGoBack = state.stepIndex > 0 || state.phase == .riding || state.phase == .biking
        }
        if let arrival = state.arrival(at: now) {
            content.arrival = format.clock(arrival)
            content.timeLeft = format.duration(max(60, arrival.timeIntervalSince(now)))
        }
        return content
    }

    private func nextBike(_ state: NavigationState) -> NavigationBike? {
        let next = state.stepIndex + 1
        return state.trip.steps.indices.contains(next) ? state.trip.steps[next].bike : nil
    }

    private func pickup(_ bike: NavigationBike) -> NavigationSheetContent.Bike {
        .init(
            count: bike.pickup.bikesAvailable,
            title: text(NavigationText.bikesAvailable(bike.pickup.bikesAvailable)),
            subtitle: bike.pickup.shortName
        )
    }

    private func rideToReach(
        _ ride: NavigationRide,
        in state: NavigationState,
        at now: Date
    ) -> NavigationSheetContent.Ride {
        let spare = state.connections(at: now).first { $0.ride.firstLeg.id == ride.firstLeg.id }?.spare
        let margin = spare.map(margin)
        let time = time(of: ride, at: now)
        return .init(
            line: ride.lineName,
            mode: ride.mode,
            title: ride.boardingStop.name,
            subtitle: ride.firstLeg.platform.flatMap { $0.isEmpty ? nil : text(NavigationText.platform($0)) },
            time: ride.isUnscheduled ? nil : time.clock,
            isTimeStruck: ride.isCancelled,
            note: ride.isCancelled ? time.detail : margin?.text,
            level: ride.isCancelled ? .lost : margin.map { level($0.margin) } ?? .neutral
        )
    }

    private func level(_ margin: Margin) -> NavigationSheetContent.Level {
        switch margin {
        case .comfortable: .good
        case .tight: .tight
        case .lost: .lost
        }
    }

    private func rideToTake(_ ride: NavigationRide) -> NavigationSheetContent.Ride {
        let duration = ride.departure.flatMap { departure in
            ride.arrival.map { format.duration($0.timeIntervalSince(departure)) }
        }
        return .init(
            line: ride.lineName,
            mode: ride.mode,
            title: text(NavigationText.getOff(at: ride.alightingStop.name)),
            subtitle: text(NavigationText.stops(ride.stopsLeft(afterPassing: 0))),
            time: ride.isUnscheduled ? nil : ride.arrival.map(format.clock),
            note: duration,
            level: .neutral
        )
    }

    /// From the last stop passed to the rider's own.
    private func stops(of ride: NavigationRide, in state: NavigationState) -> [NavigationSheetContent.Stop] {
        let last = ride.stops.count - 1
        return ride.stops.indices.dropFirst(min(state.ride.passedStop, last)).map { index in
            let stop = ride.stops[index]
            let change = index > 0 ? ride.numberChange(after: index - 1) : nil
            return .init(
                id: index,
                name: stop.name,
                time: stop.time.map(format.clock),
                state: index == last ? .yours : index <= state.ride.passedStop ? .passed : .ahead,
                numberChange: change?.stopIndex == index
                    ? [ride.legs[stop.legIndex].navigationLineName, change?.leg.navigationLineName ?? ""] : []
            )
        }
    }

    private func summary(_ state: NavigationState, at now: Date) -> NavigationSheetContent.Summary {
        let arrived = state.arrivedAt ?? now
        return .init(
            arrived: format.clock(arrived),
            total: format.duration(arrived.timeIntervalSince(state.trip.startedAt)),
            // Without location nothing was measured.
            walked: state.walkedDistance >= 20 ? format.length(state.walkedDistance) : nil
        )
    }
}
