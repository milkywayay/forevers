import SwiftUI
import UniformTypeIdentifiers

struct ChatDocumentPicker: UIViewControllerRepresentable {
    var onPick: (URL) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
        picker.delegate = context.coordinator
        picker.allowsMultipleSelection = false
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: (URL) -> Void
        init(onPick: @escaping (URL) -> Void) { self.onPick = onPick }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else { return }
            onPick(url)
        }
    }
}

struct ForwardSessionTarget: Identifiable {
    let id: Int
    let sessionId: Int
    let title: String
    let receiverId: Int?
}

struct ForwardSessionPickerView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var languageSettings: AppLanguageSettings
    @StateObject private var listVM = ChatListViewModel()
    var onSelect: (ForwardSessionTarget) -> Void

    var body: some View {
        NavigationStack {
            List(listVM.sessions) { session in
                Button {
                    onSelect(ForwardSessionTarget(
                        id: session.id,
                        sessionId: session.id,
                        title: session.title ?? session.target_nickname ?? "Chat",
                        receiverId: session.chatType == .real ? session.target_user_id : nil
                    ))
                    dismiss()
                } label: {
                    Text(session.title ?? session.target_nickname ?? "Chat \(session.id)")
                        .foregroundColor(.primary)
                }
            }
            .navigationTitle(L10n.raw("转发到", "Forward to", lang: languageSettings.current))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.raw("取消", "Cancel", lang: languageSettings.current)) { dismiss() }
                }
            }
            .task { await listVM.loadSessions() }
        }
    }
}
