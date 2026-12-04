import MapKit

/// Any function that finds the user. The app passes Core Location, tests a closure.
typealias UserLocationFinder = () async -> UserLocation

/// Any function that gives the last known position at once.
typealias LastKnownLocationReader = () -> UserLocation

nonisolated enum TravelMode {
    case walking
    case driving
}

/// Any function that finds the way from the user to the cinema.
typealias CinemaRouteFinder = (UserLocation, Cinema, TravelMode) async throws -> CinemaRoute

/// The way to a cinema, without `MKRoute`, so tests can build one.
struct CinemaRoute {
    let line: MKPolyline
    let distanceInMeters: CLLocationDistance
    let travelTime: TimeInterval
}

/// Shown until a route is found.
let noRoute = CinemaRoute(line: MKPolyline(), distanceInMeters: 0, travelTime: 0)

nonisolated struct NoRouteFound: LocalizedError {
    var errorDescription: String? {
        return "Maps found no way to this cinema."
    }
}

/// A `CinemaRouteFinder`: the first route from Apple Maps.
func findMapKitRoute(
    userLocation: UserLocation,
    cinema: Cinema,
    travelMode: TravelMode
) async throws -> CinemaRoute {
    let request = MKDirections.Request()
    let userPoint = CLLocation(latitude: userLocation.latitude, longitude: userLocation.longitude)
    request.source = MKMapItem(location: userPoint, address: nil)
    request.destination = mapItemForCinema(cinema)
    request.transportType = transportTypeForMapKit(travelMode)
    let response = try await MKDirections(request: request).calculate()
    guard let route = response.routes.first else {
        throw NoRouteFound()
    }
    return CinemaRoute(
        line: route.polyline,
        distanceInMeters: route.distance,
        travelTime: route.expectedTravelTime
    )
}

func mapItemForCinema(_ cinema: Cinema) -> MKMapItem {
    let cinemaPoint = CLLocation(latitude: cinema.latitude, longitude: cinema.longitude)
    let mapItem = MKMapItem(location: cinemaPoint, address: nil)
    mapItem.name = cinema.name
    return mapItem
}

func transportTypeForMapKit(_ travelMode: TravelMode) -> MKDirectionsTransportType {
    switch travelMode {
    case .walking:
        return .walking
    case .driving:
        return .automobile
    }
}

/// Opens Apple Maps with the way to the cinema.
func openCinemaInMaps(_ cinema: Cinema, travelMode: TravelMode) {
    let launchOptions = [MKLaunchOptionsDirectionsModeKey: directionsModeForMaps(travelMode)]
    _ = mapItemForCinema(cinema).openInMaps(launchOptions: launchOptions)
}

/// Photos of the street at the cinema, nil when Apple Maps has none.
func findLookAroundScene(_ cinema: Cinema) async -> MKLookAroundScene? {
    let request = MKLookAroundSceneRequest(coordinate: cinemaCoordinate(cinema))
    return try? await request.scene
}

private func directionsModeForMaps(_ travelMode: TravelMode) -> String {
    switch travelMode {
    case .walking:
        return MKLaunchOptionsDirectionsModeWalking
    case .driving:
        return MKLaunchOptionsDirectionsModeDriving
    }
}
