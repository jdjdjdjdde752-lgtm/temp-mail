import Foundation
import UIKit

// MARK: - 数据模型

struct MailItem: Identifiable, Equatable {
    var id: String
    var from: String
    var subject: String
    var excerpt: String
    var dateText: String
    var timestamp: Double
    var isRead: Bool
    var body: String = ""
    var bodyLoaded: Bool = false
    var code: String? { CodeFinder.find(in: subject + " " + excerpt + " " + body) }
}

struct MailboxRecord: Codable, Identifiable, Equatable {
    var id: String { address }
    var address: String
    var provider: String          // guerrilla / mailtm
    var sidToken: String          // Guerrilla sid_token / mail.tm JWT
    var createdAt: Double
    var expiresAt: Double         // Guerrilla 约 1 小时；mail.tm 账号较长，按 24 小时提示
    var expired: Bool { Date().timeIntervalSince1970 > expiresAt }
}

enum ProviderChoice: String, CaseIterable {
    case auto, guerrilla, mailtm
    func label(_ l: L10n) -> String {
        switch self {
        case .auto: return l.auto
        case .guerrilla: return "Guerrilla"
        case .mailtm: return "mail.tm"
        }
    }
}


// MARK: - 状态文案（按语言渲染，邮件原文不翻译）

enum MailStatus: Equatable {
    case generating, restored, switchedExpired, switched, generatedWaiting
    case prefixTooShort, customPrefixApplied, renameTaken, renameRetry
    case generateFailed, providerFailedRetry(String), expiredSuggestNew
    case inboxEmpty, mailCount(Int), refreshFailed

    func text(_ l: L10n) -> String {
        switch self {
        case .generating: return l.statusGenerating
        case .restored: return l.statusRestored
        case .switchedExpired: return l.statusSwitchedExpired
        case .switched: return l.statusSwitched
        case .generatedWaiting: return l.statusGeneratedWaiting
        case .prefixTooShort: return l.statusPrefixTooShort
        case .customPrefixApplied: return l.statusCustomPrefixApplied
        case .renameTaken: return l.statusRenameTaken
        case .renameRetry: return l.statusRenameRetry
        case .generateFailed: return l.statusGenerateFailed
        case .providerFailedRetry(let name): return l.statusProviderFailedRetry(name)
        case .expiredSuggestNew: return l.statusExpiredSuggestNew
        case .inboxEmpty: return l.statusInboxEmpty
        case .mailCount(let n): return l.statusMailCount(n)
        case .refreshFailed: return l.statusRefreshFailed
        }
    }
}

enum SourceNote: Equatable {
    case none, guerrilla, mailtm, switchedGuerrilla
    func text(_ l: L10n) -> String {
        switch self {
        case .none: return ""
        case .guerrilla: return l.sourceGuerrilla
        case .mailtm: return l.sourceMailtm
        case .switchedGuerrilla: return l.sourceSwitchedGuerrilla
        }
    }
}

// MARK: - 验证码提取 / HTML 转纯文本

enum CodeFinder {
    static func find(in text: String) -> String? {
        let text = String(text.prefix(20000))
        guard !text.isEmpty else { return nil }
        // 优先找「验证码/code/OTP」附近的 4-8 位数字，其次任意独立 4-8 位数字
        let patterns = [
            "(?:验证码|校验码|动态码|code|otp|pin)[^0-9]{0,12}([0-9]{4,8})",
            "\\b([0-9]{6})\\b",
            "\\b([0-9]{4,8})\\b"
        ]
        for p in patterns {
            if let re = try? NSRegularExpression(pattern: p, options: [.caseInsensitive]),
               let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
               m.numberOfRanges > 1,
               let r = Range(m.range(at: 1), in: text) {
                return String(text[r])
            }
        }
        return nil
    }
}

