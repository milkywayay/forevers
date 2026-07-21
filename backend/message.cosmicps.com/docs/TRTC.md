# TRTC / 通话与直播配置

后端环境变量（`backend/message.cosmicps.com/.env`）：

```bash
TRTC_SDK_APP_ID=你的SDKAppID
TRTC_SECRET_KEY=你的SecretKey
```

在[腾讯云实时音视频控制台](https://console.cloud.tencent.com/trtc)创建应用后获取。

API 返回字段为 `trtc`（含 `sdk_app_id` / `user_id` / `user_sig` / `room_id` / `str_room_id`）。

iOS 已通过 SPM 集成 `https://github.com/Tencent-RTC/TRTC_SwiftPM.git`（产品 `TRTC_SwiftPM`）。
