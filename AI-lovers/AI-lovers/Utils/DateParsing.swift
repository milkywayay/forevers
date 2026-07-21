import Foundation

enum DateParsing {
    /// 后端无时区 DATETIME 按中国墙钟解释（与线上 MySQL / 业务时区一致）
    private static let chinaTimeZone = TimeZone(identifier: "Asia/Shanghai") ?? TimeZone(secondsFromGMT: 8 * 3600)!

    /// 解析后端时间串为绝对时刻，再由 UI 用本地时区展示。
    static func date(from string: String?) -> Date? {
        guard let raw = string?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }

        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = withFraction.date(from: raw) { return d }

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        if let d = iso.date(from: raw) { return d }

        // 显式带 Z / 偏移的格式
        let zonedFormats = [
            "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'",
            "yyyy-MM-dd'T'HH:mm:ss'Z'",
            "yyyy-MM-dd'T'HH:mm:ss.SSSXXXXX",
            "yyyy-MM-dd'T'HH:mm:ssXXXXX",
        ]
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        for format in zonedFormats {
            df.dateFormat = format
            df.timeZone = TimeZone(secondsFromGMT: 0)
            if let d = df.date(from: raw) { return d }
        }

        // MySQL DATETIME / 无时区串：按 Asia/Shanghai 墙钟，避免当成 UTC 再偏 8 小时
        let naiveFormats = [
            "yyyy-MM-dd HH:mm:ss.SSS",
            "yyyy-MM-dd HH:mm:ss",
            "yyyy-MM-dd'T'HH:mm:ss.SSS",
            "yyyy-MM-dd'T'HH:mm:ss",
        ]
        for format in naiveFormats {
            df.dateFormat = format
            df.timeZone = chinaTimeZone
            if let d = df.date(from: raw) { return d }
        }
        return nil
    }

    static func chatListTimeLabel(from string: String, langIsEnglish: Bool = false) -> String {
        guard let date = date(from: string) else { return "" }
        return chatListTimeLabel(from: date, langIsEnglish: langIsEnglish)
    }

    static func chatListTimeLabel(from date: Date, langIsEnglish: Bool = false) -> String {
        chatSeparatorTimeLabel(from: date, langIsEnglish: langIsEnglish)
    }

    /// 聊天分隔时间（微信风格）：今天仅时分；昨天带前缀；近 7 天星期+时分；更早月日+时分。
    static func chatSeparatorTimeLabel(from date: Date, langIsEnglish: Bool = false) -> String {
        let calendar = Calendar.current
        let timeFmt = DateFormatter()
        timeFmt.locale = Locale(identifier: langIsEnglish ? "en_US" : "zh_CN")
        timeFmt.timeStyle = .short
        timeFmt.dateStyle = .none
        let timePart = timeFmt.string(from: date)

        if calendar.isDateInToday(date) {
            return timePart
        }
        if calendar.isDateInYesterday(date) {
            return (langIsEnglish ? "Yesterday " : "昨天 ") + timePart
        }

        let startOfToday = calendar.startOfDay(for: Date())
        let startOfMsg = calendar.startOfDay(for: date)
        let dayDiff = calendar.dateComponents([.day], from: startOfMsg, to: startOfToday).day ?? 0
        if dayDiff > 0 && dayDiff < 7 {
            let weekFmt = DateFormatter()
            weekFmt.locale = Locale(identifier: langIsEnglish ? "en_US" : "zh_CN")
            weekFmt.dateFormat = langIsEnglish ? "EEEE" : "EEEE"
            return weekFmt.string(from: date) + " " + timePart
        }

        let dateFmt = DateFormatter()
        dateFmt.locale = Locale(identifier: langIsEnglish ? "en_US" : "zh_CN")
        if calendar.component(.year, from: date) == calendar.component(.year, from: Date()) {
            dateFmt.dateFormat = langIsEnglish ? "M/d HH:mm" : "M月d日 HH:mm"
        } else {
            dateFmt.dateFormat = langIsEnglish ? "yyyy/M/d HH:mm" : "yyyy年M月d日 HH:mm"
        }
        return dateFmt.string(from: date)
    }
}