enum HTMLText {
    static func plain(_ html: String) -> String {
        var s = String(html.prefix(100000))
        s = s.replacingOccurrences(of: "(?i)<br[^>]*>", with: "\n", options: .regularExpression)
        s = s.replacingOccurrences(of: "(?i)</(p|div|tr|li|h[1-6])>", with: "\n", options: .regularExpression)
        s = s.replacingOccurrences(of: "(?i)<(script|style)[^>]*>[\\s\\S]*?</\\1>", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        let entities = ["&nbsp;": " ", "&amp;": "&", "&lt;": "<", "&gt;": ">",
                        "&quot;": "\"", "&#039;": "'", "&apos;": "'", "&#39;": "'"]
        for (k, v) in entities { s = s.replacingOccurrences(of: k, with: v) }
        s = s.replacingOccurrences(of: "&#([0-9]+);", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - 网络

func q(_ v: String) -> String {
    v.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? v
}

enum Fetcher {
    static func get(_ urlString: String, headers: [String: String] = [:]) async throws -> [String: Any] {
        guard let url = URL(string: urlString) else { throw URLError(.badURL) }
        var req = URLRequest(url: url, timeoutInterval: 12)
        req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 26_0 like Mac OS X) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")
        req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode), !data.isEmpty,
              let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw URLError(.badServerResponse)
        }
        return obj
    }

    static func post(_ urlString: String, json: [String: Any], headers: [String: String] = [:]) async throws -> [String: Any] {
        guard let url = URL(string: urlString) else { throw URLError(.badURL) }
        var req = URLRequest(url: url, timeoutInterval: 12)
        req.httpMethod = "POST"
        req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 26_0 like Mac OS X) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        req.httpBody = try JSONSerialization.data(withJSONObject: json)
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode), !data.isEmpty else {
            throw URLError(.badServerResponse)
        }
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] { return obj }
        return [:]
    }
}

// MARK: - Store

@MainActor
final class MailStore: ObservableObject {
    @Published var mailbox: MailboxRecord?
    @Published var mails: [MailItem] = []
    @Published var history: [MailboxRecord] = []
    @Published var loading = false
    @Published var status: MailStatus = .generating
    @Published var lastUpdated: Date?
    @Published var newMailIDs: Set<String> = []
    @Published var sourceNote: SourceNote = .none

    private var knownIDs: Set<String> = []
    private var firstLoadDone = false
    private let historyKey = "mailboxHistory"
    private let currentKey = "currentMailbox"

    var unreadCount: Int { mails.filter { !$0.isRead }.count }

    init() {
        loadHistory()
        if let cur = history.first(where: { !$0.expired }) {
            mailbox = cur
            status = .restored
        }
    }

    // MARK: 历史持久化

    private func loadHistory() {
        if let data = UserDefaults.standard.data(forKey: historyKey),
           let list = try? JSONDecoder().decode([MailboxRecord].self, from: data) {
            var seen = Set<String>()
            history = list.filter { seen.insert($0.address).inserted && $0.expiresAt.isFinite }
        }
    }

