import Foundation
import UserNotifications
import Intents
import UIKit

/// 用 Communication Notification 展示对方头像（类似微信/信息）
enum MessageNotificationPresenter {
    static func buildMessageContent(
        title: String,
        body: String,
        sessionId: Int,
        senderId: Int,
        messageId: Int,
        avatarURL: String?,
        sound: Bool,
        badge: Int?
    ) async -> UNNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = sound ? .default : nil
        if let badge {
            content.badge = NSNumber(value: badge)
        }
        content.categoryIdentifier = "MESSAGE"
        content.userInfo = [
            "type": "message",
            "sessionId": sessionId,
            "senderId": senderId,
            "messageId": messageId,
            "avatar_url": avatarURL as Any,
            "senderAvatar": avatarURL as Any,
            "senderName": title
        ]

        guard let intent = await makeSendMessageIntent(
            title: title,
            body: body,
            sessionId: sessionId,
            senderId: senderId,
            avatarURL: avatarURL
        ) else {
            return content
        }

        do {
            let interaction = INInteraction(intent: intent, response: nil)
            interaction.direction = .incoming
            try await interaction.donate()
            return try content.updating(from: intent)
        } catch {
            print("🔔 [NotificationAvatar] Communication 更新失败: \(error.localizedDescription)")
            return content
        }
    }

    static func makeSendMessageIntent(
        title: String,
        body: String,
        sessionId: Int,
        senderId: Int,
        avatarURL: String?
    ) async -> INSendMessageIntent? {
        let image = await loadINImage(from: avatarURL)
        let handle = INPersonHandle(value: "user_\(senderId)", type: .unknown)
        let person = INPerson(
            personHandle: handle,
            nameComponents: nil,
            displayName: title,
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
        return intent
    }

    static func loadINImage(from avatarURL: String?) async -> INImage? {
        guard let raw = avatarURL?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty,
              let url = URL(string: raw) else { return nil }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return nil
            }
            let resized = compressAvatarData(data) ?? data
            return INImage(imageData: resized)
        } catch {
            print("🔔 [NotificationAvatar] 下载头像失败: \(error.localizedDescription)")
            return nil
        }
    }

    /// 压到约 100KB 内，避免通知附件过大
    private static func compressAvatarData(_ data: Data) -> Data? {
        guard let image = UIImage(data: data) else { return data }
        let maxSide: CGFloat = 160
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: size)
        let drawn = renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        return drawn.jpegData(compressionQuality: 0.72)
    }
}
