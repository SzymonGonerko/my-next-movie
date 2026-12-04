import SwiftUI

private let signInIconSize: CGFloat = 64
private let signInFormMaxWidth: CGFloat = 420

/// The first screen of the app: sign in or create an account.
struct SignInView: View {
    @Bindable var viewModel: AccountViewModel

    var body: some View {
        ScrollView {
            VStack(spacing: spacingExtraLarge) {
                header
                fields
                buttons
                status
            }
            .padding()
            .padding(.top, spacingHuge)
            .frame(maxWidth: signInFormMaxWidth)
            .frame(maxWidth: .infinity)
        }
    }

    private var header: some View {
        VStack(spacing: spacingSmall) {
            Image(systemName: symbolNameMovies)
                .font(.system(size: signInIconSize))
                .foregroundStyle(.tint)
            Text("My Next Movie")
                .font(.system(.largeTitle, design: .serif, weight: .bold))
            Text("Sign in to keep your saved movies on every device.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var fields: some View {
        VStack(spacing: spacingMedium) {
            TextField("Email", text: $viewModel.email)
                .textContentType(.username)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            SecureField("Password", text: $viewModel.password)
                .textContentType(.password)
                .onSubmit(signIn)
        }
        .textFieldStyle(.roundedBorder)
    }

    private var buttons: some View {
        VStack(spacing: spacingMedium) {
            Button(action: signIn) {
                Text("Sign In").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!viewModel.canSignIn)
            Button(action: signUp) {
                Text("Create Account").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(!viewModel.canSignUp)
        }
        .controlSize(.large)
    }

    @ViewBuilder
    private var status: some View {
        if viewModel.state == .loading {
            ProgressView()
        } else if viewModel.state == .failed {
            Text(viewModel.errorMessage)
                .foregroundStyle(.red)
                .multilineTextAlignment(.center)
        } else if viewModel.isWaitingForEmailConfirmation {
            Text("Check your email and tap the link to confirm your account, then sign in.")
                .multilineTextAlignment(.center)
        } else {
            Text("A new account needs a password of at least \(minimumPasswordLength) characters.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private func signIn() {
        if !viewModel.canSignIn {
            return
        }
        Task { await viewModel.signIn() }
    }

    private func signUp() {
        Task { await viewModel.signUp() }
    }
}

#Preview {
    SignInView(viewModel: previewAccountViewModel(signedInEmail: ""))
}
