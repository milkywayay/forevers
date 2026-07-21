import SwiftUI

/// Edit virtual character name / personality / background / avatar URL.
struct EditVirtualCharacterView: View {
    let characterId: Int
    var initialName: String = ""
    var initialPersonality: String = ""
    var initialBackground: String = ""
    var initialAvatarURL: String = ""
    var themeColor: Color = AppTheme.accentGreen
    var onSaved: ((VirtualCharacter) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var languageSettings: AppLanguageSettings

    @State private var name: String = ""
    @State private var personality: String = ""
    @State private var backgroundStory: String = ""
    @State private var avatarURL: String = ""
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text(L10n.raw("基本信息", "Basic Info", lang: languageSettings.current))) {
                    TextField(L10n.raw("角色名称", "Character name", lang: languageSettings.current), text: $name)
                    TextField(L10n.raw("性格特点", "Personality", lang: languageSettings.current), text: $personality, axis: .vertical)
                        .lineLimit(3...8)
                    TextField(L10n.raw("背景故事", "Background story", lang: languageSettings.current), text: $backgroundStory, axis: .vertical)
                        .lineLimit(4...12)
                }

                Section(header: Text(L10n.raw("头像", "Avatar", lang: languageSettings.current))) {
                    TextField(L10n.raw("头像 URL（可选）", "Avatar URL (optional)", lang: languageSettings.current), text: $avatarURL)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                    Text(L10n.raw("留空则保持当前头像", "Leave empty to keep current avatar", lang: languageSettings.current))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .navigationTitle(L10n.raw("编辑角色", "Edit Character", lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.raw("取消", "Cancel", lang: languageSettings.current)) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button(L10n.raw("保存", "Save", lang: languageSettings.current)) {
                            Task { await save() }
                        }
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .tint(themeColor)
                    }
                }
            }
            .alert(
                L10n.raw("保存失败", "Save Failed", lang: languageSettings.current),
                isPresented: Binding(
                    get: { errorMessage != nil },
                    set: { if !$0 { errorMessage = nil } }
                )
            ) {
                Button(L10n.raw("好的", "OK", lang: languageSettings.current)) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
            .onAppear {
                if name.isEmpty {
                    name = initialName
                    personality = initialPersonality
                    backgroundStory = initialBackground
                    avatarURL = initialAvatarURL
                }
            }
        }
    }

    private func save() async {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            let trimmedAvatar = avatarURL.trimmingCharacters(in: .whitespacesAndNewlines)
            let resp = try await APIService.shared.updateVirtualCharacterAsync(
                characterId: characterId,
                name: trimmedName,
                avatar_url: trimmedAvatar.isEmpty ? nil : trimmedAvatar,
                personality: personality.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty,
                background_story: backgroundStory.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            )
            onSaved?(resp.character)
            NotificationCenter.default.post(name: NSNotification.Name("SessionUpdated"), object: nil)
            dismiss()
        } catch {
            errorMessage = L10n.err("更新角色失败：", "Failed to update character: ", error: error)
        }
    }
}

private extension String {
    var nilIfEmpty: String? {
        let t = trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}
