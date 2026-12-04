/// Signs in or creates an account and returns the email of the signed-in user.
/// An empty string means the account waits for the user to confirm the email.
typealias AccountRequest = (_ email: String, _ password: String) async throws -> String

/// Functions of the account. The view model knows nothing about Supabase:
/// the app passes Supabase functions, tests pass closures.
struct AccountService {
    let signedInEmail: @MainActor () -> String
    let signIn: AccountRequest
    let signUp: AccountRequest
    let signOut: () async throws -> Void
}

/// Functions of the table with the saved movies of the signed-in user.
struct SavedMoviesCloud {
    let fetchMovies: () async throws -> [CloudSavedMovie]
    let uploadMovies: (_ cloudMovies: [CloudSavedMovie]) async throws -> Void
    let removeMovie: (_ movieId: Int) async throws -> Void
}
