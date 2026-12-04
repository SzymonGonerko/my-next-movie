import SwiftData
import SwiftUI

/// The Saved tab: movies from the watch list, the newest first.
struct SavedMoviesView: View {
    @Query(sort: \SavedMovie.savedAt, order: .reverse) private var savedMovies: [SavedMovie]
    private let loadDetails: MovieDetailsLoader

    init(loadDetails: @escaping MovieDetailsLoader) {
        self.loadDetails = loadDetails
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Saved")
                .navigationDestination(for: Movie.self, destination: movieDetail)
        }
    }

    private func movieDetail(_ movie: Movie) -> some View {
        MovieDetailView(movie: movie, loadDetails: loadDetails)
    }

    @ViewBuilder
    private var content: some View {
        if savedMovies.isEmpty {
            ContentUnavailableView(
                "No saved movies",
                systemImage: symbolNameSaved,
                description: Text("Tap the bookmark on a movie's details screen to save it.")
            )
        } else {
            MovieGrid(title: "Watch Later", movies: moviesFromSaved(savedMovies))
        }
    }
}

/// Bookmark in the toolbar. Saves the movie, or removes it when it is already saved.
struct SaveMovieButton: View {
    let movie: Movie

    @Environment(\.modelContext) private var modelContext
    @Query private var savedCopies: [SavedMovie]

    init(movie: Movie) {
        self.movie = movie
        let movieId = movie.id
        _savedCopies = Query(filter: #Predicate { savedMovie in savedMovie.movieId == movieId })
    }

    var body: some View {
        Button {
            toggleSavedMovie(modelContext, movie, now: Date.now)
        } label: {
            Label(buttonTitle, systemImage: buttonSymbolName)
        }
    }

    private var isSaved: Bool {
        return !savedCopies.isEmpty
    }

    private var buttonTitle: String {
        return isSaved ? "Remove from Watch Later" : "Save to Watch Later"
    }

    private var buttonSymbolName: String {
        return isSaved ? symbolNameSavedFilled : symbolNameSaved
    }
}

#Preview {
    SavedMoviesView(loadDetails: fetchMovieDetails)
        .modelContainer(for: storedModelTypes, inMemory: true)
}
