import SwiftUI

/// The Account tab: who is signed in, the sync state and signing out.
struct AccountView: View {
    let viewModel: AccountViewModel

    var body: some View {
        NavigationStack {
            Form {
                signedInSection
                syncSection
                signOutSection
            }
            .navigationTitle("Account")
        }
    }

    private var signedInSection: some View {
        Section("Signed in as") {
            Text(viewModel.signedInEmail)
        }
    }

    private var syncSection: some View {
        Section("Saved movies") {
            syncStatus
        }
    }

    @ViewBuilder
    private var syncStatus: some View {
        switch viewModel.syncState {
        case .idle, .loading:
            Label("Syncing with your account", systemImage: symbolNameSyncing)
        case .loaded:
            Label("In sync with your account", systemImage: symbolNameInSync)
        case .failed:
            Label(viewModel.syncErrorMessage, systemImage: symbolNameError)
                .foregroundStyle(.red)
            Button("Try again") {
                Task { await viewModel.syncSavedMovies() }
            }
        }
    }

    private var signOutSection: some View {
        Section {
            Button("Sign Out", role: .destructive) {
                Task { await viewModel.signOut() }
            }
        } footer: {
            Text("Your saved movies stay in your account and disappear from this device.")
        }
    }
}

/// A view model for previews: any email and password signs in, without Supabase.
func previewAccountViewModel(signedInEmail: String) -> AccountViewModel {
    let account = AccountService(
        signedInEmail: { signedInEmail },
        signIn: { email, _ in email },
        signUp: { email, _ in email },
        signOut: {}
    )
    return AccountViewModel(account: account, syncSavedMovies: {}, clearSavedMovies: {})
}

#Preview {
    AccountView(viewModel: previewAccountViewModel(signedInEmail: testAccountEmail))
}
