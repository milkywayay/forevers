import SwiftUI

struct EmailValidator {
    func isEmail(_ email: String) -> Bool {
        let emailRegex = "[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,64}"
        let emailPredicate = NSPredicate(format: "SELF MATCHES %@", emailRegex)
        return emailPredicate.evaluate(with: email)
    }
}

enum AuthFocusField: Hashable {
    case email, nickname, password, code
}

struct LoginView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @State private var email = ""
    @State private var password = ""
    @State private var nickname = ""
    @State private var isRegisterMode = false
    @State private var showPassword = false
    @State private var verificationCode = ""
    @State private var showForgotPassword = false
    @State private var agreedToPrivacyPolicy = false
    @FocusState private var focusedField: AuthFocusField?

    private let privacyPolicyURL = URL(string: "https://message.cosmicps.com/privacy.html")!
    private let brand = AppTheme.accentGreen

    private var canSubmit: Bool {
        guard agreedToPrivacyPolicy,
              !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !password.isEmpty,
              !authViewModel.isLoading else { return false }
        if isRegisterMode {
            return authViewModel.codeSent && verificationCode.trimmingCharacters(in: .whitespacesAndNewlines).count == 6
        }
        return true
    }

    var body: some View {
        ZStack {
            AuthAtmosphereBackground()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    brandHeader
                        .padding(.top, 56)
                        .padding(.bottom, 28)

                    VStack(spacing: 22) {
                        modeSwitcher

                        VStack(spacing: 14) {
                            AuthInputField(
                                icon: "envelope",
                                placeholder: L10n.raw("邮箱", "Email", lang: languageSettings.current),
                                text: $email,
                                keyboard: .emailAddress,
                                focused: $focusedField,
                                field: .email
                            )

                            if isRegisterMode {
                                AuthInputField(
                                    icon: "person",
                                    placeholder: L10n.raw("昵称（可选）", "Nickname (optional)", lang: languageSettings.current),
                                    text: $nickname,
                                    keyboard: .default,
                                    focused: $focusedField,
                                    field: .nickname
                                )
                            }

                            AuthPasswordField(
                                placeholder: L10n.raw("密码", "Password", lang: languageSettings.current),
                                text: $password,
                                showPassword: $showPassword,
                                focused: $focusedField,
                                field: .password
                            )

                            if isRegisterMode {
                                verificationRow
                            }
                        }

                        if let errorMessage = authViewModel.errorMessage {
                            errorBanner(errorMessage)
                        }

                        privacyRow
                        primaryActions
                        languageRow
                        switchModeRow
                    }
                    .padding(22)
                    .background(
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .fill(Color.white.opacity(0.94))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .stroke(Color.white.opacity(0.7), lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(0.08), radius: 28, x: 0, y: 14)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 40)
                }
            }
        }
        .sheet(isPresented: $showForgotPassword) {
            ForgotPasswordView()
                .environmentObject(authViewModel)
                .environmentObject(languageSettings)
        }
    }

    // MARK: - Sections

    private var brandHeader: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.55))
                    .frame(width: 92, height: 92)

                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.12, green: 0.72, blue: 0.58),
                                Color(red: 0.05, green: 0.52, blue: 0.48)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 76, height: 76)
                    .shadow(color: brand.opacity(0.35), radius: 18, x: 0, y: 8)

                Image(systemName: "leaf.fill")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundColor(.white)
                    .rotationEffect(.degrees(-18))
            }

            VStack(spacing: 8) {
                Text(L10n.appName(lang: languageSettings.current))
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundColor(Color(red: 0.08, green: 0.18, blue: 0.20))
                    .tracking(1)

                Text(
                    isRegisterMode
                    ? L10n.raw("用一个邮箱，开始你的浮生故事", "Create an account to begin", lang: languageSettings.current)
                    : L10n.raw("回来继续你的对话与动态", "Welcome back to your chats & moments", lang: languageSettings.current)
                )
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(Color(red: 0.22, green: 0.34, blue: 0.36).opacity(0.85))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
            }
        }
    }

    private var modeSwitcher: some View {
        HStack(spacing: 6) {
            modeChip(
                title: L10n.raw("登录", "Log in", lang: languageSettings.current),
                selected: !isRegisterMode
            ) {
                switchMode(toRegister: false)
            }
            modeChip(
                title: L10n.raw("注册", "Sign up", lang: languageSettings.current),
                selected: isRegisterMode
            ) {
                switchMode(toRegister: true)
            }
        }
        .padding(5)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(red: 0.93, green: 0.96, blue: 0.95))
        )
    }

    private func modeChip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: selected ? .semibold : .medium))
                .foregroundColor(selected ? .white : Color(red: 0.28, green: 0.38, blue: 0.38))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(selected ? brand : Color.clear)
                )
        }
        .buttonStyle(.plain)
    }

    private var verificationRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                AuthInputField(
                    icon: "number",
                    placeholder: L10n.raw("6 位验证码", "6-digit code", lang: languageSettings.current),
                    text: $verificationCode,
                    keyboard: .numberPad,
                    focused: $focusedField,
                    field: .code
                )

                Button {
                    let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
                    if EmailValidator().isEmail(trimmed) {
                        authViewModel.sendVerificationCode(email: trimmed)
                    } else {
                        authViewModel.errorMessage = L10n.raw("请输入有效的邮箱地址", "Please enter a valid email.", lang: languageSettings.current)
                    }
                } label: {
                    Text(
                        authViewModel.codeCountdown > 0
                        ? "\(authViewModel.codeCountdown)s"
                        : L10n.raw("获取验证码", "Get code", lang: languageSettings.current)
                    )
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .frame(minWidth: 104, minHeight: 52)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(
                                (authViewModel.codeCountdown > 0 || email.isEmpty)
                                ? Color.gray.opacity(0.45)
                                : brand
                            )
                    )
                }
                .disabled(authViewModel.codeCountdown > 0 || email.isEmpty || authViewModel.isLoading)
            }

            #if DEBUG
            if let sentCode = authViewModel.sentCode {
                Text(L10n.raw("验证码（开发环境）: \(sentCode)", "Code (DEBUG): \(sentCode)", lang: languageSettings.current))
                    .font(.caption)
                    .foregroundColor(brand)
            }
            #endif

            if let hint = authViewModel.codeSentHint {
                Label(hint, systemImage: "envelope.badge")
                    .font(.caption)
                    .foregroundColor(Color(red: 0.28, green: 0.4, blue: 0.4))
            }
        }
    }

    private var privacyRow: some View {
        HStack(alignment: .top, spacing: 10) {
            Button {
                agreedToPrivacyPolicy.toggle()
            } label: {
                Image(systemName: agreedToPrivacyPolicy ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22))
                    .foregroundColor(agreedToPrivacyPolicy ? brand : Color.gray.opacity(0.55))
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.t(.privacyAgreeLabel, lang: languageSettings.current))
                    .font(.system(size: 13))
                    .foregroundColor(Color(red: 0.25, green: 0.32, blue: 0.34))
                Link(destination: privacyPolicyURL) {
                    Text(L10n.t(.aiConsentPrivacyLink, lang: languageSettings.current))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(brand)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var primaryActions: some View {
        VStack(spacing: 14) {
            Button(action: handleSubmit) {
                HStack(spacing: 8) {
                    if authViewModel.isLoading {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                    } else {
                        Text(
                            isRegisterMode
                            ? L10n.raw("创建账户", "Create account", lang: languageSettings.current)
                            : L10n.raw("进入浮生寰语", "Enter", lang: languageSettings.current)
                        )
                        .font(.system(size: 17, weight: .bold))
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(
                            canSubmit
                            ? LinearGradient(colors: [brand, Color(red: 0.06, green: 0.55, blue: 0.48)], startPoint: .leading, endPoint: .trailing)
                            : LinearGradient(colors: [Color.gray.opacity(0.45), Color.gray.opacity(0.45)], startPoint: .leading, endPoint: .trailing)
                        )
                )
                .foregroundColor(.white)
                .shadow(color: canSubmit ? brand.opacity(0.28) : .clear, radius: 14, x: 0, y: 8)
            }
            .disabled(!canSubmit)

            if !isRegisterMode && WeChatBridge.isWeChatInstalled() {
                HStack(spacing: 12) {
                    Rectangle().fill(Color.black.opacity(0.08)).frame(height: 1)
                    Text(L10n.raw("或", "or", lang: languageSettings.current))
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Rectangle().fill(Color.black.opacity(0.08)).frame(height: 1)
                }

                Button {
                    authViewModel.startWeChatLogin(privacyAgreed: agreedToPrivacyPolicy)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "message.fill")
                        Text(L10n.raw("微信登录", "Continue with WeChat", lang: languageSettings.current))
                            .font(.system(size: 16, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .foregroundColor(Color(red: 0.05, green: 0.55, blue: 0.28))
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color(red: 0.05, green: 0.76, blue: 0.38).opacity(0.12))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Color(red: 0.05, green: 0.76, blue: 0.38).opacity(0.35), lineWidth: 1)
                    )
                }
                .disabled(authViewModel.isLoading || !agreedToPrivacyPolicy)
                .opacity((authViewModel.isLoading || !agreedToPrivacyPolicy) ? 0.55 : 1)
            }

            if !isRegisterMode {
                Button {
                    showForgotPassword = true
                } label: {
                    Text(L10n.raw("忘记密码？", "Forgot password?", lang: languageSettings.current))
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(Color(red: 0.28, green: 0.4, blue: 0.4))
                }
            }
        }
    }

    private var languageRow: some View {
        HStack {
            Label(
                L10n.raw("语言", "Language", lang: languageSettings.current),
                systemImage: "globe"
            )
            .font(.system(size: 14, weight: .medium))
            .foregroundColor(Color(red: 0.28, green: 0.38, blue: 0.38))

            Spacer()

            Picker("", selection: Binding(
                get: { languageSettings.current },
                set: { languageSettings.current = $0 }
            )) {
                ForEach(AppLanguage.allCases) { lang in
                    Text(lang.title(lang: languageSettings.current)).tag(lang)
                }
            }
            .pickerStyle(.menu)
            .tint(brand)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(red: 0.94, green: 0.97, blue: 0.96))
        )
    }

    private var switchModeRow: some View {
        Button {
            switchMode(toRegister: !isRegisterMode)
        } label: {
            HStack(spacing: 4) {
                Text(
                    isRegisterMode
                    ? L10n.raw("已有账户？", "Already have an account?", lang: languageSettings.current)
                    : L10n.raw("没有账户？", "No account?", lang: languageSettings.current)
                )
                .foregroundColor(.secondary)
                Text(
                    isRegisterMode
                    ? L10n.raw("去登录", "Log in", lang: languageSettings.current)
                    : L10n.raw("去注册", "Sign up", lang: languageSettings.current)
                )
                .foregroundColor(brand)
                .fontWeight(.semibold)
            }
            .font(.system(size: 14))
        }
        .buttonStyle(.plain)
        .padding(.top, 2)
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
            Text(message)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.caption)
        .foregroundColor(Color(red: 0.75, green: 0.18, blue: 0.18))
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.red.opacity(0.08))
        )
    }

    private func switchMode(toRegister: Bool) {
        withAnimation(.easeInOut(duration: 0.22)) {
            isRegisterMode = toRegister
            authViewModel.errorMessage = nil
            verificationCode = ""
            authViewModel.codeSent = false
            authViewModel.codeSentHint = nil
            authViewModel.codeCountdown = 0
        }
    }

    private func handleSubmit() {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        if !EmailValidator().isEmail(trimmedEmail) {
            authViewModel.errorMessage = L10n.raw("请输入有效的邮箱地址", "Please enter a valid email.", lang: languageSettings.current)
            return
        }
        if password.isEmpty {
            authViewModel.errorMessage = L10n.raw("密码不能为空", "Password cannot be empty.", lang: languageSettings.current)
            return
        }

        if isRegisterMode {
            let code = verificationCode.trimmingCharacters(in: .whitespacesAndNewlines)
            guard code.count == 6, code.allSatisfy({ $0.isNumber }) else {
                authViewModel.errorMessage = L10n.raw("请输入 6 位数字验证码", "Please enter the 6-digit code from your email.", lang: languageSettings.current)
                return
            }
            authViewModel.register(
                email: trimmedEmail,
                password: password,
                nickname: nickname.isEmpty ? nil : nickname,
                code: code
            )
        } else {
            authViewModel.login(email: trimmedEmail, password: password)
        }
    }
}

