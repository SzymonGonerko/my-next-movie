import Foundation
import SwiftData
import Testing

@testable import MyNextMovie

private let firstDate = Date(timeIntervalSince1970: 0)
private let secondDate = firstDate.addingTimeInterval(60)
private let thirdDate = firstDate.addingTimeInterval(120)

/// The `saved_movies` table of one account, without Supabase.
/// A class, so the closures in `SavedMoviesCloud` and the test see the same rows.
@MainActor
private final class TestCloud {
    var movies: [CloudSavedMovie] = []
    var isOffline = false
    var uploadedMovieIds: [Int] = []

    var movieIds: [Int] {
        var ids: [Int] = []
        for cloudMovie in movies {
            ids.append(cloudMovie.id)
        }
        return ids.sorted()
    }

    func makeCloud() -> SavedMoviesCloud {
        return SavedMoviesCloud(
            fetchMovies: { try self.fetchMovies() },
            uploadMovies: { cloudMovies in try self.uploadMovies(cloudMovies) },
            removeMovie: { movieId in try self.removeMovie(movieId) }
        )
    }

    private func fetchMovies() throws -> [CloudSavedMovie] {
        try checkConnection()
        return movies.sorted { first, second in first.savedAt > second.savedAt }
    }

    /// Like `upsert` with `ignoreDuplicates`: a movie already here stays as it is.
    private func uploadMovies(_ cloudMovies: [CloudSavedMovie]) throws {
        try checkConnection()
        for cloudMovie in cloudMovies {
            uploadedMovieIds.append(cloudMovie.id)
            if !movieIds.contains(cloudMovie.id) {
                movies.append(cloudMovie)
            }
        }
    }

    private func removeMovie(_ movieId: Int) throws {
        try checkConnection()
        movies.removeAll { cloudMovie in cloudMovie.id == movieId }
    }

    private func checkConnection() throws {
        if isOffline {
            throw NoConnection()
        }
    }
}

@MainActor
private func makeCloudMovie(_ movie: Movie, savedAt: Date) -> CloudSavedMovie {
    return CloudSavedMovie(
        id: movie.id,
        title: movie.title,
        overview: movie.overview,
        releaseDate: movie.releaseDate,
        posterPath: movie.posterPath,
        voteAverage: movie.voteAverage,
        genreIds: movie.genreIds,
        savedAt: savedAt
    )
}

@MainActor
private func savedMovieIds(_ context: ModelContext) throws -> [Int] {
    var ids: [Int] = []
    for savedMovie in try context.fetch(FetchDescriptor<SavedMovie>()) {
        ids.append(savedMovie.movieId)
    }
    return ids.sorted()
}

@MainActor
struct SavedMoviesSyncTests {
    @Test func movieSavedOnDeviceGoesToAccount() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let testCloud = TestCloud()
        let movie = testMovies[0]
        toggleSavedMovie(context, movie, now: firstDate)

        try await syncSavedMovies(context, cloud: testCloud.makeCloud())

