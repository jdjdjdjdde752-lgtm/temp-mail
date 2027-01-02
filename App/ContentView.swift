import SwiftUI
import UIKit

struct ContentView: View {
    @EnvironmentObject var store: MailStore
    @EnvironmentObject var language: LanguageManager
    @AppStorage("hasSeenOnboarding") private var hasSeenOnboarding = false
    @State private var showOnboarding = false

    var body: some View {
        let l = language.l10n
        TabView {
            Tab(store.unreadCount > 0 ? "\(l.home) (\(store.unreadCount))" : l.home,
                systemImage: "envelope.fill") { HomeView() }
            Tab(l.settings, systemImage: "gearshape.fill") { SettingsView() }
        }
        .tint(.primary)
        .onAppear {
            if !hasSeenOnboarding { showOnboarding = true }
        }
        .fullScreenCover(isPresented: $showOnboarding) {
            OnboardingView {
                hasSeenOnboarding = true
                showOnboarding = false
            }
        }
    }
}

func card<V: View>(@ViewBuilder _ content: () -> V) -> some View {
    VStack(alignment: .leading, spacing: 10) { content() }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
}

// MARK: - 首次使用教程

struct OnboardingView: View {
    @EnvironmentObject var language: LanguageManager
    var onFinish: () -> Void
    @State private var page = 0

    private struct Page {
        let icon: String
        let color: Color
        let title: String
        let body: String
    }

