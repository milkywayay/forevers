# 浮生寰语 / VanishWord

AI companion chat app with social features — real-time messaging, AI characters with memory, Moments feed, voice messages, and more.

| | |
|---|---|
| **中文名** | 浮生寰语 |
| **英文名** | VanishWord |
| **Bundle ID** | `com.milkyway.forevers` |
| **平台** | iOS (primary), Android (scaffold), HarmonyOS NEXT (纯血鸿蒙) |

## Repository structure

```
├── AI-lovers/              # iOS app (SwiftUI, Xcode)
├── AI-lovers-android/      # Android client (in progress)
├── AI-lovers-harmony/      # HarmonyOS NEXT client (ArkTS)
├── backend/
│   └── message.cosmicps.com/   # Node.js API server
├── index.html              # Landing page
├── privacy.html            # Privacy policy (web)
└── PRIVACY_POLICY.md       # Privacy policy (markdown)
```

## iOS — getting started

1. Open `AI-lovers/AI-lovers.xcodeproj` in Xcode.
2. Select the **AI-lovers** scheme and a simulator or device.
3. Build and run (`⌘R`).

The app connects to the production API by default. Configure endpoints in `AI-lovers/AI-lovers/Services/APIConfig.swift` if needed.

## Backend — local development

```bash
cd backend/message.cosmicps.com
cp env.example .env   # fill in secrets locally
npm install
npm start
```

Do **not** commit `.env` or Apple signing keys.

## Features

- Email sign-up / sign-in
- Real-time chat (Socket.IO)
- AI virtual characters with contextual memory
- Voice messages
- Moments (photo / video feed)
- Friends, QR code add-friend, notifications
- In-app language: 简体中文 / English (VanishWord)

## Privacy

See [PRIVACY_POLICY.md](./PRIVACY_POLICY.md) or [privacy.html](./privacy.html).

## License

All rights reserved © Changqing Xia.
