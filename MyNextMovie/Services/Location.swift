import CoreLocation

/// How long to wait for a fresh position before giving up.
private let locationTimeout = Duration.seconds(10)

/// A fresh position of the user. After a refusal or 10 seconds `fallbackUserLocation`.
func findUserLocation() async -> UserLocation {
    return await withTaskGroup(of: UserLocation.self) { group in
        group.addTask { await findFreshUserLocation() }
        group.addTask { await fallbackAfterTimeout() }
        let firstLocation = await group.next() ?? fallbackUserLocation
        group.cancelAll()
        return firstLocation
    }
}

/// The last position the phone knows, at once. `fallbackUserLocation` when there is none.
func lastKnownUserLocation() -> UserLocation {
    guard let location = CLLocationManager().location else {
        return fallbackUserLocation
    }
    return userLocationFrom(location)
}

private func findFreshUserLocation() async -> UserLocation {
    let session = CLServiceSession(authorization: .whenInUse)
    defer { session.invalidate() }
    do {
        for try await update in CLLocationUpdate.liveUpdates() {
            if let location = update.location {
                return userLocationFrom(location)
            }
            if isLocationRefused(update) {
                return fallbackUserLocation
            }
        }
    } catch {
        return fallbackUserLocation
    }
    return fallbackUserLocation
}

/// Loses the race when a position comes first, then the group cancels the sleep.
private func fallbackAfterTimeout() async -> UserLocation {
    try? await Task.sleep(for: locationTimeout)
    return fallbackUserLocation
}

private func isLocationRefused(_ update: CLLocationUpdate) -> Bool {
    return update.authorizationDenied || update.authorizationDeniedGlobally
        || update.authorizationRestricted
}

private func userLocationFrom(_ location: CLLocation) -> UserLocation {
    return UserLocation(
        latitude: location.coordinate.latitude,
        longitude: location.coordinate.longitude,
        isKnown: true
    )
}
