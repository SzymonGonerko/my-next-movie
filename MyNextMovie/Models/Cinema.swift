import CoreLocation
import Foundation

// Lab 6: the data types of the Cinemas tab are ready.
// Write the other constants and the functions from task 1 in this file.

/// Distance of a cinema before the app knows where the user is.
nonisolated let unknownDistance: CLLocationDistance = -1

/// A cinema in Wrocław, a plain struct,
/// so the views and tests do not depend on `MKMapItem`.
nonisolated struct Cinema: Identifiable, Hashable {
    let id: String
    let name: String
    let address: String  // empty when unknown
    let phoneNumber: String  // empty when unknown
    let website: String  // empty when unknown
    let latitude: CLLocationDegrees
    let longitude: CLLocationDegrees
    var distanceInMeters = unknownDistance
}

/// Where the user is. `isKnown` is false when the app does not know it.
nonisolated struct UserLocation: Equatable {
    let latitude: CLLocationDegrees
    let longitude: CLLocationDegrees
    let isKnown: Bool
}

/// `selectedCinemaId` when no cinema is selected.
let noCinemaSelected = ""

/// `positionOfCinema` when the list has no cinema with the id.
let cinemaNotFound = -1

/// Rynek, used while the user's position is unknown.
let fallbackCoordinate = CLLocationCoordinate2D(latitude: 51.1100, longitude: 17.0320)
let fallbackUserLocation = UserLocation(
    latitude: fallbackCoordinate.latitude,
    longitude: fallbackCoordinate.longitude,
    isKnown: false
)

private let metersPerKilometer: CLLocationDistance = 1000
private let kilometersFormat = "%.1f km"
private let phoneURLPrefix = "tel:"
private let phoneURLCharacters = "+0123456789"

func cinemaCoordinate(_ cinema: Cinema) -> CLLocationCoordinate2D {
    return CLLocationCoordinate2D(latitude: cinema.latitude, longitude: cinema.longitude)
}

func userCoordinate(_ userLocation: UserLocation) -> CLLocationCoordinate2D {
    return CLLocationCoordinate2D(
        latitude: userLocation.latitude,
        longitude: userLocation.longitude
    )
}

/// Distance in a straight line, in meters.
func distanceInMeters(from userLocation: UserLocation, to cinema: Cinema) -> CLLocationDistance {
    let userPoint = CLLocation(latitude: userLocation.latitude, longitude: userLocation.longitude)
    let cinemaPoint = CLLocation(latitude: cinema.latitude, longitude: cinema.longitude)
    return cinemaPoint.distance(from: userPoint)
}

/// The cinemas with their distance from the user, the closest first.
func cinemasSortedByDistance(_ cinemas: [Cinema], from userLocation: UserLocation) -> [Cinema] {
    var measuredCinemas: [Cinema] = []
    for cinema in cinemas {
        var measuredCinema = cinema
        measuredCinema.distanceInMeters = distanceInMeters(from: userLocation, to: cinema)
        measuredCinemas.append(measuredCinema)
    }
    return measuredCinemas.sorted(by: isCloser)
}

/// The closer cinema first, by name when both are as far.
/// With unknown distances this sorts by name.
func isCloser(_ first: Cinema, _ second: Cinema) -> Bool {
    if first.distanceInMeters != second.distanceInMeters {
        return first.distanceInMeters < second.distanceInMeters
    }
    return first.name < second.name
}

/// Index of the cinema in the list, `cinemaNotFound` when it is not there.
func positionOfCinema(_ cinemas: [Cinema], cinemaId: String) -> Int {
    for (position, cinema) in cinemas.enumerated() {
        if cinema.id == cinemaId {
            return position
        }
    }
    return cinemaNotFound
}

func containsCinema(_ cinemas: [Cinema], cinemaId: String) -> Bool {
    return positionOfCinema(cinemas, cinemaId: cinemaId) != cinemaNotFound
}

/// 850 -> "850 m", 2400 -> "2.4 km", `unknownDistance` -> "".
func formattedDistance(_ distance: CLLocationDistance) -> String {
    if distance < 0 {
        return ""
    }
    if distance < metersPerKilometer {
        return String(Int(distance.rounded())) + " m"
    }
    return String(format: kilometersFormat, distance / metersPerKilometer)
}

/// "+48 71 786 45 66" -> "tel:+48717864566", nil when the number is unknown.
func phoneURL(_ cinema: Cinema) -> URL? {
    var dialledCharacters = ""
    for character in cinema.phoneNumber where phoneURLCharacters.contains(character) {
        dialledCharacters.append(character)
    }
    if dialledCharacters.isEmpty {
        return nil
    }
    return URL(string: phoneURLPrefix + dialledCharacters)
}

func hasPhoneNumber(_ cinema: Cinema) -> Bool {
    return phoneURL(cinema) != nil
}

func websiteURL(_ cinema: Cinema) -> URL? {
    if cinema.website.isEmpty {
        return nil
    }
    return URL(string: cinema.website)
}

func hasWebsite(_ cinema: Cinema) -> Bool {
    return websiteURL(cinema) != nil
}
