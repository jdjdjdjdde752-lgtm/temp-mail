import Foundation
import SwiftUI

// MARK: - 语言选择

/// 软件内可选语言。rawValue 即持久化到 @AppStorage("languageMode") 的值。
enum AppLanguage: String, CaseIterable, Identifiable {
    case system = "system"
    case zhHans = "zh-Hans"
    case en = "en"
    case zhHant = "zh-Hant"
    case ja = "ja"

    var id: String { rawValue }

    /// 选项里显示的母语名（跟随系统一项由调用方拼上当前系统语言名）。
    var nativeName: String {
        switch self {
        case .system: return ""
        case .zhHans: return "简体中文"
        case .en: return "English"
        case .zhHant: return "繁體中文"
        case .ja: return "日本語"
        }
    }
}

/// 实际生效的语言（system 已映射完毕）。
enum ResolvedLanguage {
    case zhHans, en, zhHant, ja

    var nativeName: String {
        switch self {
        case .zhHans: return "简体中文"
        case .en: return "English"
        case .zhHant: return "繁體中文"
        case .ja: return "日本語"
        }
    }

    /// 按系统首选语言映射：简中→简中，繁中（台/港/澳）→繁中，日语→日语，其余→English。
    static var system: ResolvedLanguage {
        let first = (Locale.preferredLanguages.first ?? "en").lowercased()
        if first.hasPrefix("zh-hant") || first.hasPrefix("zh-tw")
            || first.hasPrefix("zh-hk") || first.hasPrefix("zh-mo") {
            return .zhHant
        }
        if first.hasPrefix("zh") { return .zhHans }
        if first.hasPrefix("ja") { return .ja }
        return .en
    }
}

final class LanguageManager: ObservableObject {
    /// 默认跟随系统；切换即时生效（willSet 手动发 objectWillChange，驱动全部界面重绘）。
    @AppStorage("languageMode") var modeRaw: String = "system" {
        willSet { objectWillChange.send() }
    }

    var mode: AppLanguage {
        get { AppLanguage(rawValue: modeRaw) ?? .system }
        set { modeRaw = newValue.rawValue }
    }

    var resolved: ResolvedLanguage {
        switch mode {
        case .system: return .system
        case .zhHans: return .zhHans
        case .en: return .en
        case .zhHant: return .zhHant
        case .ja: return .ja
        }
    }

    /// 当前系统语言名（设置里「跟随系统」后面标注用）。
    var systemLanguageName: String { ResolvedLanguage.system.nativeName }

    var l10n: L10n { L10n(lang: resolved) }
}

// MARK: - 文案表

/// 全部 UI 文案。邮件主题/正文/发件人保持原文，不在此翻译。
struct L10n {
    let lang: ResolvedLanguage

    private func pick(_ zhHans: String, _ en: String, _ zhHant: String, _ ja: String) -> String {
        switch lang {
        case .zhHans: return zhHans
        case .en: return en
        case .zhHant: return zhHant
        case .ja: return ja
        }
    }

    // 导航 / 通用
    var appTitle: String { pick("临时邮箱", "Temp Mail", "臨時郵箱", "一時メール") }
    var home: String { pick("主页", "Home", "主頁", "ホーム") }
    var settings: String { pick("设置", "Settings", "設定", "設定") }
    var cancel: String { pick("取消", "Cancel", "取消", "キャンセル") }
    var copy: String { pick("复制", "Copy", "複製", "コピー") }
    var copied: String { pick("已复制", "Copied", "已複製", "コピーしました") }
    var code: String { pick("验证码", "Code", "驗證碼", "認証コード") }

