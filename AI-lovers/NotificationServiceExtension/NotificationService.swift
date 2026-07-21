import UserNotifications
import Intents
import UIKit

/// 远程推送到达后下载对方头像，并以 Communication Notification 展示
class NotificationService: UNNotificationServiceExtension {
    private var contentHandler: ((UNNotificationContent) -> Void)?
    private var bestAttemptContent: UNMutableNotificationContent?

    override func didReceive(
        _ request: UNNotificationRequest,
        withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void
    ) {
        self.contentHandler = contentHandler
        bestAttemptContent = (request.content.mutableCopy() as? UNMutableNotificationContent)

        guard let bestAttemptContent else {
            contentHandler(request.content)
            return
        }

        let userInfo = bestAttemptContent.userInfo
        let type = (userInfo["type"] as? String) ?? ""
        guard type == "message" || bestAttemptContent.categoryIdentifier == "MESSAGE" else {
            contentHandler(bestAttemptContent)
            return
        }

        let title = (userInfo["senderName"] as? String)
            ?? bestAttemptContent.title
        let body = bestAttemptContent.body
        let sessionId = Self.parseInt(userInfo["sessionId"]) ?? Self.parseInt(userInfo["session_id"]) ?? 0
        let senderId = Self.parseInt(userInfo["senderId"]) ?? Self.parseInt(userInfo["sender_id"]) ?? 0
        let avatarURL = (userInfo["senderAvatar"] as? String)
            ?? (userInfo["avatar_url"] as? String)

        Task {
            let image = await Self.loadINImage(from: avatarURL)
            let handle = INPersonHandle(value: "user_\(senderId)", type: .unknown)
            let person = INPerson(
                personHandle: handle,
                nameComponents: nil,
                displayName: title.isEmpty ? "消息" : title,
                image: image,
                contactIdentifier: nil,
                customIdentifier: "user_\(senderId)"
            )
            let intent = INSendMessageIntent(
                recipients: nil,
                outgoingMessageType: .outgoingMessageText,
                content: body,
                speakableGroupName: nil,
                conversationIdentifier: "session_\(sessionId)",
                serviceName: "VanishWord",
                sender: person,
                attachments: nil
            )
            if let image {
                intent.setImage(image, forParameterNamed: \.sender)
            }

            do {
                let interaction = INInteraction(intent: intent, response: nil)
                interaction.direction = .incoming
                try await interaction.donate()
                let updated = try bestAttemptContent.updating(from: intent)
                contentHandler(updated)
            } catch {
                // 失败时仍尝试附件缩略图
                if let data = await Self.downloadAvatarData(from: avatarURL),
                   let attachment = Self.makeAttachment(data: data) {
                    bestAttemptContent.attachments = [attachment]
                }
                contentHandler(bestAttemptContent)
            }
        }
    }

    override func serviceExtensionTimeWillExpire() {
        if let contentHandler, let bestAttemptContent {
            contentHandler(bestAttemptContent)
        }
    }

    private static func parseInt(_ any: Any?) -> Int? {
        if let i = any as? Int { return i }
        if let n = any as? NSNumber { return n.intValue }
        if let s = any as? String { return Int(s) }
        return nil
    }

    private static func loadINImage(from avatarURL: String?) async -> INImage? {
        guard let data = await downloadAvatarData(from: avatarURL) else { return nil }
        return INImage(imageData: data)
    }

    private static func downloadAvatarData(from avatarURL: String?) async -> Data? {
        guard let raw = avatarURL?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty,
              let url = URL(string: raw) else { return nil }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return nil
            }
            return compressAvatarData(data) ?? data
        } catch {
            return nil
        }
    }

    private static func compressAvatarData(_ data: Data) -> Data? {
        guard let image = UIImage(data: data) else { return data }
        let maxSide: CGFloat = 160
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: size)
        let drawn = renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        return drawn.jpegData(compressionQuality: 0.72)
    }

    private static func makeAttachment(data: Data) -> UNNotificationAttachment? {
        let tmp = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("avatar-\(UUID().uuidString).jpg")
        do {
            try data.write(to: tmp)
            return try UNNotificationAttachment(identifier: "avatar", url: tmp, options: nil)
        } catch {
            return nil
        }
    }
}
