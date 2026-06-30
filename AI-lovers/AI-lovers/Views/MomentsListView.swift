import SwiftUI

enum MomentsListSource: Equatable {
    case mine
    case myLikes
    case myComments
    case user(userId: Int)
}

/// 复用 MomentCard 的“朋友圈列表”页面（我的发布/我点赞/我评论/TA的朋友圈）
struct MomentsListView: View {
    let title: String
    let source: MomentsListSource

    @StateObject private var viewModel = MomentsViewModel()
    @State private var isRefreshing = false
    @EnvironmentObject var languageSettings: AppLanguageSettings

    var body: some View {
        ZStack(alignment: .center) {
            if viewModel.isLoading && viewModel.moments.isEmpty {
                ProgressView(L10n.t(.loading, lang: languageSettings.current))
                    .progressViewStyle(.circular)
            } else if viewModel.moments.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 52))
                        .foregroundColor(.gray.opacity(0.7))
                    Text(L10n.raw("暂无内容", "No content", lang: languageSettings.current))
                        .foregroundColor(.gray)
                }
            } else {
                ScrollView {
                    RefreshControl(isRefreshing: $isRefreshing, coordinateSpace: .named("RefreshControl")) {
                        Task { await refresh() }
                    }

                    LazyVStack(spacing: 20) {
                        ForEach(viewModel.moments) { moment in
                            MomentCard(moment: moment, viewModel: viewModel)
                                .onAppear {
                                    if moment.id == viewModel.moments.last?.id && !viewModel.isLoadingMore && viewModel.hasMorePages {
                                        Task { await viewModel.loadMoreMoments() }
                                    }
                                }
                        }

                        if viewModel.isLoadingMore {
                            ProgressView(L10n.t(.loadMore, lang: languageSettings.current))
                                .padding()
                        }

                        if !viewModel.hasMorePages && !viewModel.moments.isEmpty {
                            Text(L10n.t(.noMore, lang: languageSettings.current))
                                .font(.caption)
                                .foregroundColor(.gray)
                                .padding()
                        }
                    }
                    .padding()
                }
                .coordinateSpace(name: "RefreshControl")
            }

            if let error = viewModel.errorMessage {
                VStack {
                    Spacer()
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.white)
                        .padding()
                        .background(Color.red.opacity(0.85))
                        .cornerRadius(10)
                        .padding()
                }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            viewModel.setListSource(source)
            if viewModel.moments.isEmpty {
                Task { await viewModel.loadMomentsForCurrentSource() }
            }
        }
    }

    private func refresh() async {
        isRefreshing = true
        await viewModel.loadMomentsForCurrentSource()
        isRefreshing = false
    }
}

