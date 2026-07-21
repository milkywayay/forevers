import SwiftUI

struct ForgotPasswordView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @Environment(\.dismiss) var dismiss
    @State private var email = ""
    @State private var verificationCode = ""
    @State private var newPassword = ""
    @State private var confirmPassword = ""
    @State private var showPassword = false
    @State private var showConfirmPassword = false
    @State private var step: Step = .email
    @FocusState private var focused: Field?

    enum Step {
        case email
        case code
        case newPassword
    }

    private enum Field {
        case email, code, password, confirm
    }

    private let brand = AppTheme.accentGreen

    var body: some View {
        NavigationStack {
            ZStack {
                AuthAtmosphereBackground()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 24) {
                        header
                        stepIndicator

                        VStack(spacing: 16) {
                            stepForm

                            if let errorMessage = authViewModel.errorMessage {
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                    Text(errorMessage)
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

                            Button(action: handleNext) {
                                HStack {
                                    if authViewModel.isLoading {
                                        ProgressView()
                                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                    } else {
                                        Text(buttonText)
                                            .font(.system(size: 17, weight: .bold))
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                                .background(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(
                                            isFormValid
                                            ? LinearGradient(colors: [brand, Color(red: 0.06, green: 0.55, blue: 0.48)], startPoint: .leading, endPoint: .trailing)
                                            : LinearGradient(colors: [Color.gray.opacity(0.45), Color.gray.opacity(0.45)], startPoint: .leading, endPoint: .trailing)
                                        )
                                )
                                .foregroundColor(.white)
                            }
                            .disabled(authViewModel.isLoading || !isFormValid)

                            Button(action: { dismiss() }) {
                                Text(L10n.raw("返回登录", "Back to Login", lang: languageSettings.current))
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(Color(red: 0.28, green: 0.4, blue: 0.4))
                            }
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
                    .padding(.top, 24)
                }
            }
            .onAppear {
                authViewModel.errorMessage = nil
                authViewModel.resetPasswordCodeSent = false
                authViewModel.resetPasswordSuccess = false
            }
            .onChange(of: authViewModel.resetPasswordCodeSent) { sent in
                if sent && step == .email {
                    withAnimation { step = .code }
                }
            }
            .onChange(of: authViewModel.resetPasswordSuccess) { success in
                if success { dismiss() }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        if step == .email {
                            dismiss()
                        } else {
                            withAnimation {
                                step = step == .code ? .email : .code
                            }
                        }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(Color(red: 0.12, green: 0.28, blue: 0.28))
                    }
                }
            }
        }
    }

    private var header: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(brand.opacity(0.14))
                    .frame(width: 72, height: 72)
                Image(systemName: "lock.rotation")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundColor(brand)
            }

            Text(L10n.raw("忘记密码", "Forgot Password", lang: languageSettings.current))
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundColor(Color(red: 0.08, green: 0.18, blue: 0.20))

            Text(stepDescription)
                .font(.system(size: 14))
                .foregroundColor(Color(red: 0.28, green: 0.4, blue: 0.4))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
        }
    }

    private var stepIndicator: some View {
        HStack(spacing: 8) {
            stepDot(active: true)
            stepDot(active: step != .email)
            stepDot(active: step == .newPassword)
        }
    }

    private func stepDot(active: Bool) -> some View {
        Capsule()
            .fill(active ? brand : Color.black.opacity(0.12))
            .frame(width: active ? 28 : 10, height: 6)
            .animation(.easeInOut(duration: 0.2), value: step)
    }

    @ViewBuilder
    private var stepForm: some View {
        switch step {
        case .email:
            forgotField(
                icon: "envelope",
                placeholder: L10n.raw("请输入注册邮箱", "Enter your registered email", lang: languageSettings.current),
                text: $email,
                keyboard: .emailAddress,
                field: .email
            )

        case .code:
            VStack(alignment: .leading, spacing: 12) {
                Text(L10n.raw("验证码已发送至：", "Code sent to: ", lang: languageSettings.current) + email)
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)

                if let hint = authViewModel.codeSentHint {
                    Label(hint, systemImage: "envelope.badge")
                        .font(.caption)
                        .foregroundColor(Color(red: 0.28, green: 0.4, blue: 0.4))
                }

                HStack(spacing: 10) {
                    forgotField(
                        icon: "number",
                        placeholder: L10n.raw("验证码", "Verification code", lang: languageSettings.current),
                        text: $verificationCode,
                        keyboard: .numberPad,
                        field: .code
                    )

                    Button {
                        if EmailValidator().isEmail(email) {
                            authViewModel.sendResetPasswordCode(email: email)
                        }
                    } label: {
                        Text(
                            authViewModel.resetPasswordCodeCountdown > 0
                            ? L10n.raw("\(authViewModel.resetPasswordCodeCountdown)秒", "\(authViewModel.resetPasswordCodeCountdown)s", lang: languageSettings.current)
                            : L10n.raw("重新发送", "Resend", lang: languageSettings.current)
                        )
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .frame(minWidth: 92, minHeight: 52)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(
                                    (authViewModel.resetPasswordCodeCountdown > 0 || email.isEmpty)
                                    ? Color.gray.opacity(0.45)
                                    : brand
                                )
                        )
                    }
                    .disabled(authViewModel.resetPasswordCodeCountdown > 0 || email.isEmpty || authViewModel.isLoading)
                }

                #if DEBUG
                if let sentCode = authViewModel.resetPasswordSentCode {
                    Text(L10n.raw("验证码（开发环境）: ", "Code (debug): ", lang: languageSettings.current) + sentCode)
                        .font(.caption)
                        .foregroundColor(brand)
                }
                #endif
            }

        case .newPassword:
            VStack(spacing: 14) {
                forgotPasswordField(
                    placeholder: L10n.raw("新密码", "New password", lang: languageSettings.current),
                    text: $newPassword,
                    showPassword: $showPassword,
                    field: .password
                )
                forgotPasswordField(
                    placeholder: L10n.raw("确认新密码", "Confirm new password", lang: languageSettings.current),
                    text: $confirmPassword,
                    showPassword: $showConfirmPassword,
                    field: .confirm
                )
            }
        }
    }

    private func forgotField(
        icon: String,
        placeholder: String,
        text: Binding<String>,
        keyboard: UIKeyboardType,
        field: Field
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(brand.opacity(0.85))
                .frame(width: 20)
            TextField(placeholder, text: text)
                .keyboardType(keyboard)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focused, equals: field)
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
                .stroke(focused == field ? brand.opacity(0.55) : Color.black.opacity(0.05), lineWidth: 1)
        )
    }

    private func forgotPasswordField(
        placeholder: String,
        text: Binding<String>,
        showPassword: Binding<Bool>,
        field: Field
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "lock")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(brand.opacity(0.85))
                .frame(width: 20)
            Group {
                if showPassword.wrappedValue {
                    TextField(placeholder, text: text)
                } else {
                    SecureField(placeholder, text: text)
                }
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .focused($focused, equals: field)
            .font(.system(size: 16))

            Button {
                showPassword.wrappedValue.toggle()
            } label: {
                Image(systemName: showPassword.wrappedValue ? "eye.slash" : "eye")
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
                .stroke(focused == field ? brand.opacity(0.55) : Color.black.opacity(0.05), lineWidth: 1)
        )
    }

    private var stepDescription: String {
        switch step {
        case .email:
            return L10n.raw("输入注册邮箱，我们会发送验证码", "Enter your registered email and we'll send a code", lang: languageSettings.current)
        case .code:
            return L10n.raw("请输入邮箱里收到的验证码", "Enter the verification code from your email", lang: languageSettings.current)
        case .newPassword:
            return L10n.raw("设置一个新密码并确认", "Set and confirm a new password", lang: languageSettings.current)
        }
    }

    private var buttonText: String {
        switch step {
        case .email:
            return L10n.raw("发送验证码", "Send code", lang: languageSettings.current)
        case .code:
            return L10n.raw("下一步", "Next", lang: languageSettings.current)
        case .newPassword:
            return L10n.raw("完成重置", "Reset password", lang: languageSettings.current)
        }
    }

    private var isFormValid: Bool {
        switch step {
        case .email:
            return !email.isEmpty && EmailValidator().isEmail(email)
        case .code:
            return verificationCode.count == 6
        case .newPassword:
            return newPassword.count >= 6 && newPassword == confirmPassword
        }
    }

    private func handleNext() {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)

        switch step {
        case .email:
            if EmailValidator().isEmail(trimmedEmail) {
                authViewModel.resetPasswordCodeSent = false
                authViewModel.sendResetPasswordCode(email: trimmedEmail)
            } else {
                authViewModel.errorMessage = L10n.raw("请输入有效的邮箱地址", "Please enter a valid email address", lang: languageSettings.current)
            }

        case .code:
            if verificationCode.count == 6 {
                withAnimation { step = .newPassword }
            } else {
                authViewModel.errorMessage = L10n.raw("请输入6位验证码", "Please enter the 6-digit code", lang: languageSettings.current)
            }

        case .newPassword:
            if newPassword.count < 6 {
                authViewModel.errorMessage = L10n.raw("密码长度至少6位", "Password must be at least 6 characters", lang: languageSettings.current)
                return
            }
            if newPassword != confirmPassword {
                authViewModel.errorMessage = L10n.raw("两次输入的密码不一致", "The two passwords do not match", lang: languageSettings.current)
                return
            }
            authViewModel.resetPassword(
                email: trimmedEmail,
                code: verificationCode,
                newPassword: newPassword
            )
        }
    }
}

#Preview {
    ForgotPasswordView()
        .environmentObject(AuthViewModel())
        .environmentObject(AppLanguageSettings())
}
