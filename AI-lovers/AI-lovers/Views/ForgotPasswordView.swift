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
    
    enum Step {
        case email
        case code
        case newPassword
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                // 渐变背景
                LinearGradient(
                    gradient: Gradient(colors: [
                        Color(red: 0.2, green: 0.1, blue: 0.3),
                        Color(red: 0.3, green: 0.2, blue: 0.4)
                    ]),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
                
                ScrollView {
                    VStack(spacing: 30) {
                        // 标题
                        VStack(spacing: 10) {
                            Image(systemName: "lock.rotation")
                                .font(.system(size: 60))
                                .foregroundColor(.white)
                            
                            Text(L10n.raw("忘记密码", "Forgot Password", lang: languageSettings.current))
                                .font(.system(size: 32, weight: .bold))
                                .foregroundColor(.white)
                            
                            Text(stepDescription)
                                .font(.subheadline)
                                .foregroundColor(.white.opacity(0.8))
                                .multilineTextAlignment(.center)
                        }
                        .padding(.top, 60)
                        
                        // 表单
                        VStack(spacing: 20) {
                            if step == .email {
                                // 步骤1：输入邮箱
                                CustomTextField(
                                    placeholder: L10n.raw("请输入注册邮箱", "Enter your registered email", lang: languageSettings.current),
                                    text: $email,
                                    icon: "envelope.fill"
                                )
                                .keyboardType(.emailAddress)
                                .autocapitalization(.none)
                                
                            } else if step == .code {
                                // 步骤2：输入验证码
                                VStack(spacing: 15) {
                                    Text(L10n.raw("验证码已发送至：", "Code sent to: ", lang: languageSettings.current) + email)
                                        .font(.subheadline)
                                        .foregroundColor(.white.opacity(0.9))

                                    if let hint = authViewModel.codeSentHint {
                                        HStack(alignment: .top, spacing: 6) {
                                            Image(systemName: "envelope.badge")
                                            Text(hint)
                                        }
                                        .font(.caption)
                                        .foregroundColor(.white.opacity(0.8))
                                    }
                                    
                                    HStack(spacing: 10) {
                                        CustomTextField(
                                            placeholder: L10n.raw("验证码", "Verification code", lang: languageSettings.current),
                                            text: $verificationCode,
                                            icon: "key.fill"
                                        )
                                        .keyboardType(.numberPad)
                                        
                                        Button(action: {
                                            if !email.isEmpty && EmailValidator().isEmail(email) {
                                                authViewModel.sendResetPasswordCode(email: email)
                                            }
                                        }) {
                                            Text(authViewModel.resetPasswordCodeCountdown > 0 ? L10n.raw("\(authViewModel.resetPasswordCodeCountdown)秒", "\(authViewModel.resetPasswordCodeCountdown)s", lang: languageSettings.current) : L10n.raw("重新发送", "Resend", lang: languageSettings.current))
                                                .font(.subheadline)
                                                .foregroundColor(.white)
                                                .padding(.horizontal, 16)
                                                .padding(.vertical, 12)
                                                .background(
                                                    (authViewModel.resetPasswordCodeCountdown > 0 || email.isEmpty) ?
                                                    Color.gray : Color.blue
                                                )
                                                .cornerRadius(8)
                                        }
                                        .disabled(authViewModel.resetPasswordCodeCountdown > 0 || email.isEmpty || authViewModel.isLoading)
                                    }
                                    
                                    // 开发环境显示验证码
                                    #if DEBUG
                                    if let sentCode = authViewModel.resetPasswordSentCode {
                                        Text(L10n.raw("验证码（开发环境）: ", "Code (debug): ", lang: languageSettings.current) + sentCode)
                                            .font(.caption)
                                            .foregroundColor(.green)
                                    }
                                    #endif
                                }
                                
                            } else if step == .newPassword {
                                // 步骤3：设置新密码
                                VStack(spacing: 15) {
                                    // 新密码
                                    HStack {
                                        Image(systemName: "lock.fill")
                                            .foregroundColor(.gray)
                                            .frame(width: 20)
                                        
                                        if showPassword {
                                            TextField(L10n.raw("新密码", "New password", lang: languageSettings.current), text: $newPassword)
                                                .textFieldStyle(PlainTextFieldStyle())
                                                .foregroundColor(.primary)
                                                .font(.body)
                                        } else {
                                            SecureField(L10n.raw("新密码", "New password", lang: languageSettings.current), text: $newPassword)
                                                .textFieldStyle(PlainTextFieldStyle())
                                                .foregroundColor(.primary)
                                                .font(.body)
                                        }
                                        
                                        Button(action: { showPassword.toggle() }) {
                                            Image(systemName: showPassword ? "eye.slash.fill" : "eye.fill")
                                                .foregroundColor(.gray)
                                        }
                                    }
                                    .padding()
                                    .background(Color(.systemBackground))
                                    .cornerRadius(12)
                                    .shadow(color: Color.black.opacity(0.1), radius: 5, x: 0, y: 2)
                                    
                                    // 确认密码
                                    HStack {
                                        Image(systemName: "lock.fill")
                                            .foregroundColor(.gray)
                                            .frame(width: 20)
                                        
                                        if showConfirmPassword {
                                            TextField(L10n.raw("确认新密码", "Confirm new password", lang: languageSettings.current), text: $confirmPassword)
                                                .textFieldStyle(PlainTextFieldStyle())
                                                .foregroundColor(.primary)
                                                .font(.body)
                                        } else {
                                            SecureField(L10n.raw("确认新密码", "Confirm new password", lang: languageSettings.current), text: $confirmPassword)
                                                .textFieldStyle(PlainTextFieldStyle())
                                                .foregroundColor(.primary)
                                                .font(.body)
                                        }
                                        
                                        Button(action: { showConfirmPassword.toggle() }) {
                                            Image(systemName: showConfirmPassword ? "eye.slash.fill" : "eye.fill")
                                                .foregroundColor(.gray)
                                        }
                                    }
                                    .padding()
                                    .background(Color(.systemBackground))
                                    .cornerRadius(12)
                                    .shadow(color: Color.black.opacity(0.1), radius: 5, x: 0, y: 2)
                                }
                            }
                            
                            // 错误提示
                            if let errorMessage = authViewModel.errorMessage {
                                Text(errorMessage)
                                    .font(.caption)
                                    .foregroundColor(.red)
                                    .padding(.horizontal)
                            }
                            
                            // 下一步/完成按钮
                            Button(action: handleNext) {
                                HStack {
                                    if authViewModel.isLoading {
                                        ProgressView()
                                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                    } else {
                                        Text(buttonText)
                                            .font(.headline)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(
                                    LinearGradient(
                                        gradient: Gradient(colors: [
                                            Color(red: 0.6, green: 0.4, blue: 0.8),
                                            Color(red: 0.5, green: 0.3, blue: 0.7)
                                        ]),
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .foregroundColor(.white)
                                .cornerRadius(12)
                                .shadow(color: Color.black.opacity(0.2), radius: 8, x: 0, y: 4)
                            }
                            .disabled(authViewModel.isLoading || !isFormValid)
                            .opacity((authViewModel.isLoading || !isFormValid) ? 0.6 : 1.0)
                            
                            // 返回登录
                            Button(action: { dismiss() }) {
                                Text(L10n.raw("返回登录", "Back to Login", lang: languageSettings.current))
                                    .font(.subheadline)
                                    .foregroundColor(.white.opacity(0.8))
                            }
                        }
                        .padding(.horizontal, 30)
                        .padding(.top, 40)
                    }
                }
            }
            .onAppear {
                authViewModel.errorMessage = nil
                authViewModel.resetPasswordCodeSent = false
                authViewModel.resetPasswordSuccess = false
            }
            .onChange(of: authViewModel.resetPasswordCodeSent) { sent in
                // 仅当验证码确实发送成功后，才进入验证码步骤
                if sent && step == .email {
                    withAnimation { step = .code }
                }
            }
            .onChange(of: authViewModel.resetPasswordSuccess) { success in
                // 重置成功后再关闭页面，而非固定延时盲目关闭
                if success { dismiss() }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: {
                        if step == .email {
                            dismiss()
                        } else {
                            withAnimation {
                                step = step == .code ? .email : .code
                            }
                        }
                    }) {
                        Image(systemName: "chevron.left")
                            .foregroundColor(.white)
                    }
                }
            }
        }
    }
    
    private var stepDescription: String {
        switch step {
        case .email:
            return L10n.raw("请输入您的注册邮箱，我们将发送验证码", "Enter your registered email and we'll send a verification code", lang: languageSettings.current)
        case .code:
            return L10n.raw("请输入收到的验证码", "Enter the verification code you received", lang: languageSettings.current)
        case .newPassword:
            return L10n.raw("请设置新密码", "Set a new password", lang: languageSettings.current)
        }
    }
    
    private var buttonText: String {
        switch step {
        case .email:
            return L10n.raw("发送验证码", "Send code", lang: languageSettings.current)
        case .code:
            return L10n.raw("下一步", "Next", lang: languageSettings.current)
        case .newPassword:
            return L10n.raw("完成", "Done", lang: languageSettings.current)
        }
    }
    
    private var isFormValid: Bool {
        switch step {
        case .email:
            return !email.isEmpty && EmailValidator().isEmail(email)
        case .code:
            return !verificationCode.isEmpty && verificationCode.count == 6
        case .newPassword:
            return !newPassword.isEmpty && newPassword.count >= 6 && newPassword == confirmPassword
        }
    }
    
    private func handleNext() {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        
        switch step {
        case .email:
            if EmailValidator().isEmail(trimmedEmail) {
                // 先重置标志，待发码成功后由 onChange 推进到验证码步骤（避免未发送成功就跳步）
                authViewModel.resetPasswordCodeSent = false
                authViewModel.sendResetPasswordCode(email: trimmedEmail)
            } else {
                authViewModel.errorMessage = L10n.raw("请输入有效的邮箱地址", "Please enter a valid email address", lang: languageSettings.current)
            }
            
        case .code:
            if verificationCode.count == 6 {
                withAnimation {
                    step = .newPassword
                }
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
            // 重置成功后由 onChange(resetPasswordSuccess) 关闭页面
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
