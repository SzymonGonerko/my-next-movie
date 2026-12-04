import CoreLocation
import MapKit
import Testing

@testable import MyNextMovie

/// Next to Helios Magnolia, far from Wrocław Główny.
@MainActor
private let locationNearHelios = UserLocation(latitude: 51.1188, longitude: 16.9906, isKnown: true)

@MainActor
struct CinemaMapViewModelTests {
    @Test func showsCinemasAtOnceByName() {
        let viewModel = makeMapViewModel()

        #expect(
            namesOf(viewModel.cinemas) == [
                "DCF", "Helios Magnolia", "Kino Nowe Horyzonty", "Multikino Pasaż Grunwaldzki",
            ]
        )
    }

    @Test func sortsByDistanceOnceUserIsFound() async {
        let viewModel = makeMapViewModel()

        await viewModel.locateUser()

        #expect(viewModel.cinemas.first?.name == "DCF")
        #expect(viewModel.userLocation == testUserLocation)
    }

    @Test func lastKnownLocationIsUsedWhenNoFreshOneComes() async {
        let viewModel = CinemaMapViewModel(
            cinemas: testCinemas,
            findUserLocation: { fallbackUserLocation },
            lastKnownLocation: { testUserLocation }
        )

        await viewModel.locateUser()

        #expect(viewModel.userLocation == testUserLocation)
        #expect(viewModel.cinemas.first?.name == "DCF")
        #expect(!viewModel.isLocationUnavailable)
    }

    @Test func freshLocationReplacesLastKnownOne() async {
        let viewModel = CinemaMapViewModel(
            cinemas: testCinemas,
            findUserLocation: { testUserLocation },
            lastKnownLocation: { locationNearHelios }
        )

        await viewModel.locateUser()

        #expect(viewModel.userLocation == testUserLocation)
        #expect(viewModel.cinemas.first?.name == "DCF")
    }

    @Test func saysWhenLocationIsUnavailable() async {
        let viewModel = CinemaMapViewModel(
            cinemas: testCinemas,
            findUserLocation: { fallbackUserLocation }
        )
        #expect(!viewModel.isLocationUnavailable)

        await viewModel.locateUser()

        #expect(viewModel.isLocationUnavailable)
        #expect(viewModel.cinemas.first?.name == "DCF")
        #expect(viewModel.cinemas.first?.distanceInMeters == unknownDistance)
    }

    @Test func asksForLocationOnlyOnce() async {
        var askCount = 0
        let viewModel = CinemaMapViewModel(
            cinemas: testCinemas,
            findUserLocation: {
                askCount += 1
                return testUserLocation
            }
        )

        await viewModel.locateUserIfNeeded()
        await viewModel.locateUserIfNeeded()

        #expect(askCount == 1)
    }

    @Test func togglesSelection() {
        let viewModel = makeMapViewModel()

        viewModel.toggleCinema("dcf")
        #expect(viewModel.selectedCinemaId == "dcf")

        viewModel.toggleCinema("dcf")
        #expect(viewModel.selectedCinemaId == noCinemaSelected)

        viewModel.toggleCinema("dcf")
        viewModel.toggleCinema("helios-magnolia")
        #expect(viewModel.selectedCinemaId == "helios-magnolia")
    }
}

@MainActor
private func makeMapViewModel() -> CinemaMapViewModel {
    return CinemaMapViewModel(cinemas: testCinemas, findUserLocation: { testUserLocation })
}

@MainActor
private func makeTestRoute() -> CinemaRoute {
    return CinemaRoute(line: MKPolyline(), distanceInMeters: 950, travelTime: 12 * 60)
}

@MainActor
struct CinemaDetailViewModelTests {
    @Test func findsNoRouteWithoutLocation() async {
        var requestCount = 0
        let viewModel = CinemaDetailViewModel(
            cinema: testCinemaDCF,
            userLocation: fallbackUserLocation,
            findRoute: { _, _, _ in
                requestCount += 1
                return makeTestRoute()
            }
        )

        await viewModel.loadRoute()

        #expect(!viewModel.canFindRoute)
        #expect(requestCount == 0)
        #expect(viewModel.routeState == .idle)
    }

    @Test func findsRouteForSelectedTravelMode() async {
        var requestedModes: [TravelMode] = []
        let viewModel = CinemaDetailViewModel(
            cinema: testCinemaDCF,
            userLocation: testUserLocation,
            findRoute: { _, _, travelMode in
                requestedModes.append(travelMode)
                return makeTestRoute()
            }
        )

        viewModel.travelMode = .driving
        await viewModel.loadRoute()

        #expect(requestedModes == [.driving])
        #expect(viewModel.routeState == .loaded)
        #expect(viewModel.route.distanceInMeters == 950)
    }

    @Test func showsErrorWhenRouteFails() async {
        let viewModel = CinemaDetailViewModel(
            cinema: testCinemaDCF,
            userLocation: testUserLocation,
            findRoute: { _, _, _ in throw NoRouteFound() }
        )

        await viewModel.loadRoute()

        #expect(viewModel.routeState == .failed)
        #expect(viewModel.errorMessage == "Maps found no way to this cinema.")
    }

    @Test func routeSummaryHasTimeAndDistance() {
        #expect(routeSummary(makeTestRoute()) == "12 min \u{00B7} 950 m")
    }
}
