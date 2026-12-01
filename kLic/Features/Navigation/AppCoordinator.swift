//
//  AppCoordinator.swift
//  kLic
//
//  App-level navigation coordinator
//

import SwiftUI
import Combine

@MainActor
final class AppCoordinator: ObservableObject {
    @Published var isAuthenticated: Bool
    @Published var showOnboarding: Bool = false
    
    private let authService = AuthService.shared
    
    init() {
        self.isAuthenticated = TokenStore.shared.isLoggedIn
        
        if !UserDefaults.standard.bool(forKey: "hasCompletedOnboarding") {
            showOnboarding = true
        }
    }
    
    func completeOnboarding() {
        UserDefaults.standard.set(true, forKey: "hasCompletedOnboarding")
        showOnboarding = false
    }
}

// MARK: - Coordinator View

struct CoordinatorView: View {
    @StateObject private var coordinator = AppCoordinator()
    @StateObject private var authService = AuthService.shared
    
    var body: some View {
        Group {
            if coordinator.showOnboarding {
                OnboardingView {
                    coordinator.completeOnboarding()
                }
            } else if authService.isAuthenticated {
                MainTabView()
            } else {
                LoginView()
            }
        }
        .animation(.easeInOut, value: authService.isAuthenticated)
        .animation(.easeInOut, value: coordinator.showOnboarding)
    }
}

// MARK: - Onboarding View

struct OnboardingView: View {
    let onComplete: () -> Void
    @State private var currentPage = 0
    
    private let pages = [
        OnboardingPage(image: "video.fill", title: "Watch Reels", description: "Discover amazing short videos from creators around the world"),
        OnboardingPage(image: "person.2.fill", title: "Connect with Friends", description: "Follow your friends and share your favorite moments"),
        OnboardingPage(image: "sparkles", title: "Create & Share", description: "Express yourself with powerful editing tools")
    ]
    