    var body: some View {
        let l = language.l10n
        let pages = [
            Page(icon: "envelope.fill", color: .blue,
                 title: l.onboarding1Title, body: l.onboarding1Body),
            Page(icon: "arrow.clockwise", color: .teal,
                 title: l.onboarding2Title, body: l.onboarding2Body),
            Page(icon: "number.square.fill", color: .orange,
                 title: l.onboarding3Title, body: l.onboarding3Body),
            Page(icon: "exclamationmark.shield.fill", color: .red,
                 title: l.onboarding4Title, body: l.onboarding4Body)
        ]
        ZStack {
            LinearGradient(colors: [Color.blue.opacity(0.18), Color(.systemBackground),
                                    Color.orange.opacity(0.14)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
            VStack(spacing: 8) {
                HStack {
                    Spacer()
                    Button(l.skip) { onFinish() }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 20)
                        .padding(.top, 12)
                }
                TabView(selection: $page) {
                    ForEach(Array(pages.enumerated()), id: \.offset) { index, p in
                        VStack(spacing: 22) {
                            Image(systemName: p.icon)
                                .font(.system(size: 64))
                                .foregroundStyle(p.color)
                                .frame(width: 132, height: 132)
                                .glassEffect(.regular, in: Circle())
                            Text(p.title)
                                .font(.title.weight(.bold))
                                .multilineTextAlignment(.center)
                            Text(p.body)
                                .font(.body)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(28)
                        .frame(maxWidth: .infinity)
                        .glassEffect(.regular, in: .rect(cornerRadius: 32))
                        .padding(.horizontal, 24)
                        .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .always))
                .animation(.easeInOut(duration: 0.3), value: page)

                Button {
                    if page < pages.count - 1 {
                        withAnimation(.easeInOut(duration: 0.3)) { page += 1 }
                    } else {
                        onFinish()
                    }
                } label: {
                    Text(page < pages.count - 1 ? l.next : l.startUsing)
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .padding(.horizontal, 24)
                .padding(.bottom, 28)
            }
        }
    }
}

// MARK: - 主页

struct HomeView: View {
    @EnvironmentObject var store: MailStore
    @EnvironmentObject var language: LanguageManager
    @AppStorage("providerChoice") private var providerChoice: ProviderChoice = .auto
    // 主人亲定：默认手动刷新，绝不改回默认自动刷新。
    @AppStorage("autoRefresh") private var autoRefresh = false
    @State private var customPrefix = ""
    @State private var copied = false
    @State private var copiedCode = ""
    @State private var now = Date()

    var body: some View {
        let l = language.l10n
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    emailCard(l)
                    warningCard(l)
                    inboxCard(l)
                    historyCard(l)
                }
                .padding()
            }
            .background(Color(.systemBackground))
            .navigationTitle(l.appTitle)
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

    func emailCard(_ l: L10n) -> some View {
        card {
            HStack {
                Text(store.status.text(l)).font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                if store.loading { ProgressView() }
            }
            Text(store.mailbox?.address ?? l.generatingAddress)
                .font(.system(.title3, design: .monospaced).weight(.semibold))
                .textSelection(.enabled)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            HStack(spacing: 8) {
                if let box = store.mailbox {
                    Label(box.expired ? l.maybeExpired : l.expiresIn(remainingText(box, l)),
                          systemImage: box.expired ? "exclamationmark.triangle.fill" : "clock")
                        .font(.caption)
                        .foregroundStyle(box.expired ? .red : .secondary)
                }
                if store.sourceNote != .none {
                    Text(store.sourceNote.text(l)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if let t = store.lastUpdated {
                    Text(l.lastUpdated(timeText(t))).font(.caption).foregroundStyle(.secondary)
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
                    Label(copied ? l.copied : l.copyEmail, systemImage: copied ? "checkmark" : "doc.on.doc")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                Button {
                    Task { await store.generate(choice: providerChoice) }
                } label: {
                    Label(l.newAddress, systemImage: "arrow.triangle.2.circlepath")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            HStack(spacing: 10) {
                TextField(l.customPrefixPlaceholder, text: $customPrefix)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                Button(l.apply) {
                    Task { await store.setCustomPrefix(customPrefix) }
                }
                .buttonStyle(.bordered)
                .disabled(customPrefix.count < 3)
            }
        }
    }

    func warningCard(_ l: L10n) -> some View {
        card {
            Label(l.warningTitle, systemImage: "exclamationmark.shield.fill")
                .font(.headline).foregroundStyle(.orange)
            Text(l.warningBody)
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    // MARK: 收件箱

    func inboxCard(_ l: L10n) -> some View {
        card {
            HStack {
                Text(l.inbox).font(.headline)
                if store.unreadCount > 0 {
                    Text(l.unread(store.unreadCount))
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8).padding(.vertical, 2)
                        .background(Color.red.opacity(0.15), in: Capsule())
                        .foregroundStyle(.red)
                }
                Spacer()
                Text(autoRefresh ? l.autoRefresh5s : l.manualRefresh)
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
                    Text(l.emptyInbox)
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
                        mailRow(mail, l)
                    }
                    .buttonStyle(.plain)
                    if mail.id != store.mails.last?.id { Divider() }
                }
            }
        }
    }

    func mailRow(_ mail: MailItem, _ l: L10n) -> some View {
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
                    Text(mail.from.isEmpty ? l.unknownSender : mail.from)
                        .font(.subheadline.weight(mail.isRead ? .regular : .semibold))
                        .lineLimit(1)
                    Spacer()
                    Text(mail.dateText).font(.caption).foregroundStyle(.secondary)
                }
                Text(mail.subject.isEmpty ? l.noSubject : mail.subject)
                    .font(.subheadline).lineLimit(1)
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
                            Text(l.code).font(.caption)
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

    func historyCard(_ l: L10n) -> some View {
        card {
            Text(l.history).font(.headline)
            if store.history.isEmpty {
                Text(l.noHistory).font(.caption).foregroundStyle(.secondary)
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
                                Text("\(rec.provider == "guerrilla" ? "Guerrilla" : "mail.tm") · \(rec.expired ? l.maybeExpired : l.valid)")
                                    .font(.caption).foregroundStyle(rec.expired ? .red : .secondary)
                            }
                            Spacer()
                            if rec.address == store.mailbox?.address {
                                Text(l.current).font(.caption.weight(.semibold)).foregroundStyle(.blue)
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

    func remainingText(_ box: MailboxRecord, _ l: L10n) -> String {
        let diff = box.expiresAt - now.timeIntervalSince1970
        let secs = diff.isFinite ? Int(min(max(diff, 0), 86400 * 365)) : 0
        if secs <= 0 { return l.zeroMinutes }
        if secs >= 3600 { return l.hoursMinutes(secs / 3600, (secs % 3600) / 60) }
        return l.minutes(max(1, secs / 60))
    }

    func timeText(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f.string(from: d)
    }
}

// MARK: - 邮件详情（主题/正文保持原文）

struct MailDetailView: View {
    @EnvironmentObject var store: MailStore
    @EnvironmentObject var language: LanguageManager
    var mailID: String
    @State private var detail: MailItem?
    @State private var missing = false
    @State private var copiedCode = false

    var body: some View {
        let l = language.l10n
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let mail = detail {
                    card {
                        Text(mail.subject.isEmpty ? l.noSubject : mail.subject)
                            .font(.title3.weight(.semibold))
                        Text(l.sender(mail.from.isEmpty ? l.unknownSender : mail.from))
                            .font(.caption).foregroundStyle(.secondary)
                        if !mail.dateText.isEmpty {
                            Text(l.time(mail.dateText)).font(.caption).foregroundStyle(.secondary)
                        }
                        if let code = mail.code {
                            Button {
                                UIPasteboard.general.string = code
                                copiedCode = true
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(l.code).font(.caption).foregroundStyle(.secondary)
                                        Text(code).font(.system(size: 34, weight: .bold, design: .monospaced))
                                            .foregroundStyle(.orange)
                                    }
                                    Spacer()
                                    Label(copiedCode ? l.copied : l.copy,
                                          systemImage: copiedCode ? "checkmark" : "doc.on.doc")
                                }
                                .padding(12)
                                .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    card {
                        Text(l.body).font(.headline)
                        Text(highlighted(bodyText(mail, l), code: mail.code))
                            .font(.body)
                            .textSelection(.enabled)
                    }
                } else if missing {
                    card {
                        Text(l.mailGoneTitle).font(.title3.weight(.semibold))
                        Text(l.mailGoneBody).font(.caption).foregroundStyle(.secondary)
                    }
                } else {
                    ProgressView(l.loadingMail).frame(maxWidth: .infinity).padding(.top, 60)
                }
            }
            .padding()
        }
        .background(Color(.systemBackground))
        .navigationTitle(l.mailDetail)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if let item = store.mails.first(where: { $0.id == mailID }) {
                detail = await store.loadBody(for: item)
            } else {
                missing = true
            }
        }
    }

    func bodyText(_ mail: MailItem, _ l: L10n) -> String {
        let text = mail.body.isEmpty ? mail.excerpt : mail.body
        if text.isEmpty { return mail.bodyLoaded ? l.noBody : l.loadFailedBody }
        return text
    }

    func highlighted(_ text: String, code: String?) -> AttributedString {
        let body = String(text.prefix(30000))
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
    @EnvironmentObject var language: LanguageManager
    @AppStorage("themeMode") private var themeMode: ThemeMode = .system
    @AppStorage("providerChoice") private var providerChoice: ProviderChoice = .auto
    // 主人亲定：默认手动刷新，绝不改回默认自动刷新。
    @AppStorage("autoRefresh") private var autoRefresh = false
    @State private var confirmClear = false
    @State private var showTutorial = false

    var body: some View {
        let l = language.l10n
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    card {
                        Text(l.language).font(.headline)
                        ForEach(AppLanguage.allCases) { option in
                            Button {
                                language.mode = option
                            } label: {
                                HStack {
                                    Text(option == .system
                                         ? "\(l.followSystem) (\(language.systemLanguageName))"
                                         : option.nativeName)
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    if language.mode == option {
                                        Image(systemName: "checkmark")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.blue)
                                    }
                                }
                                .contentShape(Rectangle())
                                .padding(.vertical, 4)
                            }
                            .buttonStyle(.plain)
                            if option != AppLanguage.allCases.last { Divider() }
                        }
                    }
                    card {
                        Text(l.appearance).font(.headline)
                        Picker(l.theme, selection: $themeMode) {
                            ForEach(ThemeMode.allCases, id: \.self) { m in
                                Label(m.label(l), systemImage: m.icon).tag(m)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                    card {
                        Text(l.dataSource).font(.headline)
                        Picker(l.dataSource, selection: $providerChoice) {
                            ForEach(ProviderChoice.allCases, id: \.self) { p in
                                Text(p.label(l)).tag(p)
                            }
                        }
                        .pickerStyle(.segmented)
                        Text(l.dataSourceNote)
                            .font(.caption).foregroundStyle(.secondary)
                        Toggle(l.autoRefreshToggle, isOn: $autoRefresh)
                    }
                    card {
                        Text(l.tutorial).font(.headline)
                        Text(l.tutorialNote).font(.caption).foregroundStyle(.secondary)
                        Button {
                            showTutorial = true
                        } label: {
                            Label(l.tutorial, systemImage: "play.rectangle.fill")
                        }
                        .buttonStyle(.bordered)
                    }
                    card {
                        Text(l.data).font(.headline)
                        HStack {
                            Text(l.history)
                            Spacer()
                            Text(l.historyCount(store.history.count)).foregroundStyle(.secondary)
                        }
                        Button(l.clearHistory, role: .destructive) { confirmClear = true }
                    }
                    card {
                        Text(l.author).font(.headline)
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
                        Text(l.about).font(.headline)
                        HStack { Text(l.version); Spacer(); Text("1.0.8").foregroundStyle(.secondary) }
                        Text(l.aboutBody)
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding()
            }
            .background(Color(.systemBackground))
            .navigationTitle(l.settings)
            .confirmationDialog(l.clearHistoryConfirm, isPresented: $confirmClear) {
                Button(l.clear, role: .destructive) { store.clearHistory() }
                Button(l.cancel, role: .cancel) {}
            }
            .fullScreenCover(isPresented: $showTutorial) {
                OnboardingView { showTutorial = false }
            }
        }
    }
}