        #expect(testCloud.movies == [makeCloudMovie(movie, savedAt: firstDate)])
        #expect(fetchSavedMovies(context, movieId: movie.id).first?.isInCloud == true)
    }

    @Test func movieIsSentOnlyOnce() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let testCloud = TestCloud()
        toggleSavedMovie(context, testMovies[0], now: firstDate)

        try await syncSavedMovies(context, cloud: testCloud.makeCloud())
        try await syncSavedMovies(context, cloud: testCloud.makeCloud())

        #expect(testCloud.uploadedMovieIds == [testMovies[0].id])
    }

    @Test func movieFromAccountComesToDevice() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let testCloud = TestCloud()
        let movie = testMovies[1]
        testCloud.movies = [makeCloudMovie(movie, savedAt: firstDate)]

        try await syncSavedMovies(context, cloud: testCloud.makeCloud())

        let savedCopy = fetchSavedMovies(context, movieId: movie.id).first
        #expect(savedCopy.map(movieFromSaved) == movie)
        #expect(savedCopy?.savedAt == firstDate)
        #expect(savedCopy?.isInCloud == true)
    }

    @Test func deviceAndAccountListsAreMerged() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let testCloud = TestCloud()
        toggleSavedMovie(context, testMovies[0], now: firstDate)
        testCloud.movies = [makeCloudMovie(testMovies[1], savedAt: secondDate)]

        try await syncSavedMovies(context, cloud: testCloud.makeCloud())

        let bothIds = [testMovies[0].id, testMovies[1].id].sorted()
        #expect(try savedMovieIds(context) == bothIds)
        #expect(testCloud.movieIds == bothIds)
    }

    @Test func movieRemovedOnDeviceIsRemovedFromAccount() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let testCloud = TestCloud()
        let movie = testMovies[0]
        toggleSavedMovie(context, movie, now: firstDate)
        try await syncSavedMovies(context, cloud: testCloud.makeCloud())

        toggleSavedMovie(context, movie, now: secondDate)
        try await syncSavedMovies(context, cloud: testCloud.makeCloud())

        #expect(testCloud.movies.isEmpty)
        #expect(try context.fetchCount(FetchDescriptor<RemovedSavedMovie>()) == 0)
        #expect(!isMovieSaved(context, movieId: movie.id))
    }

    @Test func movieRemovedOnAnotherDeviceIsRemovedHere() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let testCloud = TestCloud()
        let movie = testMovies[0]
        toggleSavedMovie(context, movie, now: firstDate)
        try await syncSavedMovies(context, cloud: testCloud.makeCloud())

        testCloud.movies = []
        try await syncSavedMovies(context, cloud: testCloud.makeCloud())

        #expect(!isMovieSaved(context, movieId: movie.id))
    }

    @Test func changesMadeOfflineAreSentWithTheNextSync() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let testCloud = TestCloud()
        let cloud = testCloud.makeCloud()
        toggleSavedMovie(context, testMovies[0], now: firstDate)
        try await syncSavedMovies(context, cloud: cloud)

        testCloud.isOffline = true
        toggleSavedMovie(context, testMovies[0], now: secondDate)
        toggleSavedMovie(context, testMovies[1], now: secondDate)
        await #expect(throws: NoConnection.self) {
            try await syncSavedMovies(context, cloud: cloud)
        }
        #expect(testCloud.movieIds == [testMovies[0].id])

        testCloud.isOffline = false
        try await syncSavedMovies(context, cloud: cloud)
        #expect(testCloud.movieIds == [testMovies[1].id])
        #expect(try savedMovieIds(context) == [testMovies[1].id])
    }

    @Test func movieRemovedAndSavedAgainOfflineStays() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let testCloud = TestCloud()
        let cloud = testCloud.makeCloud()
        let movie = testMovies[0]
        toggleSavedMovie(context, movie, now: firstDate)
        try await syncSavedMovies(context, cloud: cloud)

        testCloud.isOffline = true
        toggleSavedMovie(context, movie, now: secondDate)
        toggleSavedMovie(context, movie, now: thirdDate)
        testCloud.isOffline = false
        try await syncSavedMovies(context, cloud: cloud)

        let savedCopy = fetchSavedMovies(context, movieId: movie.id).first
        #expect(testCloud.movieIds == [movie.id])
        #expect(savedCopy?.savedAt == thirdDate)
        #expect(savedCopy?.isInCloud == true)
        #expect(try context.fetchCount(FetchDescriptor<RemovedSavedMovie>()) == 0)
    }
}

@MainActor
struct CloudSavedMovieTests {
    @Test func encodesColumnNamesInSnakeCase() throws {
        let cloudMovie = makeCloudMovie(testMovies[0], savedAt: firstDate)

        let data = try JSONEncoder().encode(cloudMovie)
        let row = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let columns = Set((row ?? [:]).keys)

        let snakeCaseColumns: Set<String> = [
            "release_date", "poster_path", "vote_average", "genre_ids", "saved_at",
        ]
        #expect(columns.isSuperset(of: snakeCaseColumns))
    }

    @Test func cloudCopyKeepsEveryMovieField() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let movie = testMovies[0]
        let savedMovie = SavedMovie(movie: movie, savedAt: firstDate, isInCloud: false)
        context.insert(savedMovie)

        let cloudMovie = cloudMovieFromSaved(savedMovie)

        #expect(movieFromCloud(cloudMovie) == movie)
        #expect(cloudMovie.savedAt == firstDate)
    }
}
