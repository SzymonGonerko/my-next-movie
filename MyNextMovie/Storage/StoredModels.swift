import Foundation
import SwiftData

/// A movie on the watch list. It keeps every field of `Movie`,
/// so the Saved tab works without the network.
@Model
final class SavedMovie {
    @Attribute(.unique) var movieId: Int
    var title: String
    var overview: String
    var releaseDate: String  // "1999-03-31", empty when unknown
    var posterPath: String?  // nil when TMDB has no poster
    var voteAverage: Double
    var genreIds: [Int]
    var savedAt: Date
    /// Whether the Supabase account already has this movie.
    var isInCloud: Bool = false

    init(movie: Movie, savedAt: Date, isInCloud: Bool) {
        self.movieId = movie.id
        self.title = movie.title
        self.overview = movie.overview
        self.releaseDate = movie.releaseDate
        self.posterPath = movie.posterPath
        self.voteAverage = movie.voteAverage
        self.genreIds = movie.genreIds
        self.savedAt = savedAt
        self.isInCloud = isInCloud
    }
}

/// Mark: the movie was removed on this device, but not yet from the account.
/// A movie is either in `SavedMovie` or in `RemovedSavedMovie`, never in both.
@Model
final class RemovedSavedMovie {
    @Attribute(.unique) var movieId: Int

    init(movieId: Int) {
        self.movieId = movieId
    }
}

/// One text from the search field, remembered when the user pressed Search.
@Model
final class SearchHistoryEntry {
    @Attribute(.unique) var query: String
    var searchedAt: Date

    init(query: String, searchedAt: Date) {
        self.query = query
        self.searchedAt = searchedAt
    }
}

/// The last TMDB response for one request, shown when the network is down.
@Model
final class CachedResponse {
    @Attribute(.unique) var key: String  // "popular" or "movie/603"
    var data: Data  // raw JSON from TMDB
    var fetchedAt: Date

    init(key: String, data: Data, fetchedAt: Date) {
        self.key = key
        self.data = data
        self.fetchedAt = fetchedAt
    }
}

/// Every model the app keeps in SwiftData.
let storedModelTypes: [any PersistentModel.Type] = [
    SavedMovie.self,
    RemovedSavedMovie.self,
    SearchHistoryEntry.self,
    CachedResponse.self,
]