// MARK: - Shared Auth UI

struct AuthAtmosphereBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.90, green: 0.96, blue: 0.94),
                    Color(red: 0.84, green: 0.93, blue: 0.91),
                    Color(red: 0.78, green: 0.90, blue: 0.88)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            Circle()
                .fill(AppTheme.accentGreen.opacity(0.18))
                .frame(width: 280, height: 280)
                .blur(radius: 50)
                .offset(x: -130, y: -220)

            Circle()
                .fill(Color(red: 0.25, green: 0.55, blue: 0.58).opacity(0.14))
                .frame(width: 260, height: 260)
                .blur(radius: 45)
                .offset(x: 140, y: 280)
        }
    }
}

struct AuthInputField: View {
    let icon: String
    let placeholder: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default
    var focused: FocusState<AuthFocusField?>.Binding
    var field: AuthFocusField

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(AppTheme.accentGreen.opacity(0.85))
                .frame(width: 20)

            TextField(placeholder, text: $text)
                .keyboardType(keyboard)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused(focused, equals: field)
                .font(.system(size: 16))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 15)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(red: 0.96, green: 0.98, blue: 0.97))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(
                    focused.wrappedValue == field
                    ? AppTheme.accentGreen.opacity(0.55)
                    : Color.black.opacity(0.05),
                    lineWidth: 1
                )
        )
    }
}

struct AuthPasswordField: View {
    let placeholder: String
    @Binding var text: String
    @Binding var showPassword: Bool
    var focused: FocusState<AuthFocusField?>.Binding
    var field: AuthFocusField

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "lock")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(AppTheme.accentGreen.opacity(0.85))
                .frame(width: 20)

            Group {
                if showPassword {
                    TextField(placeholder, text: $text)
                } else {
                    SecureField(placeholder, text: $text)
                }
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .focused(focused, equals: field)
            .font(.system(size: 16))

            Button {
                showPassword.toggle()
            } label: {
                Image(systemName: showPassword ? "eye.slash" : "eye")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 15)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(red: 0.96, green: 0.98, blue: 0.97))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(
                    focused.wrappedValue == field
                    ? AppTheme.accentGreen.opacity(0.55)
                    : Color.black.opacity(0.05),
                    lineWidth: 1
                )
        )
    }
}

#Preview {
    LoginView()
        .environmentObject(AuthViewModel())
        .environmentObject(AppLanguageSettings())
}
