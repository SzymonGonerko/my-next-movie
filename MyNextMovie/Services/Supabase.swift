import Foundation
import Supabase

// Supabase: accounts and the `saved_movies` table.
// See https://supabase.com/docs/reference/swift
private let savedMoviesTable = "saved_movies"
private let savedMoviesColumnId = "id"
private let savedMoviesColumnSavedAt = "saved_at"
/// Primary key of `saved_movies`: one user has a movie at most once.
private let savedMoviesConflictKey = "user_id,id"

let minimumPasswordLength = 6

/// Created by `supabase/seed.sql`.
let testAccountEmail = "test@test.test"
let testAccountPassword = "test"

private let missingKeysMessage = "Missing Supabase keys. Add them to Config/Secrets.xcconfig."

/// An error whose message the screens show as it is.
nonisolated struct SupabaseError: LocalizedError {
    let message: String

    var errorDescription: String? {
        return message
    }
}

/// One row of `saved_movies`. Without `user_id`, the database fills it in by itself.
nonisolated struct CloudSavedMovie: Codable, Equatable {
    let id: Int
    let title: String
    let overview: String
    let releaseDate: String
    let posterPath: String?
    let voteAverage: Double
    let genreIds: [Int]
    let savedAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case overview
        case releaseDate = "release_date"
        case posterPath = "poster_path"
        case voteAverage = "vote_average"
        case genreIds = "genre_ids"
        case savedAt = "saved_at"
    }
}

/// One client for the whole app, created on the first request.
private var sharedSupabaseClient: SupabaseClient?

private func requireSupabaseClient() throws -> SupabaseClient {
    if let sharedSupabaseClient {
        return sharedSupabaseClient
    }
    let anonKey = supabaseAnonKey()
    guard let projectURL = URL(string: supabaseURL()), projectURL.host() != nil, !anonKey.isEmpty
    else {
        throw SupabaseError(message: missingKeysMessage)
    }
    let client = SupabaseClient(supabaseURL: projectURL, supabaseKey: anonKey)
    sharedSupabaseClient = client
    return client
}

// MARK: - Account

/// The email of the user from the session in the keychain, empty when nobody is signed in.
/// Works without the network.
func supabaseSignedInEmail() -> String {
    guard let client = try? requireSupabaseClient() else {
        return ""
    }
    return client.auth.currentUser?.email ?? ""
}

func signInToSupabase(email: String, password: String) async throws -> String {
    let client = try requireSupabaseClient()
    let session = try await client.auth.signIn(email: email, password: password)
    return session.user.email ?? ""
}

/// Empty when the account has no session yet and waits for the email confirmation.
func signUpToSupabase(email: String, password: String) async throws -> String {
    let client = try requireSupabaseClient()
    let response = try await client.auth.signUp(email: email, password: password)
    guard let session = response.session else {
        return ""
    }
    return session.user.email ?? ""
}

/// A server error is skipped, so signing out works without the network too.
func signOutOfSupabase() async throws {
    let client = try requireSupabaseClient()
    try? await client.auth.signOut()
}

let supabaseAccountService = AccountService(
    signedInEmail: supabaseSignedInEmail,
    signIn: signInToSupabase,
    signUp: signUpToSupabase,
    signOut: signOutOfSupabase
)

// MARK: - Saved movies

/// Rows of the signed-in user, the newest first. RLS returns only that user's rows.
func fetchCloudSavedMovies() async throws -> [CloudSavedMovie] {
    let client = try requireSupabaseClient()
    let table = client.from(savedMoviesTable)
    let query = table.select().order(savedMoviesColumnSavedAt, ascending: false)
    let cloudMovies: [CloudSavedMovie] = try await query.execute().value
    return cloudMovies
}

/// Adds the rows. A movie the account already has stays as it is.
func uploadCloudSavedMovies(_ cloudMovies: [CloudSavedMovie]) async throws {
    if cloudMovies.isEmpty {
        return
    }
    let client = try requireSupabaseClient()
    let table = client.from(savedMoviesTable)
    let query = try table.upsert(
        cloudMovies,
        onConflict: savedMoviesConflictKey,
        returning: .minimal,
        ignoreDuplicates: true
    )
    _ = try await query.execute()
}

func removeCloudSavedMovie(movieId: Int) async throws {
    let client = try requireSupabaseClient()
    let table = client.from(savedMoviesTable)
    let query = table.delete(returning: .minimal).eq(savedMoviesColumnId, value: movieId)
    _ = try await query.execute()
}

let supabaseSavedMoviesCloud = SavedMoviesCloud(
    fetchMovies: fetchCloudSavedMovies,
    uploadMovies: uploadCloudSavedMovies,
    removeMovie: removeCloudSavedMovie
)
