import SwiftUI
import Combine

/// “我的”页里：我的朋友圈发表/我点赞/我评论/通知
struct MyMomentsHubView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @StateObject private var notificationsVM = NotificationsViewModel()

    private var themeColor: Color {
        Color(hex: authViewModel.currentUser?.theme_color ?? "#07C160")
    }

    var body: some View {
        List {
            Section {
                NavigationLink {
                    MomentsListView(
                        title: L10n.raw("我的发布", "My posts", lang: languageSettings.current),
                        source: .mine
                    )
                } label: {
                    Label(L10n.raw("我的发布", "My posts", lang: languageSettings.current), systemImage: "square.and.pencil")
                }

                NavigationLink {
                    MomentsListView(
                        title: L10n.raw("我点赞过", "My likes", lang: languageSettings.current),
                        source: .myLikes
                    )
                } label: {
                    Label(L10n.raw("我点赞过", "My likes", lang: languageSettings.current), systemImage: "heart")
                }

                NavigationLink {
                    MomentsListView(
                        title: L10n.raw("我评论过", "My comments", lang: languageSettings.current),
                        source: .myComments
                    )
                } label: {
                    Label(L10n.raw("我评论过", "My comments", lang: languageSettings.current), systemImage: "bubble.left")
                }
            }

            Section {
                NavigationLink {
                    NotificationsView()
                        .environmentObject(authViewModel)
                } label: {
                    HStack {
                        Label(L10n.raw("消息通知", "Notifications", lang: languageSettings.current), systemImage: "bell")
                        Spacer()
                        if notificationsVM.unreadCount > 0 {
                            Text("\(notificationsVM.unreadCount)")
                                .font(.caption)
                                .foregroundColor(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(themeColor)
                                .clipShape(Capsule())
                        }
                    }
                }
            }
        }
        .navigationTitle(L10n.raw("我的朋友圈", "My Moments", lang: languageSettings.current))
        .navigationBarTitleDisplayMode(.inline)
        .hidesMainTabBar()
        .onAppear {
            Task { await notificationsVM.refreshUnreadCount() }
        }
        .onReceive(SocketService.shared.$receivedNotification.compactMap { $0 }) { _ in
            Task { await notificationsVM.refreshUnreadCount() }
        }
    }
}

