import Foundation
import Observation

private let secondsPerMinute: TimeInterval = 60

/// State of the screen of one cinema. A class only because SwiftUI's @Observable requires one.
@Observable
final class CinemaDetailViewModel {
    let cinema: Cinema
    let userLocation: UserLocation
    var travelMode = TravelMode.walking
    private(set) var routeState = LoadState.idle
    private(set) var route = noRoute
    private(set) var errorMessage = ""

    private let findRoute: CinemaRouteFinder

    init(cinema: Cinema, userLocation: UserLocation, findRoute: @escaping CinemaRouteFinder) {
        self.cinema = cinema
        self.userLocation = userLocation
        self.findRoute = findRoute
    }

    /// A route needs to know where the user is.
    var canFindRoute: Bool {
        return userLocation.isKnown
    }

    func loadRoute() async {
        if !canFindRoute {
            return
        }
        routeState = .loading
        do {
            route = try await findRoute(userLocation, cinema, travelMode)
            routeState = .loaded
        } catch {
            // A new travel mode cancels the old request, the new one sets the state.
            if Task.isCancelled {
                return
            }
            route = noRoute
            errorMessage = error.localizedDescription
            routeState = .failed
        }
    }
}

/// 720 seconds -> "12 min", at least "1 min".
func formattedTravelTime(_ travelTime: TimeInterval) -> String {
    let minutes = max(1, Int((travelTime / secondsPerMinute).rounded()))
    return String(minutes) + " min"
}

/// "12 min · 950 m"
func routeSummary(_ route: CinemaRoute) -> String {
    return formattedTravelTime(route.travelTime) + textSeparator
        + formattedDistance(route.distanceInMeters)
}
