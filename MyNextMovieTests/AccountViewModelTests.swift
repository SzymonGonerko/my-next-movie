import Testing

@testable import MyNextMovie

private let testEmail = "test@test.test"
private let shortPassword = "test"
private let longPassword = "secret123"

/// Pretends to be the account and records what the view model asked for.
@MainActor
private final class TestAccount {
    var signedInEmail = ""
    var isOffline = false
    var needsEmailConfirmation = false
    var syncCount = 0
    var clearCount = 0
    var requestedEmails: [String] = []
    var events: [String] = []

    func request(email: String, createsAccount: Bool) throws -> String {
        requestedEmails.append(email)
        if isOffline {
            throw NoConnection()
        }
        if createsAccount && needsEmailConfirmation {
            return ""
        }
        signedInEmail = email
        return email
    }

    func sync() throws {
        syncCount += 1
        events.append("sync")
        if isOffline {
            throw NoConnection()
        }
    }

    func signOut() {
        events.append("signOut")
        signedInEmail = ""
    }

    func clear() {
        clearCount += 1
        events.append("clear")
    }
}

@MainActor
private func makeViewModel(_ testAccount: TestAccount) -> AccountViewModel {
    let account = AccountService(
        signedInEmail: { testAccount.signedInEmail },
        signIn: { email, _ in try testAccount.request(email: email, createsAccount: false) },
        signUp: { email, _ in try testAccount.request(email: email, createsAccount: true) },
        signOut: { testAccount.signOut() }
    )
    return AccountViewModel(
        account: account,
        syncSavedMovies: { try testAccount.sync() },
        clearSavedMovies: { testAccount.clear() }
    )
}

@MainActor
struct AccountViewModelTests {
    @Test func startsSignedOut() {
        let viewModel = makeViewModel(TestAccount())

        #expect(!viewModel.isSignedIn)
        #expect(viewModel.signedInEmail.isEmpty)
    }

    @Test func newAccountNeedsLongEnoughPassword() {
        let viewModel = makeViewModel(TestAccount())
        viewModel.email = testEmail

        viewModel.password = shortPassword
        #expect(viewModel.canSignIn)
        #expect(!viewModel.canSignUp)

        viewModel.password = longPassword
        #expect(viewModel.canSignUp)
    }

    @Test func signInTrimsEmailClearsPasswordAndSyncs() async {
        let testAccount = TestAccount()
        let viewModel = makeViewModel(testAccount)
        viewModel.email = "  " + testEmail + "  "
        viewModel.password = shortPassword

        await viewModel.signIn()

        #expect(testAccount.requestedEmails == [testEmail])
        #expect(viewModel.signedInEmail == testEmail)
        #expect(viewModel.isSignedIn)
        #expect(viewModel.password.isEmpty)
        #expect(testAccount.syncCount == 1)
        #expect(viewModel.syncState == .loaded)
    }

    @Test func showsErrorWhenSignInFails() async {
        let testAccount = TestAccount()
        testAccount.isOffline = true
        let viewModel = makeViewModel(testAccount)
        viewModel.email = testEmail
        viewModel.password = shortPassword

        await viewModel.signIn()

        #expect(viewModel.state == .failed)
        #expect(viewModel.errorMessage == "No connection")
        #expect(!viewModel.isSignedIn)
    }

    @Test func signUpSignsInWhenNoConfirmationIsNeeded() async {
        let testAccount = TestAccount()
        let viewModel = makeViewModel(testAccount)
        viewModel.email = testEmail
        viewModel.password = longPassword

        await viewModel.signUp()

        #expect(viewModel.isSignedIn)
        #expect(!viewModel.isWaitingForEmailConfirmation)
        #expect(testAccount.syncCount == 1)
    }

    @Test func signUpWaitsForEmailConfirmation() async {
        let testAccount = TestAccount()
        testAccount.needsEmailConfirmation = true
        let viewModel = makeViewModel(testAccount)
        viewModel.email = testEmail
        viewModel.password = longPassword

        await viewModel.signUp()

        #expect(viewModel.isWaitingForEmailConfirmation)
        #expect(!viewModel.isSignedIn)
        #expect(testAccount.syncCount == 0)
    }

    @Test func userFromLastTimeIsSignedInAtOnce() {
        let testAccount = TestAccount()
        testAccount.signedInEmail = testEmail

        let viewModel = makeViewModel(testAccount)

        #expect(viewModel.isSignedIn)
        #expect(viewModel.signedInEmail == testEmail)
    }

    @Test func doesNotSyncWhenSignedOut() async {
        let testAccount = TestAccount()
        let viewModel = makeViewModel(testAccount)

        await viewModel.syncSavedMovies()

        #expect(testAccount.syncCount == 0)
        #expect(viewModel.syncState == .idle)
    }

    @Test func showsErrorWhenSyncFails() async {
        let testAccount = TestAccount()
        testAccount.signedInEmail = testEmail
        testAccount.isOffline = true
        let viewModel = makeViewModel(testAccount)

        await viewModel.syncSavedMovies()

        #expect(viewModel.syncState == .failed)
        #expect(viewModel.syncErrorMessage == "No connection")
    }

    @Test func syncWorksAgainAfterFailure() async {
        let testAccount = TestAccount()
        testAccount.signedInEmail = testEmail
        testAccount.isOffline = true
        let viewModel = makeViewModel(testAccount)
        await viewModel.syncSavedMovies()

        testAccount.isOffline = false
        await viewModel.syncSavedMovies()

        #expect(viewModel.syncState == .loaded)
        #expect(testAccount.syncCount == 2)
    }

    @Test func signOutSyncsThenClearsDevice() async {
        let testAccount = TestAccount()
        testAccount.signedInEmail = testEmail
        let viewModel = makeViewModel(testAccount)

        await viewModel.signOut()

        #expect(testAccount.events == ["sync", "signOut", "clear"])
        #expect(testAccount.clearCount == 1)
        #expect(!viewModel.isSignedIn)
    }
}
