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

/// Creates the account view model and gives the screens loaders that store
/// TMDB responses in SwiftData. Both need the context, so they are made here.
private struct RootView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var account: AccountViewModel?

    var body: some View {
        if let account {
            AppTabs(
                account: account,
                loadPopularMovies: loadPopularMoviesWithCache,
                loadDetails: loadDetailsWithCache
            )
        } else {
            Color.clear.onAppear(perform: makeAccount)
        }
    }

    private func makeAccount() {
        let context = modelContext
        let newAccount = AccountViewModel(
            account: supabaseAccountService,
            syncSavedMovies: {
                try await syncSavedMovies(context, cloud: supabaseSavedMoviesCloud)
            },
            clearSavedMovies: { clearSavedMovies(context) }
        )
        #if DEBUG
            newAccount.email = testAccountEmail
            newAccount.password = testAccountPassword
        #endif
        account = newAccount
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

/// The tabs for a signed-in user, the sign-in screen otherwise.
/// Syncs at start, when the app becomes active and when a change waits to be sent.
private struct AppTabs: View {
    let account: AccountViewModel
    let loadPopularMovies: MovieLoader
    let loadDetails: MovieDetailsLoader

    @Environment(\.scenePhase) private var scenePhase
    @Query(filter: #Predicate<SavedMovie> { savedMovie in savedMovie.isInCloud == false })
    private var unsentSavedMovies: [SavedMovie]
    @Query private var removalMarks: [RemovedSavedMovie]

    var body: some View {
        content
            .task { await account.syncSavedMovies() }
            .onChange(of: scenePhase) { _, newPhase in syncWhenActive(newPhase) }
            .onChange(of: unsentChangeCount) { oldCount, newCount in
                syncWhenChangesGrow(oldCount, newCount)
            }
    }

    @ViewBuilder
    private var content: some View {
        if account.isSignedIn {
            tabs
        } else {
            SignInView(viewModel: account)
        }
    }

    private var tabs: some View {
        TabView {
            Tab("Movies", systemImage: symbolNameMovies) {
                movieList
            }
            Tab("Saved", systemImage: symbolNameSaved) {
                SavedMoviesView(loadDetails: loadDetails)
            }
            Tab("Cinemas", systemImage: symbolNameCinema) {
                cinemaMap
            }
            Tab("Account", systemImage: symbolNameAccount) {
                AccountView(viewModel: account)
            }
            Tab("Search", systemImage: symbolNameSearch, role: .search) {
                search
            }
        }
    }

    private var movieList: some View {
        MovieListView(
            viewModel: MovieListViewModel(loadMovies: loadPopularMovies),
            loadDetails: loadDetails
        )
    }

    private var cinemaMap: some View {
        let viewModel = CinemaMapViewModel(
            cinemas: wroclawCinemas,
            findUserLocation: findUserLocation,
            lastKnownLocation: lastKnownUserLocation
        )
        return CinemaMapView(viewModel: viewModel, findRoute: findMapKitRoute, placement: .tab)
    }

    private var search: some View {
        SearchView(
            viewModel: SearchViewModel(searchMovies: searchTMDBMovies),
            loadDetails: loadDetails
        )
    }

    /// Saved movies not yet in the account plus movies to remove from it.
    private var unsentChangeCount: Int {
        return unsentSavedMovies.count + removalMarks.count
    }

    private func syncWhenActive(_ phase: ScenePhase) {
        if phase == .active {
            Task { await account.syncSavedMovies() }
        }
    }

    /// A falling count is the result of a sync and needs no other one.
    private func syncWhenChangesGrow(_ oldCount: Int, _ newCount: Int) {
        if newCount > oldCount {
            Task { await account.syncSavedMovies() }
        }
    }
}