    private func saveHistory() {
        if let data = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(data, forKey: historyKey)
        }
    }

    private func remember(_ rec: MailboxRecord) {
        history.removeAll { $0.address == rec.address }
        history.insert(rec, at: 0)
        if history.count > 30 { history = Array(history.prefix(30)) }
        saveHistory()
    }

    func clearHistory() {
        history = mailbox.map { [$0] } ?? []
        saveHistory()
    }

    func switchTo(_ rec: MailboxRecord) async {
        mailbox = rec
        mails = []
        knownIDs = []
        firstLoadDone = false
        newMailIDs = []
        remember(rec)
        status = rec.expired ? .switchedExpired : .switched
        await refresh()
    }

    // MARK: 生成邮箱

    func generate(choice: ProviderChoice, customPrefix: String = "") async {
        loading = true
        defer { loading = false }
        let order: [String]
        switch choice {
        case .auto: order = ["guerrilla", "mailtm"]
        case .guerrilla: order = ["guerrilla"]
        case .mailtm: order = ["mailtm"]
        }
        var lastError = ""
        for provider in order {
            do {
                let rec: MailboxRecord
                if provider == "guerrilla" {
                    rec = try await guerrillaCreate(prefix: customPrefix)
                    sourceNote = choice == .auto && provider != order.first ? .switchedGuerrilla : .guerrilla
                } else {
                    rec = try await mailtmCreate(prefix: customPrefix)
                    sourceNote = .mailtm
                }
                mailbox = rec
                mails = []
                knownIDs = []
                firstLoadDone = false
                newMailIDs = []
                remember(rec)
                status = .generatedWaiting
                await refresh()
                return
            } catch {
                lastError = provider == "guerrilla" ? "Guerrilla" : "mail.tm"
                continue
            }
        }
        status = lastError.isEmpty ? .generateFailed : .providerFailedRetry(lastError)
    }

    func setCustomPrefix(_ prefix: String) async {
        guard let box = mailbox else { return }
        let clean = prefix.lowercased().filter { $0.isLetter || $0.isNumber || $0 == "." || $0 == "_" || $0 == "-" }
        guard clean.count >= 3 else { status = .prefixTooShort; return }
        loading = true
        defer { loading = false }
        if box.provider == "guerrilla" {
            do {
                let obj = try await Fetcher.get("https://api.guerrillamail.com/ajax.php?f=set_email_user&email_user=\(q(clean))&sid_token=\(q(box.sidToken))")
                if let addr = obj["email_addr"] as? String, !addr.isEmpty {
                    var rec = box
                    rec.address = addr
                    if let sid = obj["sid_token"] as? String { rec.sidToken = sid }
                    mailbox = rec
                    mails = []; knownIDs = []; firstLoadDone = false; newMailIDs = []
                    remember(rec)
                    status = .customPrefixApplied
                    await refresh()
                    return
                }
                status = .renameTaken
            } catch {
                status = .renameRetry
            }
        } else {
            await generate(choice: .mailtm, customPrefix: clean)
        }
    }

    // MARK: Guerrilla

    private func guerrillaCreate(prefix: String) async throws -> MailboxRecord {
        let obj = try await Fetcher.get("https://api.guerrillamail.com/ajax.php?f=get_email_address")
        guard var addr = obj["email_addr"] as? String, let sid = obj["sid_token"] as? String else {
            throw URLError(.badServerResponse)
        }
        let clean = prefix.lowercased().filter { $0.isLetter || $0.isNumber || $0 == "." || $0 == "_" || $0 == "-" }
        if clean.count >= 3 {
            if let o2 = try? await Fetcher.get("https://api.guerrillamail.com/ajax.php?f=set_email_user&email_user=\(q(clean))&sid_token=\(q(sid))"),
               let a2 = o2["email_addr"] as? String, !a2.isEmpty {
                addr = a2
            }
        }
        let now = Date().timeIntervalSince1970
        return MailboxRecord(address: addr, provider: "guerrilla", sidToken: sid,
                             createdAt: now, expiresAt: now + 3600)
    }

    private func guerrillaFetch(_ box: MailboxRecord) async throws -> [MailItem] {
        let obj = try await Fetcher.get("https://api.guerrillamail.com/ajax.php?f=check_email&sid_token=\(q(box.sidToken))&seq=0")
        let list = obj["list"] as? [[String: Any]] ?? []
        var seen = Set<String>()
        return list.compactMap { m in
            let rawID: String
            if let v = m["mail_id"] as? String, !v.isEmpty { rawID = v }
            else if let v = m["mail_id"] as? NSNumber { rawID = v.stringValue }
            else { rawID = UUID().uuidString }
            let mid = "g-" + rawID
            guard seen.insert(mid).inserted else { return nil }
            return MailItem(
                id: mid,
                from: m["mail_from"] as? String ?? "",
                subject: HTMLText.plain(m["mail_subject"] as? String ?? ""),
                excerpt: HTMLText.plain(m["mail_excerpt"] as? String ?? ""),
                dateText: m["mail_date"] as? String ?? "",
                timestamp: (m["mail_timestamp"] as? NSNumber)?.doubleValue ?? 0,
                isRead: ((m["mail_read"] as? NSNumber)?.intValue ?? 0) != 0
            )
        }.sorted { $0.timestamp > $1.timestamp }
    }

    private func guerrillaBody(_ box: MailboxRecord, mailID: String) async throws -> String {
        let num = mailID.replacingOccurrences(of: "g-", with: "")
        let obj = try await Fetcher.get("https://api.guerrillamail.com/ajax.php?f=fetch_email&sid_token=\(q(box.sidToken))&email_id=\(q(num))")
        return HTMLText.plain(obj["mail_body"] as? String ?? obj["mail_excerpt"] as? String ?? "")
    }

    // MARK: mail.tm（备用源）

    private func mailtmCreate(prefix: String) async throws -> MailboxRecord {
        let dom = try await Fetcher.get("https://api.mail.tm/domains")
        let members = dom["hydra:member"] as? [[String: Any]] ?? []
        guard let domain = members.first?["domain"] as? String else { throw URLError(.badServerResponse) }
        let clean = prefix.lowercased().filter { $0.isLetter || $0.isNumber || $0 == "." || $0 == "_" || $0 == "-" }
        let user = clean.count >= 3 ? clean : "u" + String(UUID().uuidString.prefix(10)).lowercased()
        let address = "\(user)@\(domain)"
        let password = UUID().uuidString
        _ = try await Fetcher.post("https://api.mail.tm/accounts", json: ["address": address, "password": password])
        let tok = try await Fetcher.post("https://api.mail.tm/token", json: ["address": address, "password": password])
        guard let token = tok["token"] as? String else { throw URLError(.badServerResponse) }
        let now = Date().timeIntervalSince1970
        return MailboxRecord(address: address, provider: "mailtm", sidToken: token,
                             createdAt: now, expiresAt: now + 86400)
    }

    private func mailtmFetch(_ box: MailboxRecord) async throws -> [MailItem] {
        let obj = try await Fetcher.get("https://api.mail.tm/messages",
                                        headers: ["Authorization": "Bearer \(box.sidToken)"])
        let members = obj["hydra:member"] as? [[String: Any]] ?? []
        var seen = Set<String>()
        return members.compactMap { m in
            let mid = "m-" + ((m["id"] as? String) ?? UUID().uuidString)
            guard seen.insert(mid).inserted else { return nil }
            let from = (m["from"] as? [String: Any])?["address"] as? String ?? ""
            return MailItem(
                id: mid,
                from: from,
                subject: m["subject"] as? String ?? "",
                excerpt: m["intro"] as? String ?? "",
                dateText: String((m["createdAt"] as? String ?? "").prefix(16)).replacingOccurrences(of: "T", with: " "),
                timestamp: 0,
                isRead: (m["seen"] as? Bool) ?? false
            )
        }
    }

    private func mailtmBody(_ box: MailboxRecord, mailID: String) async throws -> String {
        let raw = mailID.replacingOccurrences(of: "m-", with: "")
        let obj = try await Fetcher.get("https://api.mail.tm/messages/\(q(raw))",
                                        headers: ["Authorization": "Bearer \(box.sidToken)"])
        if let text = obj["text"] as? String, !text.isEmpty { return text }
        if let html = obj["html"] as? [String], let first = html.first { return HTMLText.plain(first) }
        return obj["intro"] as? String ?? ""
    }

    // MARK: 刷新 / 读信

    private var refreshing = false
    func refresh() async {
        guard let box = mailbox, !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        do {
            let fetched = box.provider == "guerrilla" ? try await guerrillaFetch(box) : try await mailtmFetch(box)
            let fetchedIDs = Set(fetched.map(\.id))
            if firstLoadDone {
                let fresh = fetchedIDs.subtracting(knownIDs)
                if !fresh.isEmpty {
                    newMailIDs.formUnion(fresh)
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                }
            }
            // 保留已加载正文与本地已读状态
            let oldByID = Dictionary(mails.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            mails = fetched.map { item in
                var it = item
                if let old = oldByID[item.id] {
                    it.body = old.body
                    it.bodyLoaded = old.bodyLoaded
                    if old.isRead { it.isRead = true }
                }
                return it
            }
            knownIDs = fetchedIDs
            firstLoadDone = true
            lastUpdated = Date()
            if box.expired {
                status = .expiredSuggestNew
            } else {
                status = mails.isEmpty ? .inboxEmpty : .mailCount(mails.count)
            }
        } catch {
            status = .refreshFailed
        }
    }

    func loadBody(for item: MailItem) async -> MailItem {
        var it = item
        it.isRead = true
        newMailIDs.remove(item.id)
        if let idx = mails.firstIndex(where: { $0.id == item.id }) {
            mails[idx].isRead = true
        }
        guard !item.bodyLoaded, let box = mailbox else { return it }
        do {
            it.body = box.provider == "guerrilla"
                ? try await guerrillaBody(box, mailID: item.id)
                : try await mailtmBody(box, mailID: item.id)
            it.bodyLoaded = true
            if let idx = mails.firstIndex(where: { $0.id == item.id }) {
                mails[idx].body = it.body
                mails[idx].bodyLoaded = true
            }
        } catch {
            it.body = item.excerpt
        }
        return it
    }
}
