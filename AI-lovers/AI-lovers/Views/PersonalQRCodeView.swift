import SwiftUI

struct PersonalQRCodeView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @State private var isSaving = false
    @State private var saveAlertTitle = ""
    @State private var saveAlertMessage = ""
    @State private var showSaveAlert = false
    @State private var qrImage: UIImage?
    @State private var contentVisible = false

    private var themeColor: Color {
        Color(hex: authViewModel.currentUser?.theme_color ?? "#07C160")
    }

    private var userId: Int? {
        authViewModel.currentUser?.id
    }

    private var payload: String? {
        userId.map(UserQRCode.payload(for:))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                VStack(spacing: 16) {
                    avatarView
                    Text(authViewModel.currentUser?.displayName ?? L10n.userFallback)
                        .font(.title3.bold())
                    if let userId {
                        Text(L10n.raw("ID: \(userId)", "ID: \(userId)", lang: languageSettings.current))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.top, 12)
                .opacity(contentVisible ? 1 : 0)
                .offset(y: contentVisible ? 0 : 8)

                if let payload {
                    ZStack {
                        qrPlaceholder
                            .opacity(qrImage == nil ? 1 : 0)

                        if let qrImage {
                            Image(uiImage: qrImage)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 260, height: 260)
                                .padding(20)
                                .background(Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                                .shadow(color: Color.black.opacity(0.08), radius: 16, x: 0, y: 8)
                                .scaleEffect(contentVisible ? 1 : 0.92)
                                .opacity(contentVisible ? 1 : 0)
                        }
                    }
                    .frame(width: 300, height: 300)
                    .animation(.spring(response: 0.38, dampingFraction: 0.82), value: contentVisible)
                    .animation(.easeOut(duration: 0.2), value: qrImage != nil)

                    Text(L10n.raw("扫一扫上面的二维码，加我为好友", "Scan to add me as a friend", lang: languageSettings.current))
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                        .opacity(contentVisible ? 1 : 0)

                    ShareLink(
                        item: payload,
                        subject: Text(authViewModel.currentUser?.displayName ?? L10n.userFallback),
                        message: Text(L10n.raw("加我好友", "Add me on \(L10n.appName(lang: languageSettings.current))", lang: languageSettings.current))
                    ) {
                        Label(
                            L10n.raw("分享二维码链接", "Share link", lang: languageSettings.current),
                            systemImage: "square.and.arrow.up"
                        )
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(themeColor)
                        )
                    }
                    .padding(.horizontal, 24)
                    .opacity(contentVisible ? 1 : 0)

                    Button {
                        saveQRCodeToAlbum(payload: payload)
                    } label: {
                        HStack(spacing: 8) {
                            if isSaving {
                                ProgressView()
                                    .tint(themeColor)
                            } else {
                                Image(systemName: "square.and.arrow.down")
                            }
                            Text(L10n.raw("保存到相册", "Save to Photos", lang: languageSettings.current))
                        }
                        .font(.headline)
                        .foregroundColor(themeColor)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(themeColor, lineWidth: 1.5)
                        )
                    }
                    .disabled(isSaving || qrImage == nil)
                    .padding(.horizontal, 24)
                    .opacity(contentVisible ? 1 : 0)
                } else {
                    Text(L10n.raw("无法生成二维码", "Unable to generate QR code", lang: languageSettings.current))
                        .foregroundColor(.secondary)
                }
            }
            .padding(.bottom, 32)
            .animation(.easeOut(duration: 0.28), value: contentVisible)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(L10n.raw("我的二维码", "My QR Code", lang: languageSettings.current))
        .navigationBarTitleDisplayMode(.inline)
        .hidesMainTabBar()
        .task(id: userId) {
            await loadQRImage()
        }
        .alert(saveAlertTitle, isPresented: $showSaveAlert) {
            Button(L10n.t(.ok, lang: languageSettings.current)) {}
        } message: {
            Text(saveAlertMessage)
        }
    }

    private var qrPlaceholder: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(Color(.secondarySystemGroupedBackground))
            .frame(width: 300, height: 300)
            .overlay {
                VStack(spacing: 12) {
                    ProgressView()
                    Text(L10n.raw("生成中…", "Generating…", lang: languageSettings.current))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
    }

    @MainActor
    private func loadQRImage() async {
        contentVisible = false
        guard let userId else { return }

        if let cached = UserQRCode.image(for: userId, size: 260) {
            qrImage = cached
            contentVisible = true
            return
        }

        let generated = await Task.detached(priority: .userInitiated) {
            UserQRCode.image(for: userId, size: 260)
        }.value

        qrImage = generated
        contentVisible = generated != nil
    }

    private func saveQRCodeToAlbum(payload: String) {
        let nickname = authViewModel.currentUser?.displayName ?? L10n.userFallback
        let hint = L10n.raw("扫一扫上面的二维码，加我为好友", "Scan to add me as a friend", lang: languageSettings.current)
        guard let cardImage = UserQRCode.makeCardImage(nickname: nickname, payload: payload, hint: hint) else {
            saveAlertTitle = L10n.raw("保存失败", "Save Failed", lang: languageSettings.current)
            saveAlertMessage = L10n.raw("无法生成二维码图片", "Unable to generate QR image", lang: languageSettings.current)
            showSaveAlert = true
            return
        }

        isSaving = true
        Task {
            let result = await PhotoLibrarySaver.saveImage(cardImage)
            isSaving = false
            switch result {
            case .success:
                saveAlertTitle = L10n.raw("已保存", "Saved", lang: languageSettings.current)
                saveAlertMessage = L10n.raw("二维码已保存到相册", "QR code saved to Photos", lang: languageSettings.current)
            case .failure(let error):
                saveAlertTitle = L10n.raw("保存失败", "Save Failed", lang: languageSettings.current)
                saveAlertMessage = error.localizedDescription
            }
            showSaveAlert = true
        }
    }

    @ViewBuilder
    private var avatarView: some View {
        if let avatarUrl = authViewModel.currentUser?.avatar_url,
           !avatarUrl.isEmpty,
           let url = URL(string: avatarUrl) {
            SecureAsyncImage(url: url) { image in
                image.resizable().aspectRatio(contentMode: .fill)
            } placeholder: {
                ProgressView()
            }
            .frame(width: 72, height: 72)
            .clipShape(Circle())
        } else {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [themeColor, themeColor.opacity(0.75)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 72, height: 72)
                .overlay(
                    Text(authViewModel.currentUser?.displayName.prefix(1).uppercased() ?? "U")
                        .font(.title.bold())
                        .foregroundColor(.white)
                )
        }
    }
}
