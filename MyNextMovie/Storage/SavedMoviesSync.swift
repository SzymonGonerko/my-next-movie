import Foundation
import SwiftData

// SwiftData is the source for the screens, Supabase is a copy in the cloud.
// The user can save or remove a movie during every `await`, so after each one
// the functions read the database again and carry only movie ids across it.

/// Makes the device and the account have the same movies, in three steps.
/// Throws when a request fails. Changes not sent stay marked and go with the next sync.
func syncSavedMovies(_ context: ModelContext, cloud: SavedMoviesCloud) async throws {
    try await sendRemovals(context, cloud: cloud)
    try await mergeMoviesFromCloud(context, cloud: cloud)
    try await sendNewMovies(context, cloud: cloud)
}

/// The row to send.
func cloudMovieFromSaved(_ savedMovie: SavedMovie) -> CloudSavedMovie {
    return CloudSavedMovie(
        id: savedMovie.movieId,
        title: savedMovie.title,
        overview: savedMovie.overview,
        releaseDate: savedMovie.releaseDate,
        posterPath: savedMovie.posterPath,
        voteAverage: savedMovie.voteAverage,
        genreIds: savedMovie.genreIds,
        savedAt: savedMovie.savedAt
    )
}

func movieFromCloud(_ cloudMovie: CloudSavedMovie) -> Movie {
    return Movie(
        id: cloudMovie.id,
        title: cloudMovie.title,
        overview: cloudMovie.overview,
        releaseDate: cloudMovie.releaseDate,
        posterPath: cloudMovie.posterPath,
        voteAverage: cloudMovie.voteAverage,
        genreIds: cloudMovie.genreIds
    )
}

/// Step 1: movies removed on this device are removed from the account.
private func sendRemovals(_ context: ModelContext, cloud: SavedMoviesCloud) async throws {
    var removedMovieIds: [Int] = []
    for removalMark in (try? context.fetch(FetchDescriptor<RemovedSavedMovie>())) ?? [] {
        removedMovieIds.append(removalMark.movieId)
    }
    for movieId in removedMovieIds {
        try await cloud.removeMovie(movieId)
        removeRemovalMarks(context, movieId: movieId)
    }
}

/// Step 2: the account is the pattern for the device.
private func mergeMoviesFromCloud(_ context: ModelContext, cloud: SavedMoviesCloud) async throws {
    let cloudMovies = try await cloud.fetchMovies()
    var cloudMovieIds = Set<Int>()
    for cloudMovie in cloudMovies {
        cloudMovieIds.insert(cloudMovie.id)
    }
    removeMoviesMissingInCloud(context, cloudMovieIds: cloudMovieIds)
    for cloudMovie in cloudMovies {
        mergeCloudMovie(context, cloudMovie)
    }
}

/// Removed on another device: the account had the movie and does not have it any more.
private func removeMoviesMissingInCloud(_ context: ModelContext, cloudMovieIds: Set<Int>) {
    for savedMovie in (try? context.fetch(FetchDescriptor<SavedMovie>())) ?? [] {
        if savedMovie.isInCloud && !cloudMovieIds.contains(savedMovie.movieId) {
            context.delete(savedMovie)
        }
    }
}

/// Adds a movie from the account, or marks the copy on this device as being in the account.
/// A movie with a removal mark does not come back.
private func mergeCloudMovie(_ context: ModelContext, _ cloudMovie: CloudSavedMovie) {
    if !fetchRemovalMarks(context, movieId: cloudMovie.id).isEmpty {
        return
    }
    let savedCopies = fetchSavedMovies(context, movieId: cloudMovie.id)
    if savedCopies.isEmpty {
        let movie = movieFromCloud(cloudMovie)
        context.insert(SavedMovie(movie: movie, savedAt: cloudMovie.savedAt, isInCloud: true))
        return
    }
    for savedMovie in savedCopies {
        savedMovie.isInCloud = true
    }
}

/// Step 3: new movies from this device go to the account in one request.
private func sendNewMovies(_ context: ModelContext, cloud: SavedMoviesCloud) async throws {
    let descriptor = FetchDescriptor<SavedMovie>(
        predicate: #Predicate { savedMovie in savedMovie.isInCloud == false }
    )
    var cloudMovies: [CloudSavedMovie] = []
    for savedMovie in (try? context.fetch(descriptor)) ?? [] {
        cloudMovies.append(cloudMovieFromSaved(savedMovie))
    }
    if cloudMovies.isEmpty {
        return
    }
    try await cloud.uploadMovies(cloudMovies)
    for cloudMovie in cloudMovies {
        markAsSent(context, movieId: cloudMovie.id)
    }
}

/// A movie removed while it was being sent gets a removal mark, so it leaves the account too.
private func markAsSent(_ context: ModelContext, movieId: Int) {
    let savedCopies = fetchSavedMovies(context, movieId: movieId)
    if savedCopies.isEmpty {
        addRemovalMark(context, movieId: movieId)
        return
    }
    for savedMovie in savedCopies {
        savedMovie.isInCloud = true
    }
}