    // 主页邮箱卡
    var generatingAddress: String { pick("生成中…", "Generating…", "產生中…", "生成中…") }
    var maybeExpired: String { pick("可能已过期", "May have expired", "可能已過期", "期限切れの可能性") }
    func expiresIn(_ remaining: String) -> String {
        pick("约 \(remaining) 后过期", "Expires in about \(remaining)",
             "約 \(remaining) 後過期", "約\(remaining)後に期限切れ")
    }
    func lastUpdated(_ time: String) -> String {
        pick("上次更新 \(time)", "Updated \(time)", "上次更新 \(time)", "最終更新 \(time)")
    }
    var copyEmail: String { pick("复制邮箱", "Copy Email", "複製郵箱", "アドレスをコピー") }
    var newAddress: String { pick("换一个", "New Address", "換一個", "新しいアドレス") }
    var customPrefixPlaceholder: String {
        pick("自定义前缀（至少3位）", "Custom prefix (3+ chars)",
             "自訂前綴（至少3位）", "カスタム接頭辞（3文字以上）")
    }
    var apply: String { pick("应用", "Apply", "套用", "適用") }
    func hoursMinutes(_ h: Int, _ m: Int) -> String {
        pick("\(h)小时\(m)分", "\(h)h \(m)m", "\(h)小時\(m)分", "\(h)時間\(m)分")
    }
    func minutes(_ m: Int) -> String {
        pick("\(m)分钟", "\(m) min", "\(m)分鐘", "\(m)分")
    }
    var zeroMinutes: String { pick("0分钟", "0 min", "0分鐘", "0分") }

    // 提醒卡
    var warningTitle: String {
        pick("重要账号勿绑", "Don't Use for Important Accounts",
             "重要帳號勿綁", "重要なアカウントには使わないで")
    }
    var warningBody: String {
        pick("临时邮箱是公开的一次性地址，任何人猜到地址都可能看到邮件，也容易被网站封禁。只适合注册小号收验证码，不要绑重要账号、不要收敏感信息。",
             "A temp address is public and disposable: anyone who guesses it may read your mail, and sites often block these domains. Use it only for throwaway sign-ups and verification codes — never for important accounts or sensitive information.",
             "臨時郵箱是公開的一次性地址，任何人猜到地址都可能看到郵件，也容易被網站封禁。只適合註冊小號收驗證碼，不要綁重要帳號、不要收敏感資訊。",
             "一時アドレスは公開の使い捨てです。推測されれば誰でもメールを読める可能性があり、サイトにブロックされることもあります。サブアカウントの登録や認証コード受信専用にし、重要なアカウントや機密情報には使わないでください。")
    }

    // 收件箱
    var inbox: String { pick("收件箱", "Inbox", "收件匣", "受信箱") }
    func unread(_ n: Int) -> String {
        pick("\(n) 未读", "\(n) unread", "\(n) 未讀", "未読 \(n) 件")
    }
    var autoRefresh5s: String {
        pick("每5秒自动刷新", "Auto-refresh every 5s", "每5秒自動重新整理", "5秒ごとに自動更新")
    }
    var manualRefresh: String { pick("手动刷新", "Manual refresh", "手動重新整理", "手動更新") }
    var emptyInbox: String {
        pick("暂无邮件，用上面的邮箱去注册，验证码会自动出现在这里",
             "No mail yet. Sign up with the address above and the verification code will appear here.",
             "暫無郵件，用上面的郵箱去註冊，驗證碼會自動出現在這裡",
             "メールはまだありません。上のアドレスで登録すると、認証コードがここに表示されます。")
    }
    var unknownSender: String { pick("未知发件人", "Unknown sender", "未知寄件人", "送信者不明") }
    var noSubject: String { pick("(无主题)", "(No subject)", "(無主旨)", "(件名なし)") }

    // 历史邮箱
    var history: String { pick("历史邮箱", "History", "歷史郵箱", "履歴") }
    var noHistory: String { pick("暂无历史记录", "No history yet", "暫無歷史記錄", "履歴はまだありません") }
    var valid: String { pick("有效期内", "Still valid", "有效期內", "有効期限内") }
    var current: String { pick("当前", "Current", "目前", "使用中") }

