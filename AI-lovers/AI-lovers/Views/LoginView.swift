import SwiftUI

// 简单的邮箱验证器
private func validator() -> EmailValidator {
    return EmailValidator()
}

struct EmailValidator {
    func isEmail(_ email: String) -> Bool {
        let emailRegex = "[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,64}"
        let emailPredicate = NSPredicate(format:"SELF MATCHES %@", emailRegex)
        return emailPredicate.evaluate(with: email)
    }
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
    
    private let privacyPolicyURL = URL(string: "https://message.cosmicps.com/privacy.html")!
    
    var body: some View {
        ZStack {
            // 高端渐变背景：沉稳青绿到深灰蓝
            LinearGradient(
                gradient: Gradient(colors: [
                    Color(red: 0.06, green: 0.12, blue: 0.18),
                    Color(red: 0.10, green: 0.18, blue: 0.24),
                    Color(red: 0.08, green: 0.14, blue: 0.22)
                ]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()
            
            // 柔和光晕
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0.12, green: 0.45, blue: 0.52).opacity(0.25),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 0,
                        endRadius: 220
                    )
                )
                .frame(width: 440, height: 440)
                .offset(x: -120, y: -180)
                .blur(radius: 60)
            
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0.08, green: 0.35, blue: 0.45).opacity(0.2),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 0,
                        endRadius: 180
                    )
                )
                .frame(width: 360, height: 360)
                .offset(x: 140, y: 320)
                .blur(radius: 50)
            
            ScrollView {
                VStack(spacing: AppTheme.spacingXL) {
                    // Logo / 标题
                    VStack(spacing: 20) {
                        ZStack {
                            Circle()
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            Color(red: 0.08, green: 0.55, blue: 0.52),
                                            Color(red: 0.06, green: 0.42, blue: 0.48)
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 88, height: 88)
                                .shadow(color: Color(red: 0.05, green: 0.5, blue: 0.48).opacity(0.4), radius: 16, x: 0, y: 8)
                            
                            Image(systemName: "heart.fill")
                                .font(.system(size: 42, weight: .medium))
                                .foregroundColor(.white)
                        }
                        
                        VStack(spacing: 6) {
                            Text(L10n.appName(lang: languageSettings.current))
                                .font(AppTheme.Typography.largeTitle)
                                .foregroundColor(.white)
                                .tracking(1.2)
                            
                            Text(isRegisterMode
                                 ? L10n.raw("创建新账户", "Create account", lang: languageSettings.current)
                                 : L10n.raw("欢迎回来", "Welcome back", lang: languageSettings.current))
                                .font(AppTheme.Typography.subheadline)
                                .foregroundColor(.white.opacity(0.72))
                        }
                    }
                    .padding(.top, 52)
                    
                    // 表单卡片（毛玻璃感）
                    VStack(spacing: AppTheme.spacingL) {
                        VStack(spacing: AppTheme.spacingS) {
                            // 邮箱输入
                            CustomTextField(
                                placeholder: L10n.raw("邮箱", "Email", lang: languageSettings.current),
                                text: $email,
                                icon: "envelope.fill"
                            )
                            .keyboardType(.emailAddress)
                            .autocapitalization(.none)
                            
                            // 昵称输入（仅注册时显示）
                            if isRegisterMode {
                                CustomTextField(
                                    placeholder: L10n.raw("昵称（可选）", "Nickname (optional)", lang: languageSettings.current),
                                    text: $nickname,
                                    icon: "person.fill"
                                )
                            }
                            
                            // 密码输入
                            HStack {
                                Image(systemName: "lock.fill")
                                    .foregroundColor(.gray)
                                    .frame(width: 20)
                                
                                if showPassword {
                                    TextField(L10n.raw("密码", "Password", lang: languageSettings.current), text: $password)
                                        .textFieldStyle(PlainTextFieldStyle())
                                        .foregroundColor(.primary)
                                } else {
                                    SecureField(L10n.raw("密码", "Password", lang: languageSettings.current), text: $password)
                                        .textFieldStyle(PlainTextFieldStyle())
                                        .foregroundColor(.primary)
                                }
                                
                                Button(action: { showPassword.toggle() }) {
                                    Image(systemName: showPassword ? "eye.slash.fill" : "eye.fill")
                                        .foregroundColor(.gray)
                                }
                            }
                            .padding(.horizontal, AppTheme.padding)
                            .padding(.vertical, 14)
                            .background(Color(.systemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius, style: .continuous))
                            .shadow(color: Color.black.opacity(0.06), radius: 8, x: 0, y: 4)
                            
                            // 验证码输入（仅注册时显示）
                            if isRegisterMode {
                                HStack(spacing: 12) {
                                    CustomTextField(
                                        placeholder: L10n.raw("验证码", "Code", lang: languageSettings.current),
                                        text: $verificationCode,
                                        icon: "key.fill"
                                    )
                                    .keyboardType(.numberPad)
                                    
                                    Button(action: {
                                        if !email.isEmpty && EmailValidator().isEmail(email) {
                                            authViewModel.sendVerificationCode(email: email)
                                        }
                                    }) {
                                        Text(authViewModel.codeCountdown > 0
                                             ? "\(authViewModel.codeCountdown)s"
                                             : L10n.raw("发送验证码", "Send", lang: languageSettings.current))
                                            .font(.system(size: 14, weight: .bold))
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 16)
                                            .padding(.vertical, 12)
                                            .frame(minWidth: 100)
                                            .background(
                                                (authViewModel.codeCountdown > 0 || email.isEmpty) ?
                                                Color.gray.opacity(0.5) : AppTheme.accentGreen
                                            )
                                            .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius, style: .continuous))
                                    }
                                    .disabled(authViewModel.codeCountdown > 0 || email.isEmpty || authViewModel.isLoading)
                                }
                                
                                // 开发环境显示验证码
                                #if DEBUG
                                if let sentCode = authViewModel.sentCode {
                                    Text("验证码（开发环境）: \(sentCode)")
                                        .font(.caption)
                                        .foregroundColor(.green)
                                }
                                #endif

                                if let hint = authViewModel.codeSentHint {
                                    HStack(alignment: .top, spacing: 6) {
                                        Image(systemName: "envelope.badge")
                                        Text(hint)
                                    }
                                    .font(.caption)
                                    .foregroundColor(.white.opacity(0.85))
                                    .padding(.horizontal, 4)
                                }
                            }
                        }
                        
                        // 错误提示
                        if let errorMessage = authViewModel.errorMessage {
                            HStack {
                                Image(systemName: "exclamationmark.circle.fill")
                                Text(errorMessage)
                            }
                            .font(.caption)
                            .foregroundColor(.red)
                            .padding(.horizontal)
                        }
                        
                        // 隐私政策同意（登录/注册前必选）
                        HStack(alignment: .top, spacing: 10) {
                            Button(action: { agreedToPrivacyPolicy.toggle() }) {
                                Image(systemName: agreedToPrivacyPolicy ? "checkmark.square.fill" : "square")
                                    .font(.system(size: 22))
                                    .foregroundColor(agreedToPrivacyPolicy ? AppTheme.accentGreen : .white.opacity(0.7))
                            }
                            .buttonStyle(.plain)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(L10n.t(.privacyAgreeLabel, lang: languageSettings.current))
                                    .font(.system(size: 14))
                                    .foregroundColor(.white.opacity(0.9))
                                Link(destination: privacyPolicyURL) {
                                    HStack(spacing: 4) {
                                        Image(systemName: "hand.raised.square")
                                            .font(.system(size: 12))
                                        Text(L10n.t(.aiConsentPrivacyLink, lang: languageSettings.current))
                                            .font(.system(size: 14))
                                    }
                                }
                                .tint(AppTheme.accentGreen)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 4)
                        
                        VStack(spacing: 16) {
                            // 登录/注册按钮
                            Button(action: handleSubmit) {
                                HStack {
                                    if authViewModel.isLoading {
                                        ProgressView()
                                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                    } else {
                                        Text(isRegisterMode
                                             ? L10n.raw("注册", "Sign up", lang: languageSettings.current)
                                             : L10n.raw("登录", "Log in", lang: languageSettings.current))
                                            .font(.system(size: 18, weight: .bold))
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                                .background(
                                    RoundedRectangle(cornerRadius: AppTheme.cornerRadiusL, style: .continuous)
                                        .fill(AppTheme.gradientAccent)
                                )
                                .foregroundColor(.white)
                                .shadow(color: AppTheme.accentGreen.opacity(0.35), radius: 12, x: 0, y: 6)
                            }
                            .disabled(authViewModel.isLoading || !agreedToPrivacyPolicy || email.isEmpty || password.isEmpty || (isRegisterMode && !authViewModel.codeSent))
                            .opacity((authViewModel.isLoading || !agreedToPrivacyPolicy || email.isEmpty || password.isEmpty || (isRegisterMode && !authViewModel.codeSent)) ? 0.6 : 1.0)
                            
                            // 忘记密码（仅登录模式显示）
                            if !isRegisterMode {
                                Button(action: {
                                    showForgotPassword = true
                                }) {
                                    Text(L10n.raw("忘记密码？", "Forgot password?", lang: languageSettings.current))
                                        .font(.system(size: 14))
                                        .foregroundColor(.white.opacity(0.7))
                                }
                            }
                        }
                        
                        // 语言选择
                        HStack {
                            Image(systemName: "globe")
                                .foregroundColor(.white.opacity(0.8))
                            Text(L10n.raw("语言", "Language", lang: languageSettings.current))
                                .font(.system(size: 14))
                                .foregroundColor(.white.opacity(0.8))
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
                            .tint(.white)
                        }
                        .padding(.horizontal, AppTheme.padding)
                        .padding(.vertical, 14)
                        .background(Color.white.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius, style: .continuous))
                        
                        // 切换登录/注册
                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.25)) {
                                isRegisterMode.toggle()
                                authViewModel.errorMessage = nil
                                verificationCode = ""
                                authViewModel.codeSent = false
                                authViewModel.codeSentHint = nil
                                authViewModel.codeCountdown = 0
                            }
                        }) {
                            HStack {
                                Text(isRegisterMode
                                     ? L10n.raw("已有账户？", "Already have an account?", lang: languageSettings.current)
                                     : L10n.raw("没有账户？", "No account?", lang: languageSettings.current))
                                    .foregroundColor(.white.opacity(0.68))
                                
                                Text(isRegisterMode
                                     ? L10n.raw("登录", "Log in", lang: languageSettings.current)
                                     : L10n.raw("注册", "Sign up", lang: languageSettings.current))
                                    .foregroundColor(AppTheme.accentGreen)
                                    .fontWeight(.semibold)
                            }
                            .font(AppTheme.Typography.callout)
                        }
                        .padding(.top, 4)
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, AppTheme.spacingXL)
                    .background(
                        RoundedRectangle(cornerRadius: AppTheme.cornerRadiusXL, style: .continuous)
                            .fill(.ultraThinMaterial)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: AppTheme.cornerRadiusXL, style: .continuous)
                            .stroke(Color.white.opacity(0.08), lineWidth: 1)
                    )
                    .padding(.horizontal, 20)
                }
                .padding(.bottom, 40)
            }
            .sheet(isPresented: $showForgotPassword) {
                ForgotPasswordView()
                    .environmentObject(authViewModel)
                    .environmentObject(languageSettings)
            }
        }
    }
    
    private func handleSubmit() {
        // 验证邮箱格式
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        if !EmailValidator().isEmail(trimmedEmail) {
            authViewModel.errorMessage = L10n.raw("请输入有效的邮箱地址", "Please enter a valid email.", lang: languageSettings.current)
            return
        }
        
        // 验证密码不为空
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

struct CustomTextField: View {
    let placeholder: String
    @Binding var text: String
    let icon: String
    
    var body: some View {
        HStack {
            Image(systemName: icon)
                .foregroundColor(.gray)
                .frame(width: 20)
            
            TextField(placeholder, text: $text)
                .textFieldStyle(PlainTextFieldStyle())
                .foregroundColor(.primary) // 确保文字颜色可见
                .font(.body) // 设置字体大小
        }
        .padding(.horizontal, AppTheme.padding)
        .padding(.vertical, 14)
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.cornerRadius, style: .continuous))
        .shadow(color: Color.black.opacity(0.06), radius: 8, x: 0, y: 4)
    }
}

#Preview {
    LoginView()
        .environmentObject(AuthViewModel())
        .environmentObject(AppLanguageSettings())
}
