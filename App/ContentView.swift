import SwiftUI
import UIKit

struct ContentView: View {
    @EnvironmentObject var store: MailStore
    var body: some View {
        TabView {
            Tab(store.unreadCount > 0 ? "主页 (\(store.unreadCount))" : "主页", systemImage: "envelope.fill") { HomeView() }
            Tab("设置", systemImage: "gearshape.fill") { SettingsView() }
        }
        .tint(.primary)
    }
}

func card<V: View>(@ViewBuilder _ content: () -> V) -> some View {
    VStack(alignment: .leading, spacing: 10) { content() }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
}

struct HomeView: View {
    @EnvironmentObject var store: MailStore
    @AppStorage("providerChoice") private var providerChoice: ProviderChoice = .auto
    @AppStorage("autoRefresh") private var autoRefresh = false
    @State private var customPrefix = ""
    @State private var copied = false
    @State private var copiedCode = ""
    @State private var now = Date()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    emailCard
                    warningCard
                    inboxCard
                    historyCard
                }
                .padding()
            }
            .background(Color(.systemBackground))
            .navigationTitle("临时邮箱")
            .refreshable { await store.refresh() }
            .task {
                if store.mailbox == nil {
                    await store.generate(choice: providerChoice)
                } else {
                    await store.refresh()
                }
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 5_000_000_000)
                    now = Date()
                    if autoRefresh { await store.refresh() }
                }
            }
        }
    }

    // MARK: 邮箱卡

    var emailCard: some View {
        card {
            HStack {
                Text(store.statusText).font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                if store.loading { ProgressView() }
            }
            Text(store.mailbox?.address ?? "生成中…")
                .font(.system(.title3, design: .monospaced).weight(.semibold))
                .textSelection(.enabled)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            HStack(spacing: 8) {
                if let box = store.mailbox {
                    Label(box.expired ? "可能已过期" : "约 \(remainingText(box)) 后过期",
                          systemImage: box.expired ? "exclamationmark.triangle.fill" : "clock")
                        .font(.caption)
                        .foregroundStyle(box.expired ? .red : .secondary)
                }
                if !store.sourceNote.isEmpty {
                    Text(store.sourceNote).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if let t = store.lastUpdated {
                    Text("上次更新 \(timeText(t))").font(.caption).foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 10) {
                Button {
                    if let addr = store.mailbox?.address {
                        UIPasteboard.general.string = addr
                        copied = true
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        Task { try? await Task.sleep(nanoseconds: 1_500_000_000); copied = false }
                    }
                } label: {
                    Label(copied ? "已复制" : "复制邮箱", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                Button {
                    Task { await store.generate(choice: providerChoice) }
                } label: {
                    Label("换一个", systemImage: "arrow.triangle.2.circlepath")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            HStack(spacing: 10) {
                TextField("自定义前缀（至少3位）", text: $customPrefix)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                Button("应用") {
                    Task { await store.setCustomPrefix(customPrefix) }
                }
                .buttonStyle(.bordered)
                .disabled(customPrefix.count < 3)
            }
        }
    }

    var warningCard: some View {
        card {
            Label("重要账号勿绑", systemImage: "exclamationmark.shield.fill")
                .font(.headline).foregroundStyle(.orange)
            Text("临时邮箱是公开的一次性地址，任何人猜到地址都可能看到邮件，也容易被网站封禁。只适合注册小号收验证码，不要绑重要账号、不要收敏感信息。")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    // MARK: 收件箱

    var inboxCard: some View {
        card {
            HStack {
                Text("收件箱").font(.headline)
                if store.unreadCount > 0 {
                    Text("\(store.unreadCount) 未读")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8).padding(.vertical, 2)
                        .background(Color.red.opacity(0.15), in: Capsule())
                        .foregroundStyle(.red)
                }
                Spacer()
                Text(autoRefresh ? "每5秒自动刷新" : "手动刷新")
                    .font(.caption).foregroundStyle(.secondary)
                Button {
                    Task { await store.refresh() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
            }
            if store.mails.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "tray").font(.largeTitle).foregroundStyle(.secondary)
                    Text("暂无邮件，用上面的邮箱去注册，验证码会自动出现在这里")
                        .font(.caption).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            } else {
                ForEach(store.mails) { mail in
                    NavigationLink {
                        MailDetailView(mailID: mail.id)
                    } label: {
                        mailRow(mail)
                    }
                    .buttonStyle(.plain)
                    if mail.id != store.mails.last?.id { Divider() }
                }
            }
        }
    }

    func mailRow(_ mail: MailItem) -> some View {
        HStack(alignment: .top, spacing: 10) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: mail.isRead ? "envelope.open" : "envelope.fill")
                    .foregroundStyle(mail.isRead ? Color.secondary : Color.blue)
                    .font(.title3)
                if store.newMailIDs.contains(mail.id) || !mail.isRead {
                    Circle().fill(.red).frame(width: 9, height: 9).offset(x: 4, y: -4)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(mail.from.isEmpty ? "未知发件人" : mail.from)
                        .font(.subheadline.weight(mail.isRead ? .regular : .semibold))
                        .lineLimit(1)
                    Spacer()
                    Text(mail.dateText).font(.caption).foregroundStyle(.secondary)
                }
                Text(mail.subject).font(.subheadline).lineLimit(1)
                if !mail.excerpt.isEmpty {
                    Text(mail.excerpt).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                if let code = mail.code {
                    Button {
                        UIPasteboard.general.string = code
                        copiedCode = code
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    } label: {
                        HStack(spacing: 6) {
                            Text("验证码").font(.caption)
                            Text(code).font(.system(.body, design: .monospaced).weight(.bold))
                            Image(systemName: copiedCode == code ? "checkmark" : "doc.on.doc")
                                .font(.caption)
                        }
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Color.orange.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    // MARK: 历史邮箱

    var historyCard: some View {
        card {
            Text("历史邮箱").font(.headline)
            if store.history.isEmpty {
                Text("暂无历史记录").font(.caption).foregroundStyle(.secondary)
            } else {
                ForEach(store.history) { rec in
                    Button {
                        Task { await store.switchTo(rec) }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: rec.address == store.mailbox?.address ? "envelope.fill" : "envelope")
                                .foregroundStyle(rec.address == store.mailbox?.address ? .blue : .secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(rec.address)
                                    .font(.system(.subheadline, design: .monospaced))
                                    .lineLimit(1)
                                Text("\(rec.provider == "guerrilla" ? "Guerrilla" : "mail.tm") · \(rec.expired ? "可能已过期" : "有效期内")")
                                    .font(.caption).foregroundStyle(rec.expired ? .red : .secondary)
                            }
                            Spacer()
                            if rec.address == store.mailbox?.address {
                                Text("当前").font(.caption.weight(.semibold)).foregroundStyle(.blue)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if rec.id != store.history.last?.id { Divider() }
                }
            }
        }
    }

    func remainingText(_ box: MailboxRecord) -> String {
        let diff = box.expiresAt - now.timeIntervalSince1970
        let secs = diff.isFinite ? Int(min(max(diff, 0), 86400 * 365)) : 0
        if secs <= 0 { return "0分钟" }
        if secs >= 3600 { return "\(secs / 3600)小时\((secs % 3600) / 60)分" }
        return "\(max(1, secs / 60))分钟"
    }

    func timeText(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f.string(from: d)
    }
}

// MARK: - 邮件详情

struct MailDetailView: View {
    @EnvironmentObject var store: MailStore
    var mailID: String
    @State private var detail: MailItem?
    @State private var copiedCode = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let mail = detail {
                    card {
                        Text(mail.subject).font(.title3.weight(.semibold))
                        Text("发件人：\(mail.from)").font(.caption).foregroundStyle(.secondary)
                        if !mail.dateText.isEmpty {
                            Text("时间：\(mail.dateText)").font(.caption).foregroundStyle(.secondary)
                        }
                        if let code = mail.code {
                            Button {
                                UIPasteboard.general.string = code
                                copiedCode = true
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("验证码").font(.caption).foregroundStyle(.secondary)
                                        Text(code).font(.system(size: 34, weight: .bold, design: .monospaced))
                                            .foregroundStyle(.orange)
                                    }
                                    Spacer()
                                    Label(copiedCode ? "已复制" : "复制", systemImage: copiedCode ? "checkmark" : "doc.on.doc")
                                }
                                .padding(12)
                                .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    card {
                        Text("正文").font(.headline)
                        Text(highlighted(mail.body.isEmpty ? mail.excerpt : mail.body, code: mail.code))
                            .font(.body)
                            .textSelection(.enabled)
                    }
                } else {
                    ProgressView("加载邮件…").frame(maxWidth: .infinity).padding(.top, 60)
                }
            }
            .padding()
        }
        .background(Color(.systemBackground))
        .navigationTitle("邮件详情")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if let item = store.mails.first(where: { $0.id == mailID }) {
                detail = await store.loadBody(for: item)
            } else {
                detail = MailItem(id: mailID, from: "", subject: "邮件已不在收件箱", excerpt: "", dateText: "", timestamp: 0, isRead: true, body: "这封邮件可能已过期或被刷新掉，返回收件箱重新打开。", bodyLoaded: true)
            }
        }
    }

    func highlighted(_ text: String, code: String?) -> AttributedString {
        let body = text.isEmpty ? "（无正文）" : String(text.prefix(30000))
        guard let code, !code.isEmpty, body.contains(code) else { return AttributedString(body) }
        var result = AttributedString()
        var rest = body[...]
        var guardCount = 0
        while guardCount < 50, let range = rest.range(of: code) {
            guardCount += 1
            result += AttributedString(String(rest[..<range.lowerBound]))
            var piece = AttributedString(code)
            piece.foregroundColor = .orange
            piece.font = .system(.body, design: .monospaced).weight(.bold)
            result += piece
            rest = rest[range.upperBound...]
        }
        result += AttributedString(String(rest))
        return result
    }
}

// MARK: - 设置

struct SettingsView: View {
    @EnvironmentObject var store: MailStore
    @AppStorage("themeMode") private var themeMode: ThemeMode = .system
    @AppStorage("providerChoice") private var providerChoice: ProviderChoice = .auto
    @AppStorage("autoRefresh") private var autoRefresh = false
    @State private var confirmClear = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    card {
                        Text("外观").font(.headline)
                        Picker("主题", selection: $themeMode) {
                            ForEach(ThemeMode.allCases, id: \.self) { m in
                                Label(m.label, systemImage: m.icon).tag(m)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                    card {
                        Text("数据源").font(.headline)
                        Picker("数据源", selection: $providerChoice) {
                            ForEach(ProviderChoice.allCases, id: \.self) { p in
                                Text(p.label).tag(p)
                            }
                        }
                        .pickerStyle(.segmented)
                        Text("自动：优先 Guerrilla Mail，失败自动切 mail.tm 备用源。切换后点主页「换一个」生效。")
                            .font(.caption).foregroundStyle(.secondary)
                        Toggle("收件箱每5秒自动刷新", isOn: $autoRefresh)
                    }
                    card {
                        Text("数据").font(.headline)
                        HStack { Text("历史邮箱"); Spacer(); Text("\(store.history.count) 个").foregroundStyle(.secondary) }
                        Button("清空历史邮箱", role: .destructive) { confirmClear = true }
                    }
                    card {
                        Text("作者").font(.headline)
                        Link(destination: URL(string: "https://github.com/jdjdjdjdde752-lgtm")!) {
                            HStack(spacing: 14) {
                                Image("AuthorAvatar").resizable().scaledToFill()
                                    .frame(width: 56, height: 56).clipShape(Circle())
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("小杜").font(.title3.weight(.semibold)).foregroundStyle(.blue)
                                    Text("github.com/jdjdjdjdde752-lgtm").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.secondary)
                            }
                        }
                    }
                    card {
                        Text("关于").font(.headline)
                        HStack { Text("版本"); Spacer(); Text("1.0.5").foregroundStyle(.secondary) }
                        Text("临时邮箱数据源：Guerrilla Mail 公开 API（主），mail.tm（备用）。临时邮箱是公开的一次性地址，邮件可能被他人看到、地址易被网站封禁，重要账号请勿绑定。Guerrilla 地址约 1 小时过期，过期后点「换一个」重新生成。")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding()
            }
            .background(Color(.systemBackground))
            .navigationTitle("设置")
            .confirmationDialog("清空全部历史邮箱？", isPresented: $confirmClear) {
                Button("清空", role: .destructive) { store.clearHistory() }
            }
        }
    }
}
