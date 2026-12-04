import CoreLocation
import MapKit
import Testing

@testable import MyNextMovie

@MainActor
struct CinemaTests {
    @Test func sortsCinemasClosestFirst() {
        let sortedCinemas = cinemasSortedByDistance(testCinemas, from: testUserLocation)

        #expect(
            namesOf(sortedCinemas) == [
                "DCF", "Kino Nowe Horyzonty", "Multikino Pasaż Grunwaldzki", "Helios Magnolia",
            ]
        )
    }

    @Test func measuresDistanceOfEveryCinema() {
        let sortedCinemas = cinemasSortedByDistance(testCinemas, from: testUserLocation)

        for cinema in sortedCinemas {
            #expect(cinema.distanceInMeters > 0)
        }
        // DCF is about 800 m from Wrocław Główny.
        #expect(sortedCinemas[0].distanceInMeters > 700)
        #expect(sortedCinemas[0].distanceInMeters < 900)
    }

    @Test func sortsCinemasAtTheSameDistanceByName() {
        let secondByName = makeCinema(id: "b", name: "B Cinema")
        let firstByName = makeCinema(id: "a", name: "A Cinema")

        let sameDistanceCinemas = [secondByName, firstByName]

        let sortedCinemas = cinemasSortedByDistance(sameDistanceCinemas, from: testUserLocation)

        #expect(namesOf(sortedCinemas) == ["A Cinema", "B Cinema"])
    }

    @Test func findsPositionOfCinema() {
        #expect(positionOfCinema(testCinemas, cinemaId: "dcf") == 2)
        #expect(positionOfCinema(testCinemas, cinemaId: "missing") == cinemaNotFound)
        #expect(containsCinema(testCinemas, cinemaId: "helios-magnolia"))
        #expect(!containsCinema(testCinemas, cinemaId: "missing"))
    }

    @Test func unknownDistanceIsEmptyText() {
        #expect(formattedDistance(unknownDistance) == "")
        #expect(formattedDistance(850) == "850 m")
        #expect(formattedDistance(2400) == "2.4 km")
    }

    @Test func phoneLinkHasOnlyDigits() {
        #expect(phoneURL(testCinemaNoweHoryzonty) == URL(string: "tel:+48717864566"))
        #expect(hasPhoneNumber(testCinemaNoweHoryzonty))
    }

    @Test func noPhoneOrWebsiteMeansNoLink() {
        #expect(phoneURL(testCinemaHelios) == nil)
        #expect(websiteURL(testCinemaHelios) == nil)
        #expect(!hasPhoneNumber(testCinemaHelios))
        #expect(!hasWebsite(testCinemaHelios))
    }

    /// A cinema at the place of DCF, for checking the order by name.
    private func makeCinema(id: String, name: String) -> Cinema {
        return Cinema(
            id: id,
            name: name,
            address: "",
            phoneNumber: "",
            website: "",
            latitude: testCinemaDCF.latitude,
            longitude: testCinemaDCF.longitude
        )
    }
}

@MainActor
struct WroclawCinemasTests {
    @Test func everyCinemaIsOnTheStartMap() {
        for cinema in wroclawCinemas {
            #expect(isInRegion(cinemaCoordinate(cinema), wroclawMapRegion), "\(cinema.name)")
        }
    }

    @Test func idsAreUnique() {
        var ids = Set<String>()
        for cinema in wroclawCinemas {
            ids.insert(cinema.id)
        }
        #expect(ids.count == wroclawCinemas.count)
    }

    @Test func everyCinemaHasAddressAndWebsite() {
        for cinema in wroclawCinemas {
            #expect(!cinema.address.isEmpty, "\(cinema.name)")
            #expect(hasWebsite(cinema), "\(cinema.name)")
        }
    }

    @Test func pointOutsideRegionIsNotOnTheMap() {
        let warsaw = CLLocationCoordinate2D(latitude: 52.2297, longitude: 21.0122)
        let movedRegion = regionMoved(wroclawMapRegion, to: warsaw)

        #expect(!isInRegion(warsaw, wroclawMapRegion))
        #expect(isInRegion(warsaw, movedRegion))
    }
}

@MainActor
struct MapKitConversionTests {
    @Test func mapItemForCinemaKeepsNameAndPosition() {
        let mapItem = mapItemForCinema(testCinemaDCF)

        #expect(mapItem.name == testCinemaDCF.name)
        #expect(mapItem.location.coordinate.latitude == testCinemaDCF.latitude)
        #expect(mapItem.location.coordinate.longitude == testCinemaDCF.longitude)
    }

    @Test func travelModeBecomesMapKitTransportType() {
        #expect(transportTypeForMapKit(.walking) == .walking)
        #expect(transportTypeForMapKit(.driving) == .automobile)
    }
}
