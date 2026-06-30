import SwiftUI

struct MomentLikesView: View {
    let momentId: Int
    @ObservedObject var viewModel: MomentsViewModel
    @Environment(\.dismiss) var dismiss
    @Environment(\.colorScheme) var colorScheme
    @EnvironmentObject var authViewModel: AuthViewModel
    @EnvironmentObject var languageSettings: AppLanguageSettings

    private var themeColor: Color {
        Color(hex: authViewModel.currentUser?.theme_color ?? "#07C160")
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                if viewModel.isLoadingLikes(for: momentId) {
                    ProgressView(L10n.raw("加载点赞列表中...", "Loading likes…", lang: languageSettings.current))
                        .padding()
                } else if viewModel.likes(for: momentId).isEmpty {
                    VStack(spacing: 20) {
                        Image(systemName: "heart.slash")
                            .font(.system(size: 50))
                            .foregroundColor(.gray)
                        Text(L10n.raw("暂无点赞", "No likes yet", lang: languageSettings.current))
                            .font(.headline)
                            .foregroundColor(.gray)
                    }
                    .padding(.top, 50)
                } else {
                    List {
                        ForEach(viewModel.likes(for: momentId)) { like in
                            HStack(spacing: 12) {
                                SecureAsyncImage(url: URL(string: like.avatar_url ?? "")) { image in
                                    image.resizable()
                                        .aspectRatio(contentMode: .fill)
                                } placeholder: {
                                    Image(systemName: "person.circle.fill")
                                        .foregroundColor(.gray)
                                }
                                .frame(width: 40, height: 40)
                                .clipShape(Circle())
                                
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(like.nickname ?? L10n.raw("用户", "User", lang: languageSettings.current))
                                            .font(.headline)
                                        
                                        if like.is_ai == true {
                                            Text("AI")
                                                .font(.system(size: 10))
                                                .padding(.horizontal, 4)
                                                .padding(.vertical, 2)
                                                .background(Color.purple.opacity(0.2))
                                                .foregroundColor(.purple)
                                                .cornerRadius(4)
                                        }
                                    }
                                    
                                    if let timestamp = like.timestamp {
                                        Text(timestamp, style: .relative)
                                            .font(.caption)
                                            .foregroundColor(.gray)
                                    }
                                }
                                
                                Spacer()
                                
                                if like.is_friend == true {
                                    Text(L10n.raw("好友", "Friend", lang: languageSettings.current))
                                        .font(.caption)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(themeColor.opacity(0.12))
                                        .foregroundColor(themeColor)
                                        .cornerRadius(10)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    .listStyle(PlainListStyle())
                    .refreshable {
                        await viewModel.loadLikes(momentId: momentId)
                    }
                }
                
                if let error = viewModel.errorMessage {
                    VStack {
                        Spacer()
                        Text(error)
                            .font(.caption)
                            .foregroundColor(.white)
                            .padding()
                            .background(Color.red.opacity(0.8))
                            .cornerRadius(10)
                            .padding()
                    }
                }
            }
            .navigationTitle(L10n.raw("点赞列表", "Likes", lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L10n.raw("关闭", "Close", lang: languageSettings.current)) {
                        dismiss()
                    }
                }
            }
            .onAppear {
                Task {
                    await viewModel.loadLikes(momentId: momentId)
                }
            }
        }
    }
}

#Preview {
    MomentLikesView(momentId: 1, viewModel: MomentsViewModel())
}