    // 邮件详情
    var mailDetail: String { pick("邮件详情", "Message", "郵件詳情", "メール詳細") }
    func sender(_ from: String) -> String {
        pick("发件人：\(from)", "From: \(from)", "寄件人：\(from)", "送信者：\(from)")
    }
    func time(_ t: String) -> String {
        pick("时间：\(t)", "Time: \(t)", "時間：\(t)", "時刻：\(t)")
    }
    var body: String { pick("正文", "Body", "內文", "本文") }
    var loadingMail: String { pick("加载邮件…", "Loading message…", "載入郵件…", "メールを読み込み中…") }
    var noBody: String { pick("（无正文）", "(No body)", "（無內文）", "（本文なし）") }
    var mailGoneTitle: String {
        pick("邮件已不在收件箱", "Message no longer in inbox", "郵件已不在收件匣", "メールは受信箱にありません")
    }
    var mailGoneBody: String {
        pick("这封邮件可能已过期或被刷新掉，返回收件箱重新打开。",
             "This message may have expired or been refreshed away. Go back to the inbox and open it again.",
             "這封郵件可能已過期或被重新整理掉，返回收件匣重新打開。",
             "このメールは期限切れか更新で消えた可能性があります。受信箱に戻って開き直してください。")
    }
    var loadFailedBody: String {
        pick("正文加载失败，下拉刷新后重试。",
             "Failed to load the body. Pull to refresh and try again.",
             "內文載入失敗，下拉重新整理後重試。",
             "本文の読み込みに失敗しました。下に引いて更新してから再試行してください。")
    }

    // 设置
    var language: String { pick("语言", "Language", "語言", "言語") }
    var followSystem: String { pick("跟随系统", "Follow System", "跟隨系統", "システムに従う") }
    var appearance: String { pick("外观", "Appearance", "外觀", "外観") }
    var theme: String { pick("主题", "Theme", "主題", "テーマ") }
    var light: String { pick("浅色", "Light", "淺色", "ライト") }
    var dark: String { pick("深色", "Dark", "深色", "ダーク") }
    var dataSource: String { pick("数据源", "Mail Source", "資料來源", "メールソース") }
    var auto: String { pick("自动", "Auto", "自動", "自動") }
    var dataSourceNote: String {
        pick("自动：优先 Guerrilla Mail，失败自动切 mail.tm 备用源。切换后点主页「换一个」生效。",
             "Auto: Guerrilla Mail first, falling back to mail.tm on failure. After switching, tap \"New Address\" on Home to apply.",
             "自動：優先 Guerrilla Mail，失敗自動切 mail.tm 備用源。切換後點主頁「換一個」生效。",
             "自動：Guerrilla Mail を優先し、失敗時は mail.tm に切り替えます。変更後はホームの「新しいアドレス」をタップすると反映されます。")
    }
    var autoRefreshToggle: String {
        pick("收件箱每5秒自动刷新", "Auto-refresh inbox every 5 seconds",
             "收件匣每5秒自動重新整理", "受信箱を5秒ごとに自動更新")
    }
    var data: String { pick("数据", "Data", "資料", "データ") }
    func historyCount(_ n: Int) -> String {
        pick("\(n) 个", "\(n)", "\(n) 個", "\(n) 件")
    }
    var clearHistory: String { pick("清空历史邮箱", "Clear History", "清空歷史郵箱", "履歴を消去") }
    var clearHistoryConfirm: String {
        pick("清空全部历史邮箱？", "Clear all address history?",
             "清空全部歷史郵箱？", "アドレス履歴をすべて消去しますか？")
    }
    var clear: String { pick("清空", "Clear", "清空", "消去") }
    var author: String { pick("作者", "Author", "作者", "作者") }
    var about: String { pick("关于", "About", "關於", "このアプリについて") }
    var version: String { pick("版本", "Version", "版本", "バージョン") }
    var aboutBody: String {
        pick("临时邮箱数据源：Guerrilla Mail 公开 API（主），mail.tm（备用）。临时邮箱是公开的一次性地址，邮件可能被他人看到、地址易被网站封禁，重要账号请勿绑定。Guerrilla 地址约 1 小时过期，过期后点「换一个」重新生成。",
             "Mail sources: Guerrilla Mail public API (primary) and mail.tm (backup). Temp addresses are public and disposable — others may read your mail and sites may block the domain, so never bind important accounts. Guerrilla addresses expire after about 1 hour; tap \"New Address\" to generate a new one.",
             "臨時郵箱資料來源：Guerrilla Mail 公開 API（主），mail.tm（備用）。臨時郵箱是公開的一次性地址，郵件可能被他人看到、地址易被網站封禁，重要帳號請勿綁定。Guerrilla 地址約 1 小時過期，過期後點「換一個」重新產生。",
             "メールソース：Guerrilla Mail 公開 API（メイン）と mail.tm（予備）。一時アドレスは公開の使い捨てのため、他人に読まれたりサイトにブロックされたりする可能性があります。重要なアカウントには使わないでください。Guerrilla のアドレスは約1時間で期限切れになります。「新しいアドレス」で再生成してください。")
    }
    var tutorial: String { pick("使用教程", "Tutorial", "使用教學", "チュートリアル") }
    var tutorialNote: String {
        pick("重新查看首次进入时的使用教程。",
             "Replay the first-launch tutorial.",
             "重新查看首次進入時的使用教學。",
             "初回起動時のチュートリアルをもう一度見る。")
    }

