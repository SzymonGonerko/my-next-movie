import Foundation
import SwiftData
import Testing

@testable import MyNextMovie

private let startDate = Date(timeIntervalSince1970: 0)
private let secondsPerMinute: TimeInterval = 60
private let popularKey = "popular"

/// The fixed start date plus whole minutes, so tests know which date is newer.
private func minutesAfterStart(_ minutes: Int) -> Date {
    return startDate.addingTimeInterval(secondsPerMinute * TimeInterval(minutes))
}

/// A new, empty database in memory. Keep it in a variable until the end of the test.
@MainActor
func makeTestContainer() throws -> ModelContainer {
    let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
    return try ModelContainer(for: Schema(storedModelTypes), configurations: [configuration])
}

@MainActor
struct SavedMovieTests {
    @Test func toggleSavesThenRemoves() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let movie = testMovies[0]

        toggleSavedMovie(context, movie, now: minutesAfterStart(1))
        #expect(isMovieSaved(context, movieId: movie.id))

        toggleSavedMovie(context, movie, now: minutesAfterStart(2))
        #expect(!isMovieSaved(context, movieId: movie.id))
    }

    @Test func savedCopyKeepsEveryField() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let movieWithoutPoster = Movie(
            id: 1,
            title: "Announced",
            overview: "",
            releaseDate: "",
            posterPath: nil,
            voteAverage: 0,
            genreIds: []
        )

        for movie in [testMovies[0], movieWithoutPoster] {
            toggleSavedMovie(context, movie, now: minutesAfterStart(1))
            let savedCopies = fetchSavedMovies(context, movieId: movie.id)
            #expect(moviesFromSaved(savedCopies) == [movie])
        }
    }

    @Test func removingMovieTheAccountHasLeavesAMark() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let movie = testMovies[0]
        context.insert(SavedMovie(movie: movie, savedAt: minutesAfterStart(1), isInCloud: true))

        toggleSavedMovie(context, movie, now: minutesAfterStart(2))

        #expect(!isMovieSaved(context, movieId: movie.id))
        #expect(fetchRemovalMarks(context, movieId: movie.id).count == 1)
    }

    @Test func removingMovieOnlyOnDeviceLeavesNoMark() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let movie = testMovies[0]

        toggleSavedMovie(context, movie, now: minutesAfterStart(1))
        toggleSavedMovie(context, movie, now: minutesAfterStart(2))

        #expect(!isMovieSaved(context, movieId: movie.id))
        #expect(try context.fetchCount(FetchDescriptor<RemovedSavedMovie>()) == 0)
    }

    @Test func clearRemovesMoviesAndMarks() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let movieInCloud = testMovies[0]
        context.insert(
            SavedMovie(movie: movieInCloud, savedAt: minutesAfterStart(1), isInCloud: true)
        )
        toggleSavedMovie(context, movieInCloud, now: minutesAfterStart(2))
        toggleSavedMovie(context, testMovies[1], now: minutesAfterStart(3))

        clearSavedMovies(context)

        #expect(try context.fetchCount(FetchDescriptor<SavedMovie>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<RemovedSavedMovie>()) == 0)
    }
}

@MainActor
struct SearchHistoryTests {
    @Test func newestSearchComesFirst() throws {
        let container = try makeTestContainer()
        let context = container.mainContext

        recordSearch(context, query: "matrix", now: minutesAfterStart(1))
        recordSearch(context, query: "alien", now: minutesAfterStart(2))

        #expect(recentQueries(context) == ["alien", "matrix"])
    }

    @Test func repeatedSearchMovesToTop() throws {
        let container = try makeTestContainer()
        let context = container.mainContext

        recordSearch(context, query: "matrix", now: minutesAfterStart(1))
        recordSearch(context, query: "alien", now: minutesAfterStart(2))
        recordSearch(context, query: "matrix", now: minutesAfterStart(3))

        #expect(recentQueries(context) == ["matrix", "alien"])
    }

    @Test func emptyAndSpacesAreNotRecorded() throws {
        let container = try makeTestContainer()
        let context = container.mainContext

        recordSearch(context, query: "", now: minutesAfterStart(1))
        recordSearch(context, query: "   ", now: minutesAfterStart(2))
        recordSearch(context, query: "  dune  ", now: minutesAfterStart(3))

        #expect(recentQueries(context) == ["dune"])
    }

    @Test func keepsOnlyRecentSearches() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let searchCount = 13

        for minute in 1...searchCount {
            recordSearch(context, query: "search " + String(minute), now: minutesAfterStart(minute))
        }

        let storedCount = try context.fetchCount(FetchDescriptor<SearchHistoryEntry>())
        #expect(storedCount == maxSearchHistoryCount)
        #expect(recentQueries(context).first == "search " + String(searchCount))
    }

    @Test func clearRemovesEverything() throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        recordSearch(context, query: "matrix", now: minutesAfterStart(1))
        recordSearch(context, query: "alien", now: minutesAfterStart(2))

        clearSearchHistory(context)

        #expect(recentSearches(context).isEmpty)
    }

    private func recentQueries(_ context: ModelContext) -> [String] {
        var queries: [String] = []
        for entry in recentSearches(context) {
            queries.append(entry.query)
        }
        return queries
    }
}

@MainActor
struct ResponseCacheTests {
    private let oldData = Data("old".utf8)
    private let newData = Data("new".utf8)

    @Test func missingKeyGivesEmptyData() throws {
        let container = try makeTestContainer()
        let context = container.mainContext

        #expect(cachedResponseData(context, key: popularKey).isEmpty)
    }

    @Test func storingAgainReplacesData() throws {
        let container = try makeTestContainer()
        let context = container.mainContext

        storeCachedResponse(context, key: popularKey, data: oldData, now: minutesAfterStart(1))
        storeCachedResponse(context, key: popularKey, data: newData, now: minutesAfterStart(2))

        #expect(cachedResponseData(context, key: popularKey) == newData)
        #expect(try context.fetchCount(FetchDescriptor<CachedResponse>()) == 1)
    }

    @Test func freshAnswerIsReturnedAndCached() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        let freshData = newData

        let data = try await fetchWithCacheFallback(context, key: popularKey) { freshData }

        #expect(data == freshData)
        #expect(cachedResponseData(context, key: popularKey) == freshData)
    }

    @Test func cachedAnswerIsReturnedWhenOffline() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext
        storeCachedResponse(context, key: popularKey, data: oldData, now: minutesAfterStart(1))

        let data = try await fetchWithCacheFallback(context, key: popularKey) {
            throw NoConnection()
        }

        #expect(data == oldData)
    }

    @Test func errorIsRethrownWhenNothingCached() async throws {
        let container = try makeTestContainer()
        let context = container.mainContext

        await #expect(throws: NoConnection.self) {
            try await fetchWithCacheFallback(context, key: popularKey) {
                throw NoConnection()
            }
        }
    }
}
