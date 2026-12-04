import Foundation
import MapKit
import Observation

/// State of the Cinemas tab. A class only because SwiftUI's @Observable requires one.
@Observable
final class CinemaMapViewModel {
    /// By name until the user is found, then the closest first.
    private(set) var cinemas: [Cinema]
    private(set) var userLocation = fallbackUserLocation
    var selectedCinemaId = noCinemaSelected
    private(set) var isLocating = false
    private(set) var hasAskedForLocation = false
    var visibleRegion = wroclawMapRegion

    private let findUserLocation: UserLocationFinder
    private let lastKnownLocation: LastKnownLocationReader

    init(
        cinemas: [Cinema],
        findUserLocation: @escaping UserLocationFinder,
        lastKnownLocation: @escaping LastKnownLocationReader = { fallbackUserLocation }
    ) {
        self.cinemas = cinemas.sorted(by: isCloser)
        self.findUserLocation = findUserLocation
        self.lastKnownLocation = lastKnownLocation
    }

    /// The app asked for the position, but there is none.
    var isLocationUnavailable: Bool {
        return hasAskedForLocation && !isLocating && !userLocation.isKnown
    }

    /// The last known position at once, then a fresh one.
    func locateUser() async {
        hasAskedForLocation = true
        isLocating = true
        useLocation(lastKnownLocation())
        let freshLocation = await findUserLocation()
        useLocation(freshLocation)
        isLocating = false
    }

    /// Looks for the user only the first time the tab appears.
    func locateUserIfNeeded() async {
        if !hasAskedForLocation {
            await locateUser()
        }
    }

    /// Selects the cinema, or clears the selection when the cinema is already selected.
    func toggleCinema(_ cinemaId: String) {
        if selectedCinemaId == cinemaId {
            selectedCinemaId = noCinemaSelected
        } else {
            selectedCinemaId = cinemaId
        }
    }

    /// An unknown position does not replace a known one.
    private func useLocation(_ location: UserLocation) {
        if !location.isKnown {
            return
        }
        userLocation = location
        cinemas = cinemasSortedByDistance(cinemas, from: location)
    }
}