    // 状态文案（MailStore）
    var statusGenerating: String { pick("正在生成邮箱…", "Generating address…", "正在產生郵箱…", "アドレスを生成中…") }
    var statusRestored: String { pick("已恢复上次邮箱", "Restored your last address", "已還原上次郵箱", "前回のアドレスを復元しました") }
    var statusSwitchedExpired: String { pick("该邮箱可能已过期", "This address may have expired", "該郵箱可能已過期", "このアドレスは期限切れの可能性があります") }
    var statusSwitched: String { pick("已切换邮箱", "Switched address", "已切換郵箱", "アドレスを切り替えました") }
    var statusGeneratedWaiting: String { pick("邮箱已生成，等待邮件…", "Address ready, waiting for mail…", "郵箱已產生，等待郵件…", "アドレスを作成しました。メールを待っています…") }
    var statusPrefixTooShort: String { pick("前缀至少 3 位字母/数字", "Prefix needs at least 3 letters/digits", "前綴至少 3 位字母/數字", "接頭辞は英数字3文字以上にしてください") }
    var statusCustomPrefixApplied: String { pick("已改成自定义前缀", "Custom prefix applied", "已改成自訂前綴", "カスタム接頭辞を適用しました") }
    var statusRenameTaken: String { pick("改名失败，前缀可能被占用", "Rename failed — prefix may be taken", "改名失敗，前綴可能已被占用", "変更に失敗しました。その接頭辞は使用中の可能性があります") }
    var statusRenameRetry: String { pick("改名失败，请重试", "Rename failed, please retry", "改名失敗，請重試", "変更に失敗しました。再試行してください") }
    var statusGenerateFailed: String { pick("生成失败，请重试", "Generation failed, please retry", "產生失敗，請重試", "生成に失敗しました。再試行してください") }
    func statusProviderFailedRetry(_ name: String) -> String {
        pick("\(name) 连接失败，请检查网络后重试",
             "\(name) connection failed. Check your network and retry.",
             "\(name) 連線失敗，請檢查網路後重試",
             "\(name) への接続に失敗しました。ネットワークを確認して再試行してください。")
    }
    var statusExpiredSuggestNew: String { pick("邮箱可能已过期，建议换一个", "Address may have expired — get a new one", "郵箱可能已過期，建議換一個", "アドレスが期限切れの可能性があります。新しいアドレスを作成してください") }
    var statusInboxEmpty: String { pick("收件箱为空，等待邮件…", "Inbox empty, waiting for mail…", "收件匣為空，等待郵件…", "受信箱は空です。メールを待っています…") }
    func statusMailCount(_ n: Int) -> String {
        pick("共 \(n) 封邮件", "\(n) message(s)", "共 \(n) 封郵件", "メール \(n) 件")
    }
    var statusRefreshFailed: String { pick("刷新失败，网络或数据源异常", "Refresh failed — network or source error", "重新整理失敗，網路或資料來源異常", "更新に失敗しました。ネットワークまたはソースのエラーです") }
    var sourceGuerrilla: String { pick("数据源：Guerrilla Mail", "Source: Guerrilla Mail", "資料來源：Guerrilla Mail", "ソース：Guerrilla Mail") }
    var sourceMailtm: String { pick("数据源：mail.tm", "Source: mail.tm", "資料來源：mail.tm", "ソース：mail.tm") }
    var sourceSwitchedGuerrilla: String { pick("已切换备用源 Guerrilla", "Switched to backup source Guerrilla", "已切換備用源 Guerrilla", "予備ソース Guerrilla に切り替えました") }

