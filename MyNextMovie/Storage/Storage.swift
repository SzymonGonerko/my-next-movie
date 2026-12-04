import Foundation
import SwiftData

/// How many recent searches the Search screen remembers.
let maxSearchHistoryCount = 10

// Every function takes the context and the current date as parameters.
// The app passes its own context and `Date.now`, tests an in-memory database and a fixed date.

// MARK: - Watch list

/// Saved copies of the movie: an empty array or one copy.
func fetchSavedMovies(_ context: ModelContext, movieId: Int) -> [SavedMovie] {
    let descriptor = FetchDescriptor<SavedMovie>(
        predicate: #Predicate { savedMovie in savedMovie.movieId == movieId }
    )
    return (try? context.fetch(descriptor)) ?? []
}

func isMovieSaved(_ context: ModelContext, movieId: Int) -> Bool {
    return !fetchSavedMovies(context, movieId: movieId).isEmpty
}

/// Saves the movie, or removes it when it is already saved.
func toggleSavedMovie(_ context: ModelContext, _ movie: Movie, now: Date) {
    let savedCopies = fetchSavedMovies(context, movieId: movie.id)
    if savedCopies.isEmpty {
        context.insert(SavedMovie(movie: movie, savedAt: now))
        return
    }
    for savedMovie in savedCopies {
        context.delete(savedMovie)
    }
}

/// The saved copy as a Movie again, for views and nav
func movieFromSaved(_ savedMovie: SavedMovie) -> Movie {
    return Movie(
        id: savedMovie.movieId,
        title: savedMovie.title,
        overview: savedMovie.overview,
        releaseDate: savedMovie.releaseDate,
        posterPath: savedMovie.posterPath,
        voteAverage: savedMovie.voteAverage,
        genreIds: savedMovie.genreIds
    )
}

func moviesFromSaved(_ savedMovies: [SavedMovie]) -> [Movie] {
    var movies: [Movie] = []
    for savedMovie in savedMovies {
        movies.append(movieFromSaved(savedMovie))
    }
    return movies
}

/// Remembers the search. A text already in the history gets the new date and moves to the top.
func recordSearch(_ context: ModelContext, query: String, now: Date) {
    let trimmedQuery = query.trimmingCharacters(in: .whitespaces)
    if trimmedQuery.isEmpty {
        return
    }
    let descriptor = FetchDescriptor<SearchHistoryEntry>(
        predicate: #Predicate { entry in entry.query == trimmedQuery }
    )
    let existingEntries = (try? context.fetch(descriptor)) ?? []
    if let existingEntry = existingEntries.first {
        existingEntry.searchedAt = now
    } else {
        context.insert(SearchHistoryEntry(query: trimmedQuery, searchedAt: now))
    }
    removeOldSearches(context)
}

/// The newest first, at most `maxSearchHistoryCount`.
func recentSearches(_ context: ModelContext) -> [SearchHistoryEntry] {
    return Array(allSearchesNewestFirst(context).prefix(maxSearchHistoryCount))
}

func clearSearchHistory(_ context: ModelContext) {
    for entry in allSearchesNewestFirst(context) {
        context.delete(entry)
    }
}

/// Keeps the `maxSearchHistoryCount` newest entries and removes the older ones.
/// `fetchOffset` skips objects not yet written to disk, so the loop counts by itself.
private func removeOldSearches(_ context: ModelContext) {
    var keptCount = 0
    for entry in allSearchesNewestFirst(context) {
        if keptCount < maxSearchHistoryCount {
            keptCount += 1
        } else {
            context.delete(entry)
        }
    }
}

private func allSearchesNewestFirst(_ context: ModelContext) -> [SearchHistoryEntry] {
    let descriptor = FetchDescriptor<SearchHistoryEntry>(
        sortBy: [SortDescriptor(\.searchedAt, order: .reverse)]
    )
    return (try? context.fetch(descriptor)) ?? []
}

// MARK: - Response cache

/// Keeps the JSON under the key. One key holds one response, a new one replaces the old one.
func storeCachedResponse(_ context: ModelContext, key: String, data: Data, now: Date) {
    if let cachedResponse = fetchCachedResponses(context, key: key).first {
        cachedResponse.data = data
        cachedResponse.fetchedAt = now
        return
    }
    context.insert(CachedResponse(key: key, data: data, fetchedAt: now))
}

/// The stored JSON, empty `Data()` when there is none.
func cachedResponseData(_ context: ModelContext, key: String) -> Data {
    return fetchCachedResponses(context, key: key).first?.data ?? Data()
}

/// Calls `fetch()` first, stores and returns its result.
/// When `fetch()` throws, returns the stored JSON, or throws the same error when there is none.
func fetchWithCacheFallback(
    _ context: ModelContext,
    key: String,
    fetch: () async throws -> Data
) async throws -> Data {
    do {
        let data = try await fetch()
        storeCachedResponse(context, key: key, data: data, now: Date.now)
        return data
    } catch {
        let cachedData = cachedResponseData(context, key: key)
        if cachedData.isEmpty {
            throw error
        }
        return cachedData
    }
}

private func fetchCachedResponses(_ context: ModelContext, key: String) -> [CachedResponse] {
    let descriptor = FetchDescriptor<CachedResponse>(
        predicate: #Predicate { cachedResponse in cachedResponse.key == key }
    )
    return (try? context.fetch(descriptor)) ?? []
}