    var body: some View {
        VStack {
            TabView(selection: $currentPage) {
                ForEach(pages.indices, id: \.self) { index in
                    VStack(spacing: 30) {
                        Spacer()
                        Image(systemName: pages[index].image)
                            .font(.system(size: 80))
                            .foregroundStyle(LinearGradient(colors: [.pink, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                        VStack(spacing: 16) {
                            Text(pages[index].title).font(.title.bold())
                            Text(pages[index].description).font(.body).foregroundColor(.secondary).multilineTextAlignment(.center).padding(.horizontal, 40)
                        }
                        Spacer()
                        Spacer()
                    }
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            
            Button {
                if currentPage < pages.count - 1 {
                    withAnimation { currentPage += 1 }
                } else {
                    onComplete()
                }
            } label: {
                Text(currentPage < pages.count - 1 ? "Next" : "Get Started")
                    .font(.headline).foregroundColor(.white).frame(maxWidth: .infinity).padding()
                    .background(LinearGradient(colors: [.pink, .purple], startPoint: .leading, endPoint: .trailing))
                    .cornerRadius(12)
            }
            .padding(.horizontal, 24).padding(.bottom, 40)
        }
    }
}

private struct OnboardingPage {
    let image: String
    let title: String
    let description: String
}

// MARK: - Login View

struct LoginView: View {
    @State private var email = ""
    @State private var password = ""
    @State private var showPassword = false
    @State private var isLoading = false
    @State private var isGoogleLoading = false
    @State private var isAppleLoading = false
    @State private var error: String?
    @State private var showRegister = false
    @State private var showForgotPassword = false
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    Spacer(minLength: 40)
                    
                    // Logo
                    VStack(spacing: 8) {
                        Text("kLic")
                            .font(.system(size: 48, weight: .bold))
                            .foregroundStyle(LinearGradient(colors: [.pink, .purple], startPoint: .leading, endPoint: .trailing))
                        Text("Connect. Create. Share.")
                            .font(.subheadline).foregroundColor(.secondary)
                    }
                    .padding(.bottom, 20)
                    
                    // Social Login Buttons
                    VStack(spacing: 12) {
                        // Google Sign In
                        if AppConfig.Features.googleSignInEnabled {
                            Button {
                                signInWithGoogle()
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "g.circle.fill").font(.title2)
                                    if isGoogleLoading {
                                        ProgressView()
                                    } else {
                                        Text("Continue with Google").font(.headline)
                                    }
                                }
                                .foregroundColor(.primary)
                                .frame(maxWidth: .infinity).padding()
                                .background(Color(.secondarySystemBackground))
                                .cornerRadius(12)
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.gray.opacity(0.3), lineWidth: 1))
                            }
                            .disabled(isLoading || isGoogleLoading || isAppleLoading)
                        }
                        
                        // Apple Sign In (only if enabled - requires paid developer account)
                        if AppConfig.Features.appleSignInEnabled {
                            Button {
                                signInWithApple()
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "apple.logo").font(.title2)
                                    if isAppleLoading {
                                        ProgressView().tint(.white)
                                    } else {
                                        Text("Continue with Apple").font(.headline)
                                    }
                                }
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity).padding()
                                .background(Color.black)
                                .cornerRadius(12)
                            }
                            .disabled(isLoading || isGoogleLoading || isAppleLoading)
                        }
                    }
                    .padding(.horizontal, 24)
                    
                    // Divider
                    HStack {
                        Rectangle().fill(Color.gray.opacity(0.3)).frame(height: 1)
                        Text("or").font(.subheadline).foregroundColor(.secondary)
                        Rectangle().fill(Color.gray.opacity(0.3)).frame(height: 1)
                    }
                    .padding(.horizontal, 24)
                    
                    // Email/Password Form
                    VStack(spacing: 16) {
                        TextField("Email or Username", text: $email)
                            .textFieldStyle(KLicTextFieldStyle())
                            .textContentType(.emailAddress)
                            .keyboardType(.emailAddress)
                            .autocapitalization(.none)
                            .autocorrectionDisabled()
                        
                        // Password with eye toggle
                        HStack {
                            Group {
                                if showPassword {
                                    TextField("Password", text: $password)
                                } else {
                                    SecureField("Password", text: $password)
                                }
                            }
                            .textContentType(.oneTimeCode)
                            .autocorrectionDisabled()
                            
                            Button { showPassword.toggle() } label: {
                                Image(systemName: showPassword ? "eye.slash.fill" : "eye.fill").foregroundColor(.gray)
                            }
                        }
                        .padding()
                        .background(Color(.secondarySystemBackground))
                        .cornerRadius(12)
                        
                        if let error = error {
                            Text(error).font(.caption).foregroundColor(.red).multilineTextAlignment(.center)
                        }
                        
                        Button { login() } label: {
                            Group {
                                if isLoading {
                                    ProgressView().progressViewStyle(CircularProgressViewStyle(tint: .white))
                                } else {
                                    Text("Log In")
                                }
                            }
                            .font(.headline).foregroundColor(.white).frame(maxWidth: .infinity).padding()
                            .background(LinearGradient(colors: [.pink, .purple], startPoint: .leading, endPoint: .trailing))
                            .cornerRadius(12)
                        }
                        .disabled(email.isEmpty || password.isEmpty || isLoading || isGoogleLoading || isAppleLoading)
                        
                        Button { showForgotPassword = true } label: {
                            Text("Forgot Password?").font(.subheadline).foregroundColor(.secondary)
                        }
                    }
                    .padding(.horizontal, 24)
                    
                    Spacer(minLength: 20)
                    
                    // Register link
                    HStack {
                        Text("Don't have an account?").foregroundColor(.secondary)
                        Button { showRegister = true } label: {
                            Text("Sign Up").fontWeight(.semibold)
                                .foregroundStyle(LinearGradient(colors: [.pink, .purple], startPoint: .leading, endPoint: .trailing))
                        }
                    }
                    .font(.subheadline).padding(.bottom, 20)
                }
            }
            .sheet(isPresented: $showRegister) { RegisterView() }
            .sheet(isPresented: $showForgotPassword) { ForgotPasswordView(prefillEmail: email.contains("@") ? email : "") }
        }
    }
    
    private func login() {
        isLoading = true
        error = nil
        Task {
            do {
                try await AuthService.shared.login(email: email, password: password)
            } catch {
                self.error = error.localizedDescription
            }
            isLoading = false
        }
    }
    
    private func signInWithGoogle() {
        isGoogleLoading = true
        error = nil
        Task {
            do {
                try await GoogleAuthService.shared.signInAndAuthenticate()
            } catch let googleError as GoogleAuthError {
                if case .cancelled = googleError { } else { self.error = googleError.localizedDescription }
            } catch {
                self.error = error.localizedDescription
            }
            isGoogleLoading = false
        }
    }
    
    private func signInWithApple() {
        isAppleLoading = true
        error = nil
        Task {
            do {
                try await AppleAuthService.shared.signInAndAuthenticate()
            } catch let appleError as AppleAuthError {
                if case .cancelled = appleError { } else { self.error = appleError.localizedDescription }
            } catch {
                self.error = error.localizedDescription
            }
            isAppleLoading = false
        }
    }
}

// MARK: - Register View