    // 首次教程
    var skip: String { pick("跳过", "Skip", "跳過", "スキップ") }
    var next: String { pick("下一步", "Next", "下一步", "次へ") }
    var startUsing: String { pick("开始使用", "Get Started", "開始使用", "はじめる") }
    var onboarding1Title: String { pick("自动生成邮箱", "Instant Address", "自動產生郵箱", "アドレスを自動生成") }
    var onboarding1Body: String {
        pick("打开就自动生成一个临时邮箱，点「复制邮箱」一键复制，拿去注册即可。",
             "A temp address is generated as soon as you open the app. Tap \"Copy Email\" and paste it wherever you sign up.",
             "打開就自動產生一個臨時郵箱，點「複製郵箱」一鍵複製，拿去註冊即可。",
             "アプリを開くと一時アドレスが自動生成されます。「アドレスをコピー」をタップして登録に使ってください。")
    }
    var onboarding2Title: String { pick("手动刷新收码", "Refresh Manually", "手動重新整理收碼", "手動で更新して受信") }
    var onboarding2Body: String {
        pick("默认手动刷新：注册后回到这里，下拉或点刷新按钮，验证码邮件就会出现。",
             "Refresh is manual by default: after signing up, come back here and pull down or tap the refresh button to fetch the code.",
             "預設手動重新整理：註冊後回到這裡，下拉或點重新整理按鈕，驗證碼郵件就會出現。",
             "更新はデフォルトで手動です。登録後ここに戻り、下に引くか更新ボタンをタップすると認証コードのメールが届きます。")
    }
    var onboarding3Title: String { pick("验证码高亮一键复制", "Codes Highlighted", "驗證碼醒目顯示一鍵複製", "コードを強調表示＆ワンタップコピー") }
    var onboarding3Body: String {
        pick("邮件里的验证码会自动识别并橙色高亮，点一下就复制，不用打开邮件找。",
             "Verification codes in your mail are detected and highlighted in orange — tap once to copy, no need to open the message.",
             "郵件裡的驗證碼會自動識別並以橙色醒目顯示，點一下就複製，不用打開郵件找。",
             "メール内の認証コードは自動で検出されオレンジ色に強調表示されます。タップするだけでコピーでき、メールを開く必要はありません。")
    }
    var onboarding4Title: String { pick("重要账号勿绑", "Keep Important Accounts Safe", "重要帳號勿綁", "重要なアカウントには使わないで") }
    var onboarding4Body: String {
        pick("临时邮箱是公开的一次性地址，只适合注册小号收验证码，重要账号千万别绑。",
             "Temp addresses are public and disposable — use them only for throwaway sign-ups, never for important accounts.",
             "臨時郵箱是公開的一次性地址，只適合註冊小號收驗證碼，重要帳號千萬別綁。",
             "一時アドレスは公開の使い捨てです。サブアカウントの登録専用にし、重要なアカウントには絶対に使わないでください。")
    }
}
