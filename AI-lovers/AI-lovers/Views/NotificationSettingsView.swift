import SwiftUI
import UserNotifications
import Combine

struct NotificationSettingsView: View {
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @State private var settings: NotificationSettings
    @State private var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @State private var showPermissionAlert = false
    @State private var selectedRingtone: CallRingtoneOption = CallRingtonePlayer.shared.selectedRingtone
    
    init() {
        _settings = State(initialValue: NotificationService.shared.getSettings())
    }
    
    var body: some View {
        List {
            // 权限状态
            Section {
                HStack {
                    Label(L10n.raw("通知权限", "Notification Permission", lang: languageSettings.current), systemImage: "bell.badge")
                    Spacer()
                    Text(statusText)
                        .font(.caption)
                        .foregroundColor(statusColor)
                }
                
                if authorizationStatus != .authorized {
                    Button(action: {
                        Task {
                            let granted = await NotificationService.shared.requestAuthorization()
                            if !granted {
                                showPermissionAlert = true
                            }
                            await updateAuthorizationStatus()
                        }
                    }) {
                        HStack {
                            Spacer()
                            Text(L10n.raw("开启通知权限", "Enable Notifications", lang: languageSettings.current))
                                .font(.headline)
                            Spacer()
                        }
                    }
                }
            } header: {
                Text(L10n.raw("权限设置", "Permission", lang: languageSettings.current))
            } footer: {
                if authorizationStatus != .authorized {
                    Text(L10n.raw("开启通知权限后，您将收到新消息、朋友圈互动等提醒", "After enabling notifications, you'll receive alerts for new messages, moment interactions and more.", lang: languageSettings.current))
                }
            }
            
            // 通知类型设置
            if authorizationStatus == .authorized {
                Section {
                    Toggle(isOn: $settings.messageNotifications) {
                        Label {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(L10n.raw("消息通知", "Message Notifications", lang: languageSettings.current))
                                    .font(.body)
                                Text(L10n.raw("接收新消息提醒", "Receive alerts for new messages", lang: languageSettings.current))
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        } icon: {
                            Image(systemName: "message.fill")
                                .foregroundColor(.blue)
                        }
                    }
                    .onChange(of: settings.messageNotifications) { _ in
                        saveSettings()
                    }
                    
                    Toggle(isOn: $settings.momentNotifications) {
                        Label {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(L10n.raw("朋友圈通知", "Moment Notifications", lang: languageSettings.current))
                                    .font(.body)
                                Text(L10n.raw("接收点赞、评论提醒", "Receive likes and comments alerts", lang: languageSettings.current))
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        } icon: {
                            Image(systemName: "heart.fill")
                                .foregroundColor(.red)
                        }
                    }
                    .onChange(of: settings.momentNotifications) { _ in
                        saveSettings()
                    }
                    
                    Toggle(isOn: $settings.friendRequestNotifications) {
                        Label {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(L10n.raw("好友请求通知", "Friend Request Notifications", lang: languageSettings.current))
                                    .font(.body)
                                Text(L10n.raw("接收好友请求提醒", "Receive friend request alerts", lang: languageSettings.current))
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        } icon: {
                            Image(systemName: "person.badge.plus.fill")
                                .foregroundColor(.green)
                        }
                    }
                    .onChange(of: settings.friendRequestNotifications) { _ in
                        saveSettings()
                    }
                } header: {
                    Text(L10n.raw("通知类型", "Notification Types", lang: languageSettings.current))
                }
                
                Section {
                    Toggle(isOn: $settings.soundEnabled) {
                        Label(L10n.raw("声音", "Sound", lang: languageSettings.current), systemImage: "speaker.wave.2.fill")
                    }
                    .onChange(of: settings.soundEnabled) { _ in
                        saveSettings()
                    }
                    
                    Toggle(isOn: $settings.badgeEnabled) {
                        Label(L10n.raw("角标", "Badge", lang: languageSettings.current), systemImage: "app.badge.fill")
                    }
                    .onChange(of: settings.badgeEnabled) { _ in
                        saveSettings()
                        if !settings.badgeEnabled {
                            NotificationService.shared.clearBadge()
                        }
                    }
                } header: {
                    Text(L10n.raw("通知样式", "Notification Style", lang: languageSettings.current))
                }
            }

            Section {
                ForEach(CallRingtoneOption.allCases) { option in
                    Button {
                        selectedRingtone = option
                        CallRingtonePlayer.shared.selectedRingtone = option
                        CallRingtonePlayer.shared.preview(option)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(option.title(langIsEnglish: L10n.effectiveLanguage(from: languageSettings.current) == .en))
                                    .foregroundColor(.primary)
                                Text(L10n.raw("来电持续循环播放", "Loops while ringing", lang: languageSettings.current))
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            if selectedRingtone == option {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(.green)
                            } else {
                                Image(systemName: "play.circle")
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }
            } header: {
                Text(L10n.raw("通话铃声", "Call Ringtone", lang: languageSettings.current))
            } footer: {
                Text(L10n.raw("来电时将持续响铃并震动，直到接听或挂断。点选可试听。", "Incoming calls ring and vibrate until answered or declined. Tap to preview.", lang: languageSettings.current))
            }
        }
        .navigationTitle(L10n.raw("通知设置", "Notification Settings", lang: languageSettings.current))
        .navigationBarTitleDisplayMode(.inline)
        .hidesMainTabBar()
        .task {
            await updateAuthorizationStatus()
        }
        .onDisappear {
            CallRingtonePlayer.shared.stop()
        }
        .alert(L10n.raw("无法打开设置", "Cannot Open Settings", lang: languageSettings.current), isPresented: $showPermissionAlert) {
            Button(L10n.raw("前往系统设置", "Open System Settings", lang: languageSettings.current)) {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button(L10n.raw("取消", "Cancel", lang: languageSettings.current), role: .cancel) {}
        } message: {
            Text(L10n.raw("请在系统设置中开启通知权限", "Please enable notification permission in System Settings.", lang: languageSettings.current))
        }
    }
    
    private var statusText: String {
        switch authorizationStatus {
        case .authorized:
            return L10n.raw("已开启", "Enabled", lang: languageSettings.current)
        case .denied:
            return L10n.raw("已拒绝", "Denied", lang: languageSettings.current)
        case .notDetermined:
            return L10n.raw("未设置", "Not Set", lang: languageSettings.current)
        case .provisional:
            return L10n.raw("临时授权", "Provisional", lang: languageSettings.current)
        case .ephemeral:
            return L10n.raw("临时", "Ephemeral", lang: languageSettings.current)
        @unknown default:
            return L10n.raw("未知", "Unknown", lang: languageSettings.current)
        }
    }
    
    private var statusColor: Color {
        switch authorizationStatus {
        case .authorized:
            return .green
        case .denied:
            return .red
        default:
            return .orange
        }
    }
    
    private func updateAuthorizationStatus() async {
        authorizationStatus = await NotificationService.shared.checkAuthorizationStatus()
    }
    
    private func saveSettings() {
        NotificationService.shared.updateSettings(settings)
    }
}

#Preview {
    NavigationView {
        NotificationSettingsView()
    }
    .environmentObject(AppLanguageSettings())
}