struct RegisterView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var email = ""
    @State private var username = ""
    @State private var password = ""
    @State private var confirmPassword = ""
    @State private var showPassword = false
    @State private var showConfirmPassword = false
    @State private var isLoading = false
    @State private var isGoogleLoading = false
    @State private var isAppleLoading = false
    @State private var error: String?
    @State private var showUserExistsAlert = false
    @State private var showForgotPassword = false
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    Text("Create Account").font(.title.bold()).padding(.top, 20)
                    
                    // Social Sign Up
                    VStack(spacing: 12) {
                        if AppConfig.Features.googleSignInEnabled {
                            Button {
                                signInWithGoogle()
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "g.circle.fill").font(.title2)
                                    if isGoogleLoading { ProgressView() } else { Text("Sign up with Google").font(.headline) }
                                }
                                .foregroundColor(.primary).frame(maxWidth: .infinity).padding()
                                .background(Color(.secondarySystemBackground)).cornerRadius(12)
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.gray.opacity(0.3), lineWidth: 1))
                            }
                            .disabled(isLoading || isGoogleLoading || isAppleLoading)
                        }
                        
                        if AppConfig.Features.appleSignInEnabled {
                            Button {
                                signInWithApple()
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "apple.logo").font(.title2)
                                    if isAppleLoading { ProgressView().tint(.white) } else { Text("Sign up with Apple").font(.headline) }
                                }
                                .foregroundColor(.white).frame(maxWidth: .infinity).padding()
                                .background(Color.black).cornerRadius(12)
                            }
                            .disabled(isLoading || isGoogleLoading || isAppleLoading)
                        }
                    }
                    .padding(.horizontal, 24)
                    
                    // Divider
                    HStack {
                        Rectangle().fill(Color.gray.opacity(0.3)).frame(height: 1)
                        Text("or").font(.subheadline).foregroundColor(.secondary)
                        Rectangle().fill(Color.gray.opacity(0.3)).frame(height: 1)
                    }
                    .padding(.horizontal, 24)
                    
                    VStack(spacing: 16) {
                        TextField("Email", text: $email)
                            .textFieldStyle(KLicTextFieldStyle())
                            .textContentType(.emailAddress).keyboardType(.emailAddress)
                            .autocapitalization(.none).autocorrectionDisabled()
                        
                        TextField("Username", text: $username)
                            .textFieldStyle(KLicTextFieldStyle())
                            .textContentType(.username).autocapitalization(.none).autocorrectionDisabled()
                        
                        // Password
                        HStack {
                            Group {
                                if showPassword { TextField("Password", text: $password) }
                                else { SecureField("Password", text: $password) }
                            }
                            .textContentType(.oneTimeCode).autocorrectionDisabled()
                            Button { showPassword.toggle() } label: {
                                Image(systemName: showPassword ? "eye.slash.fill" : "eye.fill").foregroundColor(.gray)
                            }
                        }
                        .padding().background(Color(.secondarySystemBackground)).cornerRadius(12)
                        
                        // Confirm Password
                        HStack {
                            Group {
                                if showConfirmPassword { TextField("Confirm Password", text: $confirmPassword) }
                                else { SecureField("Confirm Password", text: $confirmPassword) }
                            }
                            .textContentType(.oneTimeCode).autocorrectionDisabled()
                            Button { showConfirmPassword.toggle() } label: {
                                Image(systemName: showConfirmPassword ? "eye.slash.fill" : "eye.fill").foregroundColor(.gray)
                            }
                        }
                        .padding().background(Color(.secondarySystemBackground)).cornerRadius(12)
                        
                        if !password.isEmpty && password.count < 8 {
                            Text("Password must be at least 8 characters").font(.caption).foregroundColor(.orange)
                        }
                        
                        if let error = error {
                            Text(error).font(.caption).foregroundColor(.red).multilineTextAlignment(.center)
                        }
                        
                        Button { register() } label: {
                            Group {
                                if isLoading { ProgressView().progressViewStyle(CircularProgressViewStyle(tint: .white)) }
                                else { Text("Sign Up") }
                            }
                            .font(.headline).foregroundColor(.white).frame(maxWidth: .infinity).padding()
                            .background(LinearGradient(colors: [.pink, .purple], startPoint: .leading, endPoint: .trailing))
                            .cornerRadius(12)
                        }
                        .disabled(!isFormValid || isLoading || isGoogleLoading || isAppleLoading)
                    }
                    .padding(.horizontal, 24)
                    
                    Spacer(minLength: 20)
                    
                    HStack {
                        Text("Already have an account?").foregroundColor(.secondary)
                        Button { dismiss() } label: {
                            Text("Log In").fontWeight(.semibold)
                                .foregroundStyle(LinearGradient(colors: [.pink, .purple], startPoint: .leading, endPoint: .trailing))
                        }
                    }
                    .font(.subheadline).padding(.bottom, 20)
                }
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                }
            }
            .alert("Account Already Exists", isPresented: $showUserExistsAlert) {
                Button("Log In") { dismiss() }
                Button("Forgot Password?") { showForgotPassword = true }
                Button("Try Different Email", role: .cancel) { }
            } message: {
                Text("An account with this email or username already exists.")
            }
            .sheet(isPresented: $showForgotPassword) { ForgotPasswordView(prefillEmail: email) }
        }
    }
    
    private var isFormValid: Bool {
        !email.isEmpty && !username.isEmpty && !password.isEmpty && password == confirmPassword && password.count >= 8
    }
    
    private func register() {
        guard password == confirmPassword else { error = "Passwords don't match"; return }
        isLoading = true
        error = nil
        Task {
            do {
                try await AuthService.shared.register(email: email, username: username, password: password)
                dismiss()
            } catch let apiError as APIError {
                if case .conflict = apiError { showUserExistsAlert = true; error = nil }
                else { self.error = apiError.localizedDescription }
            } catch {
                self.error = error.localizedDescription
            }
            isLoading = false
        }
    }
    
    private func signInWithGoogle() {
        isGoogleLoading = true
        error = nil
        Task {
            do {
                try await GoogleAuthService.shared.signInAndAuthenticate()
                dismiss()
            } catch let googleError as GoogleAuthError {
                if case .cancelled = googleError { } else { self.error = googleError.localizedDescription }
            } catch {
                self.error = error.localizedDescription
            }
            isGoogleLoading = false
        }
    }
    
    private func signInWithApple() {
        isAppleLoading = true
        error = nil
        Task {
            do {
                try await AppleAuthService.shared.signInAndAuthenticate()
                dismiss()
            } catch let appleError as AppleAuthError {
                if case .cancelled = appleError { } else { self.error = appleError.localizedDescription }
            } catch {
                self.error = error.localizedDescription
            }
            isAppleLoading = false
        }
    }
}

