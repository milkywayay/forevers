import SwiftUI

/// 会话内消息搜索
struct ChatMessageSearchView: View {
    let sessionId: Int
    var onSelect: (Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var languageSettings: AppLanguageSettings
    @State private var query = ""
    @State private var results: [Message] = []
    @State private var isSearching = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.secondary)
                    TextField(
                        L10n.raw("搜索聊天记录", "Search messages", lang: languageSettings.current),
                        text: $query
                    )
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onSubmit { Task { await runSearch() } }

                    if !query.isEmpty {
                        Button {
                            query = ""
                            results = []
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(12)
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .padding()

                if isSearching {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let errorMessage {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if results.isEmpty && !query.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text(L10n.raw("无结果", "No results", lang: languageSettings.current))
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(results) { msg in
                        Button {
                            onSelect(msg.id)
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(msg.content)
                                    .font(.body)
                                    .foregroundColor(.primary)
                                    .lineLimit(2)
                                Text(msg.created_at)
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle(L10n.raw("搜索聊天记录", "Search messages", lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.raw("关闭", "Close", lang: languageSettings.current)) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.raw("搜索", "Search", lang: languageSettings.current)) {
                        Task { await runSearch() }
                    }
                    .disabled(query.trimmingCharacters(in: .whitespaces).isEmpty || isSearching)
                }
            }
        }
    }

    private func runSearch() async {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        isSearching = true
        errorMessage = nil
        defer { isSearching = false }
        do {
            let resp = try await APIService.shared.searchMessagesAsync(query: q, sessionId: sessionId)
            results = resp.messages
        } catch {
            errorMessage = L10n.err("搜索失败：", "Search failed: ", error: error)
            results = []
        }
    }
}

/// 举报表单
struct ReportSheet: View {
    let targetType: String
    let targetId: Int
    var onDone: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var languageSettings: AppLanguageSettings
    @State private var reason = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @State private var didSucceed = false

    private let presets = [
        ("垃圾信息", "Spam"),
        ("骚扰", "Harassment"),
        ("不当内容", "Inappropriate"),
        ("其他", "Other")
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section(L10n.raw("举报原因", "Reason", lang: languageSettings.current)) {
                    ForEach(presets, id: \.0) { zh, en in
                        Button {
                            reason = L10n.raw(zh, en, lang: languageSettings.current)
                        } label: {
                            HStack {
                                Text(L10n.raw(zh, en, lang: languageSettings.current))
                                    .foregroundColor(.primary)
                                Spacer()
                                if reason == L10n.raw(zh, en, lang: languageSettings.current) {
                                    Image(systemName: "checkmark")
                                        .foregroundColor(AppTheme.accentGreen)
                                }
                            }
                        }
                    }
                    TextField(
                        L10n.raw("补充说明（可选）", "Details (optional)", lang: languageSettings.current),
                        text: $reason,
                        axis: .vertical
                    )
                    .lineLimit(3...6)
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage).foregroundColor(.red).font(.caption)
                    }
                }
            }
            .navigationTitle(L10n.raw("举报", "Report", lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.raw("取消", "Cancel", lang: languageSettings.current)) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.raw("提交", "Submit", lang: languageSettings.current)) {
                        Task { await submit() }
                    }
                    .disabled(reason.trimmingCharacters(in: .whitespaces).isEmpty || isSubmitting)
                }
            }
            .alert(
                L10n.raw("已提交", "Submitted", lang: languageSettings.current),
                isPresented: $didSucceed
            ) {
                Button(L10n.raw("好的", "OK", lang: languageSettings.current)) {
                    onDone?()
                    dismiss()
                }
            } message: {
                Text(L10n.raw("感谢反馈，我们会尽快处理。", "Thanks, we will review it soon.", lang: languageSettings.current))
            }
        }
    }

    private func submit() async {
        let trimmed = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }
        do {
            _ = try await APIService.shared.reportAsync(
                targetType: targetType,
                targetId: targetId,
                reason: trimmed
            )
            didSucceed = true
        } catch {
            errorMessage = L10n.err("提交失败：", "Submit failed: ", error: error)
        }
    }
}
