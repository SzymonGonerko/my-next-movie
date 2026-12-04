import SwiftData
import SwiftUI

@main
struct MyNextMovieApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(for: storedModelTypes)
    }
}

/// Gives the screens loaders that store TMDB responses in SwiftData.
/// View models take loaders without a context, so the context is added here.
private struct RootView: View {
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        TabView {
            Tab("Movies", systemImage: symbolNameMovies) {
                movieList
            }
            Tab("Saved", systemImage: symbolNameSaved) {
                savedMovies
            }
            Tab("Search", systemImage: symbolNameSearch, role: .search) {
                search
            }
        }
    }

    private var movieList: some View {
        MovieListView(
            viewModel: MovieListViewModel(loadMovies: loadPopularMoviesWithCache),
            loadDetails: loadDetailsWithCache
        )
    }

    private var savedMovies: some View {
        SavedMoviesView(loadDetails: loadDetailsWithCache)
    }

    private var search: some View {
        SearchView(
            viewModel: SearchViewModel(searchMovies: searchTMDBMovies),
            loadDetails: loadDetailsWithCache
        )
    }

    /// A `MovieLoader`.
    private func loadPopularMoviesWithCache() async throws -> [Movie] {
        return try await loadPopularMovies(cache: modelContext)
    }

    /// A `MovieDetailsLoader`.
    private func loadDetailsWithCache(movieId: Int) async throws -> MovieDetails {
        return try await loadTMDBMovieDetails(movieId: movieId, cache: modelContext)
    }
}