// MARK: - Forgot Password View

struct ForgotPasswordView: View {
    @Environment(\.dismiss) private var dismiss
    var prefillEmail: String = ""
    @State private var email = ""
    @State private var isLoading = false
    @State private var error: String?
    @State private var successMessage: String?
    @State private var emailSent = false
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Image(systemName: "key.fill")
                    .font(.system(size: 60))
                    .foregroundStyle(LinearGradient(colors: [.pink, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .padding(.top, 40)
                
                Text("Reset Password").font(.title.bold())
                Text("Enter your email address and we'll send you a link to reset your password.")
                    .font(.subheadline).foregroundColor(.secondary).multilineTextAlignment(.center).padding(.horizontal, 24)
                
                VStack(spacing: 16) {
                    TextField("Email", text: $email)
                        .textFieldStyle(KLicTextFieldStyle())
                        .textContentType(.emailAddress).keyboardType(.emailAddress)
                        .autocapitalization(.none).autocorrectionDisabled()
                    
                    if let error = error { Text(error).font(.caption).foregroundColor(.red) }
                    if let success = successMessage {
                        HStack {
                            Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                            Text(success).font(.caption).foregroundColor(.green)
                        }
                    }
                    
                    Button { sendResetEmail() } label: {
                        Group {
                            if isLoading { ProgressView().progressViewStyle(CircularProgressViewStyle(tint: .white)) }
                            else { Text(emailSent ? "Resend Email" : "Send Reset Link") }
                        }
                        .font(.headline).foregroundColor(.white).frame(maxWidth: .infinity).padding()
                        .background(LinearGradient(colors: [.pink, .purple], startPoint: .leading, endPoint: .trailing))
                        .cornerRadius(12)
                    }
                    .disabled(email.isEmpty || isLoading)
                    
                    if emailSent {
                        Button { dismiss() } label: {
                            Text("Back to Login").font(.subheadline).foregroundColor(.secondary)
                        }
                        .padding(.top, 8)
                    }
                }
                .padding(.horizontal, 24)
                
                Spacer()
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                }
            }
            .onAppear { if !prefillEmail.isEmpty { email = prefillEmail } }
        }
    }
    
    private func sendResetEmail() {
        isLoading = true
        error = nil
        successMessage = nil
        Task {
            do {
                try await AuthService.shared.requestPasswordReset(email: email)
                emailSent = true
                successMessage = "Reset link sent! Check your email."
            } catch {
                self.error = error.localizedDescription
            }
            isLoading = false
        }
    }
}

// MARK: - Custom Text Field Style

struct KLicTextFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .padding()
            .background(Color(.secondarySystemBackground))
            .cornerRadius(12)
    }
}

#Preview("Login") { LoginView() }
