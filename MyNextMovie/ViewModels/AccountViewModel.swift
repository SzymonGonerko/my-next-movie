import Foundation
import Observation

/// State of the account and of the sync of saved movies.
/// A class only because SwiftUI's @Observable requires one.
@Observable
final class AccountViewModel {
    var email = ""
    var password = ""
    /// Empty when nobody is signed in.
    private(set) var signedInEmail = ""
    private(set) var state = LoadState.idle
    private(set) var errorMessage = ""
    private(set) var isWaitingForEmailConfirmation = false
    private(set) var syncState = LoadState.idle
    private(set) var syncErrorMessage = ""

    private let account: AccountService
    private let syncWithCloud: () async throws -> Void
    private let clearSavedMovies: @MainActor () -> Void
    private var isSyncing = false
    private var isSyncRequestedAgain = false

    init(
        account: AccountService,
        syncSavedMovies: @escaping () async throws -> Void,
        clearSavedMovies: @escaping @MainActor () -> Void
    ) {
        self.account = account
        self.syncWithCloud = syncSavedMovies
        self.clearSavedMovies = clearSavedMovies
        // Read at once, so a signed-in user never sees the sign-in screen.
        self.signedInEmail = account.signedInEmail()
    }

    var isSignedIn: Bool {
        return !signedInEmail.isEmpty
    }

    var canSignIn: Bool {
        return !trimmedEmail.isEmpty && !password.isEmpty && state != .loading
    }

    var canSignUp: Bool {
        return canSignIn && password.count >= minimumPasswordLength
    }

    func signIn() async {
        await submit(account.signIn)
    }

    func signUp() async {
        await submit(account.signUp)
    }

    /// Starts a sync, or when one is running, asks for one more after it.
    /// Two syncs at once would change the list at the same time.
    func syncSavedMovies() async {
        if !isSignedIn {
            return
        }
        if isSyncing {
            isSyncRequestedAgain = true
            return
        }
        isSyncing = true
        isSyncRequestedAgain = true
        while isSyncRequestedAgain && isSignedIn {
            isSyncRequestedAgain = false
            await syncOnce()
        }
        isSyncing = false
    }

    /// Sends the last changes first, then signs out and clears this device.
    func signOut() async {
        await syncSavedMovies()
        try? await account.signOut()
        signedInEmail = ""
        state = .idle
        syncState = .idle
        syncErrorMessage = ""
        clearSavedMovies()
    }

    private var trimmedEmail: String {
        return email.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The same path for signing in and creating an account, with a different request.
    private func submit(_ request: AccountRequest) async {
        state = .loading
        errorMessage = ""
        isWaitingForEmailConfirmation = false
        let requestEmail = trimmedEmail
        do {
            let resultEmail = try await request(requestEmail, password)
            email = requestEmail
            password = ""
            state = .loaded
            if resultEmail.isEmpty {
                isWaitingForEmailConfirmation = true
                return
            }
            signedInEmail = resultEmail
            await syncSavedMovies()
        } catch {
            errorMessage = error.localizedDescription
            state = .failed
        }
    }

    private func syncOnce() async {
        syncState = .loading
        do {
            try await syncWithCloud()
            syncState = .loaded
        } catch {
            syncErrorMessage = error.localizedDescription
            syncState = .failed
        }
    }
}
