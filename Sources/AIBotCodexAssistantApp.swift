import AppKit
import Darwin
import SwiftUI
import UniformTypeIdentifiers

@main
struct AIBotCodexAssistantApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var viewModel = AssistantViewModel()
    @StateObject private var panel = PanelWindowManager.shared

    var body: some Scene {
        WindowGroup {
            AssistantView(viewModel: viewModel, panel: panel)
                .background(WindowAccessor { window in panel.attach(window) })
        }
        .defaultSize(width: PanelWindowManager.expandedSize.width, height: PanelWindowManager.expandedSize.height)
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .newItem) { }
            CommandMenu(viewModel.text("Enemies 模型", "Enemies Models")) {
                ForEach(Array(viewModel.models.prefix(9).enumerated()), id: \.element.id) { index, model in
                    Button(model.name) { viewModel.selectedModelID = model.id }
                        .disabled(viewModel.hasChatSession)
                        .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
                }
            }
        }

        MenuBarExtra("Codex with OpenAI's Enemies", systemImage: viewModel.taskPhase.systemImage) {
            Button(panel.isCollapsed ? viewModel.text("展开侧栏", "Expand sidebar") : viewModel.text("显示侧栏", "Show sidebar")) {
                panel.expandAndActivate()
            }
            Button(viewModel.text("收起为状态浮窗", "Collapse to status window")) {
                panel.collapse()
            }
            Divider()
            Text("\(viewModel.text("状态", "Status"))：\(viewModel.taskPhase.title(language: viewModel.language))")
            Text("\(viewModel.text("模型", "Model"))：\(viewModel.selectedModel.name)")
            Divider()
            Button(viewModel.text("退出补充模型助手", "Quit supplemental model assistant")) {
                NSApp.terminate(nil)
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
    }
}

enum TaskPhase: String {
    case idle
    case running
    case awaitingApproval
    case completed
    case failed

    var title: String {
        switch self {
        case .idle: return "就绪"
        case .running: return "任务进行中"
        case .awaitingApproval: return "待授权"
        case .completed: return "已完成"
        case .failed: return "执行失败"
        }
    }

    func title(language: AppLanguage) -> String {
        switch self {
        case .idle: return language.text("就绪", "Ready")
        case .running: return language.text("任务进行中", "Running")
        case .awaitingApproval: return language.text("待授权", "Approval needed")
        case .completed: return language.text("已完成", "Completed")
        case .failed: return language.text("执行失败", "Failed")
        }
    }

    var systemImage: String {
        switch self {
        case .idle: return "sparkles"
        case .running: return "bolt.horizontal.circle.fill"
        case .awaitingApproval: return "hand.raised.circle.fill"
        case .completed: return "checkmark.circle.fill"
        case .failed: return "exclamationmark.triangle.fill"
        }
    }

    var color: Color {
        switch self {
        case .idle: return PaperPalette.muted
        case .running: return PaperPalette.accent
        case .awaitingApproval: return PaperPalette.warning
        case .completed: return PaperPalette.success
        case .failed: return PaperPalette.danger
        }
    }
}

enum PaperPalette {
    static let background = Color(hex: "F7F3EC")
    static let surface = Color(hex: "FCFAF6")
    static let surfaceRaised = Color(hex: "FFFDFA")
    static let ink = Color(hex: "29241F")
    static let muted = Color(hex: "756D63")
    static let faint = Color(hex: "9B9185")
    static let line = Color(hex: "DED5C9")
    static let lineStrong = Color(hex: "CFC3B5")
    static let accent = Color(hex: "C96645")
    static let accentPressed = Color(hex: "B95739")
    static let accentSoft = Color(hex: "F2E2D8")
    static let success = Color(hex: "5E7C68")
    static let warning = Color(hex: "A76F35")
    static let danger = Color(hex: "B85245")
}

@MainActor
final class PanelWindowManager: ObservableObject {
    static let shared = PanelWindowManager()
    static let expandedSize = NSSize(width: 430, height: 688)
    static let collapsedSize = NSSize(width: 78, height: 126)

    @Published private(set) var isCollapsed = false
    private weak var window: NSWindow?
    private var attached = false

    func attach(_ window: NSWindow) {
        self.window = window
        guard !attached else { return }
        attached = true
        // A borderless NSWindow cannot reliably become the key window, leaving
        // native text controls visible but unable to receive keyboard focus.
        // A transparent full-size titlebar keeps the same chrome-free appearance
        // while retaining AppKit's normal key-window and first-responder behavior.
        window.styleMask.remove(.borderless)
        window.styleMask.insert(.titled)
        window.styleMask.insert(.fullSizeContentView)
        window.styleMask.insert(.resizable)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.isMovableByWindowBackground = false
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.standardWindowButton(.closeButton)?.isHidden = true
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        window.isReleasedWhenClosed = false
        position(size: Self.expandedSize, animated: false)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func toggle() {
        isCollapsed ? expandAndActivate() : collapse()
    }

    func collapse() {
        guard !isCollapsed else { return }
        isCollapsed = true
        position(size: Self.collapsedSize, animated: true)
    }

    func expandAndActivate() {
        isCollapsed = false
        position(size: Self.expandedSize, animated: true)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    private func position(size: NSSize, animated: Bool) {
        guard let window else { return }
        let screen = window.screen ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        let margin: CGFloat = 10
        let fittedHeight = min(size.height, visible.height - margin * 2)
        let frame = NSRect(
            x: visible.maxX - size.width - margin,
            y: visible.midY - fittedHeight / 2,
            width: size.width,
            height: fittedHeight
        )
        window.setFrame(frame, display: true, animate: animated)
    }
}

struct WindowAccessor: NSViewRepresentable {
    let onResolve: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            if let window = view.window { onResolve(window) }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            if let window = nsView.window { onResolve(window) }
        }
    }
}

private final class TaskTextView: NSTextView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(self)
        super.mouseDown(with: event)
    }
}

struct NativeTaskEditor: NSViewRepresentable {
    @Binding var text: String

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: NativeTaskEditor

        init(parent: NativeTaskEditor) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView,
                  parent.text != textView.string else { return }
            parent.text = textView.string
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true

        let textView = TaskTextView(frame: .zero)
        textView.delegate = context.coordinator
        textView.isEditable = true
        textView.isSelectable = true
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.drawsBackground = false
        textView.font = .systemFont(ofSize: 12.5)
        textView.textColor = NSColor(calibratedRed: 41 / 255, green: 36 / 255, blue: 31 / 255, alpha: 1)
        textView.insertionPointColor = NSColor(calibratedRed: 201 / 255, green: 102 / 255, blue: 69 / 255, alpha: 1)
        textView.textContainerInset = NSSize(width: 5, height: 7)
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = true
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        textView.string = text
        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = scrollView.documentView as? NSTextView,
              textView.string != text else { return }
        textView.string = text
        textView.setSelectedRange(NSRange(location: text.utf16.count, length: 0))
    }
}

@MainActor
final class AssistantViewModel: ObservableObject {
    @Published var models: [AssistantModel] = AssistantModel.builtIns
    @Published var providerProfiles: [ModelProviderProfile] = [.defaultValue]
    @Published var selectedModelID = AssistantModel.defaultModel.id {
        didSet {
            defaults.set(selectedModelID, forKey: selectedModelKey)
            refreshActiveConnection()
        }
    }
    @Published var reasoningEffort: ReasoningEffort = .medium {
        didSet { defaults.set(reasoningEffort.rawValue, forKey: reasoningEffortKey) }
    }
    @Published var providerSettings: ProviderSettings = .defaultValue {
        didSet {
            if let data = try? JSONEncoder().encode(providerSettings) {
                defaults.set(data, forKey: providerSettingsKey)
            }
        }
    }
    @Published var language: AppLanguage = .chinese {
        didSet { defaults.set(language.rawValue, forKey: languageKey) }
    }
    @Published var tokenStatistics = TokenUsageStatistics()
    @Published var lastTokenUsage = TokenUsage()
    @Published var workspacePath = ""
    @Published var prompt = ""
    @Published var output = ""
    @Published var attachments: [TaskAttachment] = []
    @Published var status = "准备好作为 Codex 官方模型的补充使用"
    @Published var taskPhase: TaskPhase = .idle
    @Published var isRunning = false
    @Published var isPreparing = false
    @Published var errorMessage: String?
    @Published var recentWorkspaces: [String] = []
    @Published var inheritCodexPlugins = true {
        didSet { defaults.set(inheritCodexPlugins, forKey: pluginKey) }
    }
    @Published var installedPlugins: [InstalledPlugin] = []
    @Published var installedSkills: [InstalledSkill] = []
    @Published var selectedPluginIDs: Set<String> = [] {
        didSet { defaults.set(Array(selectedPluginIDs).sorted(), forKey: selectedPluginsKey) }
    }
    @Published var isLibraryLoading = false
    @Published var chatMessages: [ChatMessage] = []
    @Published var chatApprovals: [AppServerApprovalRequest] = []
    @Published var chatScrollRevision = 0
    @Published var chatSessionModelName = ""

    private var runningProcess: Process?
    private var appServerClient: CodexAppServerClient?
    private var chatThreadID: String?
    private var chatTurnID: String?
    private var pendingChatTurn: PendingChatTurn?
    private var activeChatAttachmentDirectory: String?
    private var activeAssistantMessageID: UUID?
    private var libraryRefreshTask: Task<Void, Never>?
    private var cachedAPIKey: String?
    private var cachedAPIKeys: [String: String] = [:]
    private var stdoutJSONBuffer = ""
    private var currentTaskUsage = TokenUsage()
    private var cancellationRequested = false
    private let defaults = UserDefaults.standard
    private let recentKey = "recent-workspaces"
    private let lastWorkspaceKey = "last-workspace"
    private let customModelsKey = "custom-models-v3"
    private let customModelsV12Key = "custom-models-v12"
    private let providerProfilesKey = "model-providers-v12"
    private let selectedModelKey = "selected-model-v3"
    private let reasoningEffortKey = "reasoning-effort-v6"
    private let pluginKey = "inherit-codex-plugins-v3"
    private let selectedPluginsKey = "selected-codex-plugins-v4"
    private let pluginLibraryCacheKey = "plugin-library-cache-v9"
    private let skillLibraryCacheKey = "skill-library-cache-v9"
    private let libraryCacheDateKey = "library-cache-date-v9"
    private let providerSettingsKey = "provider-settings-v10"
    private let languageKey = "app-language-v10"
    private let tokenStatisticsKey = "token-statistics-v10"

    init() {
        var legacyProvider = ProviderSettings.defaultValue
        if let data = defaults.data(forKey: providerSettingsKey),
           let savedProvider = try? JSONDecoder().decode(ProviderSettings.self, from: data) {
            legacyProvider = savedProvider
        }
        if let data = defaults.data(forKey: providerProfilesKey),
           let savedProfiles = try? JSONDecoder().decode([ModelProviderProfile].self, from: data),
           !savedProfiles.isEmpty {
            providerProfiles = savedProfiles
        } else {
            providerProfiles = [ModelProviderProfile(
                id: ModelProviderProfile.defaultProfileID,
                providerID: legacyProvider.providerID,
                displayName: legacyProvider.displayName,
                baseURL: legacyProvider.baseURL,
                accentHex: "C96645",
                symbolName: "network",
                isBuiltIn: true
            )]
        }

        let storedModelsData = defaults.data(forKey: customModelsV12Key)
            ?? defaults.data(forKey: customModelsKey)
        if let storedModelsData,
           let custom = try? JSONDecoder().decode([AssistantModel].self, from: storedModelsData) {
            let migrated = custom.filter { !$0.isBuiltIn }.map { stored -> AssistantModel in
                var model = stored
                if model.apiModelID == nil { model.apiModelID = stored.id }
                if model.providerProfileID == nil {
                    model.providerProfileID = ModelProviderProfile.defaultProfileID
                }
                return model
            }
            models += migrated
        }

        let legacyKey = SecureAPIKeyStore.load()
            ?? ProcessInfo.processInfo.environment[CodexInvocation.apiKeyEnvironmentName]
        for provider in providerProfiles {
            if let key = SecureAPIKeyStore.load(account: provider.keychainAccount) {
                cachedAPIKeys[provider.id] = key
            } else if provider.id == ModelProviderProfile.defaultProfileID, let legacyKey {
                cachedAPIKeys[provider.id] = legacyKey
                try? SecureAPIKeyStore.save(legacyKey, account: provider.keychainAccount)
            }
        }

        let savedModel = defaults.string(forKey: selectedModelKey)
        selectedModelID = models.contains(where: { $0.id == savedModel })
            ? (savedModel ?? AssistantModel.defaultModel.id)
            : AssistantModel.defaultModel.id
        if let savedEffort = defaults.string(forKey: reasoningEffortKey),
           let effort = ReasoningEffort(rawValue: savedEffort) {
            reasoningEffort = effort
        }
        refreshActiveConnection()
        if let savedLanguage = defaults.string(forKey: languageKey),
           let savedLanguage = AppLanguage(rawValue: savedLanguage) {
            language = savedLanguage
        }
        status = text(
            "准备好作为 Codex 官方模型的补充使用",
            "Ready as a supplement to official Codex models"
        )
        if let data = defaults.data(forKey: tokenStatisticsKey),
           let savedStatistics = try? JSONDecoder().decode(TokenUsageStatistics.self, from: data) {
            tokenStatistics = savedStatistics
        }
        recentWorkspaces = defaults.stringArray(forKey: recentKey) ?? []
        workspacePath = defaults.string(forKey: lastWorkspaceKey) ?? recentWorkspaces.first ?? ""
        if defaults.object(forKey: pluginKey) != nil {
            inheritCodexPlugins = defaults.bool(forKey: pluginKey)
        }
        selectedPluginIDs = Set(defaults.stringArray(forKey: selectedPluginsKey) ?? [])
        saveProviderProfiles()
        saveCustomModels()
        loadCachedCodexLibrary()
        scheduleInitialLibraryRefresh()
    }

    var selectedModel: AssistantModel {
        models.first(where: { $0.id == selectedModelID }) ?? AssistantModel.defaultModel
    }

    var selectedProviderProfile: ModelProviderProfile {
        provider(for: selectedModel)
    }

    var hasChatSession: Bool {
        appServerClient != nil || !chatMessages.isEmpty
    }

    func text(_ chinese: String, _ english: String) -> String {
        language.text(chinese, english)
    }

    var settingsAPIKey: String { cachedAPIKey ?? "" }

    func provider(for model: AssistantModel) -> ModelProviderProfile {
        providerProfiles.first(where: { $0.id == model.resolvedProviderProfileID })
            ?? providerProfiles.first
            ?? .defaultValue
    }

    func apiKey(for providerID: String) -> String {
        cachedAPIKeys[providerID] ?? ""
    }

    func hasAPIKey(for providerID: String) -> Bool {
        !(cachedAPIKeys[providerID] ?? "").isEmpty
    }

    func modelCount(for providerID: String) -> Int {
        models.filter { $0.resolvedProviderProfileID == providerID }.count
    }

    private func refreshActiveConnection() {
        guard !providerProfiles.isEmpty else { return }
        let model = selectedModel
        let provider = provider(for: model)
        providerSettings = provider.runtimeSettings(modelID: model.runtimeModelID)
        cachedAPIKey = cachedAPIKeys[provider.id]
    }

    func applySettings(
        providerID: String,
        displayName: String,
        baseURL: String,
        apiKey: String,
        modelID: String,
        language: AppLanguage
    ) async -> String? {
        self.language = language
        if let error = await saveProviderProfile(
            existingID: selectedProviderProfile.id,
            providerID: providerID,
            displayName: displayName,
            baseURL: baseURL,
            apiKey: apiKey
        ) {
            return error
        }
        let targetProviderID = selectedProviderProfile.id
        let cleanModelID = modelID.trimmingCharacters(in: .whitespacesAndNewlines)
        if let existing = models.first(where: {
            $0.resolvedProviderProfileID == targetProviderID &&
            $0.runtimeModelID.caseInsensitiveCompare(cleanModelID) == .orderedSame
        }) {
            selectedModelID = existing.id
        } else if let error = saveModel(
            existingID: nil,
            apiModelID: cleanModelID,
            name: cleanModelID.split(separator: "/").last.map(String.init) ?? cleanModelID,
            vendor: displayName,
            detail: text("自定义模型", "Custom model"),
            providerProfileID: targetProviderID
        ) {
            return error
        }
        status = text("设置已保存；后续任务将使用新的独立连接配置", "Settings saved; future tasks will use the new isolated connection")
        return nil
    }

    func saveProviderProfile(
        existingID: String?,
        providerID: String,
        displayName: String,
        baseURL: String,
        apiKey: String
    ) async -> String? {
        let cleanProviderID = providerID.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanBaseURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let validProviderCharacters = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_-"))
        guard !cleanProviderID.isEmpty,
              cleanProviderID.unicodeScalars.allSatisfy({ validProviderCharacters.contains($0) }) else {
            return text(
                "渠道 ID 只能包含字母、数字、下划线和连字符。",
                "Channel ID may contain only letters, numbers, underscores, and hyphens."
            )
        }
        guard !providerProfiles.contains(where: {
            $0.id != existingID && $0.providerID.caseInsensitiveCompare(cleanProviderID) == .orderedSame
        }) else {
            return text("这个渠道 ID 已经存在。", "This channel ID already exists.")
        }
        guard let url = URL(string: cleanBaseURL),
              ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              url.host != nil else {
            return text("请输入有效的 HTTP 或 HTTPS Base URL。", "Enter a valid HTTP or HTTPS Base URL.")
        }

        let profileID = existingID ?? "provider-\(UUID().uuidString.lowercased())"
        let cleanAPIKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let account = "provider.\(profileID)"
        let keychainError = await Task.detached(priority: .userInitiated) { () -> String? in
            do {
                try SecureAPIKeyStore.save(cleanAPIKey, account: account)
                return nil
            } catch {
                return error.localizedDescription
            }
        }.value
        if let keychainError {
            return text("无法保存 API Key：\(keychainError)", "Could not save API Key: \(keychainError)")
        }

        if let existingID, let index = providerProfiles.firstIndex(where: { $0.id == existingID }) {
            providerProfiles[index].providerID = cleanProviderID
            providerProfiles[index].displayName = cleanName.isEmpty ? cleanProviderID : cleanName
            providerProfiles[index].baseURL = cleanBaseURL
        } else {
            providerProfiles.append(ModelProviderProfile(
                id: profileID,
                providerID: cleanProviderID,
                displayName: cleanName.isEmpty ? cleanProviderID : cleanName,
                baseURL: cleanBaseURL,
                accentHex: "7C3AED",
                symbolName: "point.3.connected.trianglepath.dotted",
                isBuiltIn: false
            ))
        }
        if cleanAPIKey.isEmpty {
            cachedAPIKeys.removeValue(forKey: profileID)
        } else {
            cachedAPIKeys[profileID] = cleanAPIKey
        }
        saveProviderProfiles()
        refreshActiveConnection()
        return nil
    }

    func deleteProviderProfile(_ profileID: String) async -> String? {
        guard let profile = providerProfiles.first(where: { $0.id == profileID }), !profile.isBuiltIn else {
            return text("默认渠道不能删除。", "The default channel cannot be deleted.")
        }
        let keychainError = await Task.detached(priority: .userInitiated) { () -> String? in
            do {
                try SecureAPIKeyStore.delete(account: profile.keychainAccount)
                return nil
            } catch {
                return error.localizedDescription
            }
        }.value
        if let keychainError {
            return text("无法删除渠道凭据：\(keychainError)", "Could not delete channel credentials: \(keychainError)")
        }
        let removedModelIDs = Set(models.filter {
            !$0.isBuiltIn && $0.resolvedProviderProfileID == profileID
        }.map(\.id))
        models.removeAll { removedModelIDs.contains($0.id) }
        providerProfiles.removeAll { $0.id == profileID }
        cachedAPIKeys.removeValue(forKey: profileID)
        if removedModelIDs.contains(selectedModelID) {
            selectedModelID = AssistantModel.defaultModel.id
        }
        saveProviderProfiles()
        saveCustomModels()
        refreshActiveConnection()
        return nil
    }

    @discardableResult
    func saveModel(
        existingID: String?,
        apiModelID: String,
        name: String,
        vendor: String,
        detail: String,
        providerProfileID: String
    ) -> String? {
        let cleanModelID = apiModelID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanModelID.isEmpty, !cleanModelID.contains(where: { $0.isWhitespace }) else {
            return text("Model ID 不能为空或包含空格。", "Model ID cannot be empty or contain spaces.")
        }
        guard providerProfiles.contains(where: { $0.id == providerProfileID }) else {
            return text("请选择有效的模型渠道。", "Choose a valid model channel.")
        }
        guard !models.contains(where: {
            $0.id != existingID &&
            $0.resolvedProviderProfileID == providerProfileID &&
            $0.runtimeModelID.caseInsensitiveCompare(cleanModelID) == .orderedSame
        }) else {
            return text("该渠道下已经存在这个 Model ID。", "This Model ID already exists in the selected channel.")
        }

        if let existingID, let index = models.firstIndex(where: { $0.id == existingID }) {
            guard !models[index].isBuiltIn else {
                return text("内置模型不可编辑。", "Built-in models cannot be edited.")
            }
            models[index].apiModelID = cleanModelID
            models[index].providerProfileID = providerProfileID
            models[index].name = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? (cleanModelID.split(separator: "/").last.map(String.init) ?? cleanModelID)
                : name.trimmingCharacters(in: .whitespacesAndNewlines)
            models[index].shortName = models[index].name
            models[index].vendor = vendor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? providerProfiles.first(where: { $0.id == providerProfileID })?.displayName ?? text("自定义", "Custom")
                : vendor.trimmingCharacters(in: .whitespacesAndNewlines)
            models[index].detail = detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? text("自定义模型", "Custom model")
                : detail.trimmingCharacters(in: .whitespacesAndNewlines)
            selectedModelID = existingID
        } else {
            var model = AssistantModel.custom(
                id: cleanModelID,
                name: name,
                vendor: vendor,
                providerProfileID: providerProfileID
            )
            model.detail = detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? text("自定义模型", "Custom model")
                : detail.trimmingCharacters(in: .whitespacesAndNewlines)
            models.append(model)
            selectedModelID = model.id
        }
        saveCustomModels()
        refreshActiveConnection()
        return nil
    }

    func deleteModel(_ modelID: String) {
        guard let model = models.first(where: { $0.id == modelID }), !model.isBuiltIn else { return }
        models.removeAll { $0.id == modelID }
        if selectedModelID == modelID { selectedModelID = AssistantModel.defaultModel.id }
        saveCustomModels()
        refreshActiveConnection()
    }

    func resetTokenStatistics() {
        tokenStatistics = TokenUsageStatistics()
        lastTokenUsage = TokenUsage()
        defaults.removeObject(forKey: tokenStatisticsKey)
    }

    var workspaceName: String {
        guard !workspacePath.isEmpty else { return text("选择任务文件夹", "Choose task folder") }
        return URL(fileURLWithPath: workspacePath).lastPathComponent
    }

    var pluginSelectionSummary: String {
        if isLibraryLoading { return text("正在读取…", "Loading…") }
        if selectedPluginIDs.isEmpty {
            return text(
                "自动匹配 · \(installedPlugins.filter(\.enabled).count) 个可用",
                "Auto · \(installedPlugins.filter(\.enabled).count) available"
            )
        }
        return text("已选 \(selectedPluginIDs.count) 个", "\(selectedPluginIDs.count) selected")
    }

    var activeSkillQuery: String? {
        guard inheritCodexPlugins else { return nil }
        guard let dollar = prompt.lastIndex(of: "$") else { return nil }
        let queryStart = prompt.index(after: dollar)
        let suffix = String(prompt[queryStart...])
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_:")).union(.nonBaseCharacters)
        guard suffix.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }
        if dollar > prompt.startIndex {
            let previous = prompt[prompt.index(before: dollar)]
            guard previous.isWhitespace || previous.isNewline else { return nil }
        }
        return suffix
    }

    var filteredSkills: [InstalledSkill] {
        guard let query = activeSkillQuery else { return [] }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return installedSkills }
        return installedSkills.filter {
            $0.name.localizedCaseInsensitiveContains(trimmed) ||
            $0.description.localizedCaseInsensitiveContains(trimmed)
        }
    }

    private func loadCachedCodexLibrary() {
        if let pluginData = defaults.data(forKey: pluginLibraryCacheKey),
           let cachedPlugins = try? JSONDecoder().decode([InstalledPlugin].self, from: pluginData) {
            installedPlugins = cachedPlugins
        }
        if let skillData = defaults.data(forKey: skillLibraryCacheKey),
           let cachedSkills = try? JSONDecoder().decode([InstalledSkill].self, from: skillData) {
            installedSkills = cachedSkills
        }
    }

    private func scheduleInitialLibraryRefresh() {
        let cacheDate = defaults.object(forKey: libraryCacheDateKey) as? Date
        let cacheIsFresh = cacheDate.map { Date().timeIntervalSince($0) < 15 * 60 } ?? false
        guard !cacheIsFresh || installedPlugins.isEmpty || installedSkills.isEmpty else { return }
        libraryRefreshTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled else { return }
            self?.refreshCodexLibrary()
        }
    }

    func refreshCodexLibrary() {
        guard !isLibraryLoading else { return }
        isLibraryLoading = true
        libraryRefreshTask?.cancel()
        libraryRefreshTask = Task { [weak self] in
            let library = await Task.detached(priority: .utility) { CodexLibrary.discover() }.value
            guard let self, !Task.isCancelled else { return }
            installedPlugins = library.0
            installedSkills = library.1
            let validIDs = Set(installedPlugins.map(\.id))
            selectedPluginIDs = selectedPluginIDs.intersection(validIDs)
            if let data = try? JSONEncoder().encode(installedPlugins) {
                defaults.set(data, forKey: pluginLibraryCacheKey)
            }
            if let data = try? JSONEncoder().encode(installedSkills) {
                defaults.set(data, forKey: skillLibraryCacheKey)
            }
            defaults.set(Date(), forKey: libraryCacheDateKey)
            isLibraryLoading = false
            libraryRefreshTask = nil
        }
    }

    func togglePlugin(_ pluginID: String) {
        if selectedPluginIDs.contains(pluginID) {
            selectedPluginIDs.remove(pluginID)
        } else {
            selectedPluginIDs.insert(pluginID)
        }
    }

    func clearPluginSelection() {
        selectedPluginIDs.removeAll()
    }

    func insertSkill(_ skill: InstalledSkill) {
        guard let dollar = prompt.lastIndex(of: "$") else {
            prompt += (prompt.isEmpty ? "" : " ") + skill.invocation + " "
            return
        }
        prompt.replaceSubrange(dollar..<prompt.endIndex, with: skill.invocation + " ")
    }

    func addCustomModel(
        id: String,
        name: String,
        vendor: String,
        providerProfileID: String? = nil
    ) -> String? {
        saveModel(
            existingID: nil,
            apiModelID: id,
            name: name,
            vendor: vendor,
            detail: text("自定义模型", "Custom model"),
            providerProfileID: providerProfileID ?? selectedProviderProfile.id
        )
    }

    func deleteSelectedCustomModel() {
        deleteModel(selectedModelID)
    }

    private func saveCustomModels() {
        let custom = models.filter { !$0.isBuiltIn }
        if let data = try? JSONEncoder().encode(custom) {
            defaults.set(data, forKey: customModelsV12Key)
        }
    }

    private func saveProviderProfiles() {
        if let data = try? JSONEncoder().encode(providerProfiles) {
            defaults.set(data, forKey: providerProfilesKey)
        }
    }

    func chooseWorkspace() {
        let panel = NSOpenPanel()
        panel.title = text("选择第三方模型要操作的任务文件夹", "Choose the task folder for the third-party model")
        panel.prompt = text("选择", "Choose")
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        if !workspacePath.isEmpty { panel.directoryURL = URL(fileURLWithPath: workspacePath) }
        panel.begin { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor in self?.setWorkspace(url.path) }
        }
    }

    func chooseAttachments() {
        let panel = NSOpenPanel()
        panel.title = text("添加任务附件", "Add task attachments")
        panel.prompt = text("添加", "Add")
        panel.message = text(
            "支持 PDF、Word、PowerPoint、表格、文本和常见图片格式",
            "Supports PDF, Word, PowerPoint, spreadsheets, text, and common images"
        )
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = true
        panel.canCreateDirectories = false
        panel.allowedContentTypes = supportedAttachmentTypes
        panel.begin { [weak self] response in
            guard response == .OK else { return }
            Task { @MainActor in self?.addAttachments(panel.urls) }
        }
    }

    func removeAttachment(_ attachment: TaskAttachment) {
        attachments.removeAll { $0.id == attachment.id }
    }

    func addAttachments(_ urls: [URL]) {
        var rejected: [String] = []
        for url in urls {
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory),
                  !isDirectory.boolValue,
                  isSupportedAttachment(url) else {
                rejected.append(url.lastPathComponent)
                continue
            }
            guard !attachments.contains(where: { $0.sourceURL.standardizedFileURL == url.standardizedFileURL }) else {
                continue
            }
            let values = try? url.resourceValues(forKeys: [.fileSizeKey, .fileAllocatedSizeKey])
            let byteCount = Int64(values?.fileSize ?? values?.fileAllocatedSize ?? 0)
            let type = UTType(filenameExtension: url.pathExtension)
            attachments.append(TaskAttachment(
                sourceURL: url,
                byteCount: byteCount,
                isImage: type?.conforms(to: .image) == true
            ))
        }
        if !rejected.isEmpty {
            errorMessage = text(
                "以下文件格式暂不支持：\(rejected.joined(separator: "、"))",
                "Unsupported file types: \(rejected.joined(separator: ", "))"
            )
        }
    }

    private var supportedAttachmentTypes: [UTType] {
        let extensions = [
            "pdf", "doc", "docx", "ppt", "pptx", "xls", "xlsx",
            "txt", "md", "rtf", "csv", "json", "html", "xml",
            "png", "jpg", "jpeg", "gif", "heic", "webp", "tif", "tiff", "bmp", "svg"
        ]
        return extensions.compactMap { UTType(filenameExtension: $0) }
    }

    private func isSupportedAttachment(_ url: URL) -> Bool {
        supportedAttachmentTypes.contains { allowed in
            guard let candidate = UTType(filenameExtension: url.pathExtension) else { return false }
            return candidate.conforms(to: allowed) || allowed.conforms(to: candidate)
        }
    }

    func setWorkspace(_ path: String) {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else {
            errorMessage = text("所选路径不是有效文件夹。", "The selected path is not a valid folder.")
            return
        }
        workspacePath = path
        recentWorkspaces.removeAll { $0 == path }
        recentWorkspaces.insert(path, at: 0)
        recentWorkspaces = Array(recentWorkspaces.prefix(8))
        defaults.set(path, forKey: lastWorkspaceKey)
        defaults.set(recentWorkspaces, forKey: recentKey)
    }

    func acceptDrop(_ providers: [NSItemProvider]) -> Bool {
        let matching = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard !matching.isEmpty else { return false }
        for provider in matching {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { [weak self] item, _ in
                let url: URL?
                if let data = item as? Data {
                    url = URL(dataRepresentation: data, relativeTo: nil)
                } else {
                    url = item as? URL
                }
                guard let url else { return }
                Task { @MainActor in
                    var isDirectory: ObjCBool = false
                    if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue {
                        self?.setWorkspace(url.path)
                    } else {
                        self?.addAttachments([url])
                    }
                }
            }
        }
        return true
    }

    func sendChatMessage() {
        guard !isRunning, !isPreparing else { return }
        guard validateInputs(requirePrompt: true) else { return }
        guard inheritCodexPlugins else {
            errorMessage = text(
                "插件内多轮对话需要开启“使用 Codex 插件”。关闭时仍可使用单次执行。",
                "In-app multi-turn chat requires Use Codex plugins. One-shot tasks still work when it is off."
            )
            return
        }
        guard FileManager.default.isExecutableFile(atPath: CodexInvocation.executablePath) else {
            errorMessage = text("没有找到 Codex CLI：", "Codex CLI was not found: ") + CodexInvocation.executablePath
            return
        }

        isPreparing = true
        status = attachments.isEmpty
            ? text("正在准备对话…", "Preparing chat…")
            : text("正在安全准备 \(attachments.count) 个附件…", "Preparing \(attachments.count) attachments securely…")
        let rawPrompt = prompt
        let attachmentSnapshot = attachments
        let knownKey = cachedAPIKey
        let allowLegacyKeyFallback = selectedProviderProfile.id == ModelProviderProfile.defaultProfileID
        let selectedPluginSnapshot = Array(selectedPluginIDs)
        Task { [weak self] in
            let preparation: (String?, PreparedAttachmentBundle?, String?) = await Task.detached(priority: .userInitiated) {
                let key = knownKey ?? (allowLegacyKeyFallback ? Self.resolveAPIKeyOffMain() : nil)
                guard let key, !key.isEmpty else { return (nil, nil, nil) }
                do {
                    return (key, Optional(try AttachmentStager.prepare(attachmentSnapshot)), Optional<String>.none)
                } catch {
                    return (key, Optional<PreparedAttachmentBundle>.none, error.localizedDescription)
                }
            }.value
            guard let self else { return }
            isPreparing = false
            guard let apiKey = preparation.0, !apiKey.isEmpty else {
                errorMessage = text(
                    "没有检测到 API Key。请在设置中填写，或继续使用 launchctl setenv。",
                    "No API Key detected. Add one in Settings or continue using launchctl setenv."
                )
                status = text("缺少 API Key", "API Key missing")
                return
            }
            guard let attachmentBundle = preparation.1 else {
                errorMessage = preparation.2 ?? text("附件准备失败。", "Could not prepare attachments.")
                status = text("附件准备失败", "Attachment preparation failed")
                return
            }
            cachedAPIKey = apiKey
            cachedAPIKeys[selectedProviderProfile.id] = apiKey
            let preparedPrompt = CodexInvocation.composePrompt(
                rawPrompt,
                selectedPluginIDs: selectedPluginSnapshot,
                attachments: attachmentBundle.items
            )
            let attachmentLabel = attachmentBundle.items.isEmpty
                ? ""
                : "\n\n" + text(
                    "附件：" + attachmentBundle.items.map(\.displayName).joined(separator: "、"),
                    "Attachments: " + attachmentBundle.items.map(\.displayName).joined(separator: ", ")
                )
            chatMessages.append(ChatMessage(role: .user, text: rawPrompt + attachmentLabel))
            chatScrollRevision += 1
            prompt = ""
            attachments = []
            pendingChatTurn = PendingChatTurn(
                prompt: rawPrompt,
                preparedPrompt: preparedPrompt,
                attachmentBundle: attachmentBundle
            )
            currentTaskUsage = TokenUsage()
            lastTokenUsage = TokenUsage()
            activeAssistantMessageID = nil
            cancellationRequested = false
            isRunning = true
            taskPhase = .running

            if let threadID = chatThreadID, let client = appServerClient {
                startPendingChatTurn(client: client, threadID: threadID)
            } else {
                startChatServer(apiKey: apiKey)
            }
        }
    }

    private func startChatServer(apiKey: String) {
        let client = CodexAppServerClient()
        client.onEvent = { [weak self] event in self?.handleAppServerEvent(event) }
        appServerClient = client
        chatSessionModelName = "\(selectedModel.name) · \(reasoningEffort.displayName(language: language))"
        status = text("正在连接插件内对话引擎…", "Connecting the in-app conversation engine…")
        do {
            try client.start(configuration: CodexAppServerConfiguration(
                modelID: selectedModel.runtimeModelID,
                workspace: workspacePath,
                reasoningEffort: reasoningEffort,
                provider: providerSettings,
                apiKey: apiKey
            ))
        } catch {
            failChat(text("无法启动插件内对话：", "Could not start in-app chat: ") + error.localizedDescription)
        }
    }

    private func startPendingChatTurn(client: CodexAppServerClient, threadID: String) {
        guard let pendingChatTurn else { return }
        activeChatAttachmentDirectory = pendingChatTurn.attachmentBundle.directoryPath
        status = text(
            "\(chatSessionModelName) 正在回复…",
            "\(chatSessionModelName) is responding…"
        )
        do {
            try client.startTurn(
                threadID: threadID,
                text: pendingChatTurn.preparedPrompt,
                imagePaths: pendingChatTurn.attachmentBundle.imagePaths,
                attachmentDirectory: pendingChatTurn.attachmentBundle.directoryPath
            )
            self.pendingChatTurn = nil
        } catch {
            failChat(text("无法发送消息：", "Could not send message: ") + error.localizedDescription)
        }
    }

    private func handleAppServerEvent(_ event: CodexAppServerEvent) {
        switch event {
        case .ready:
            status = text("正在创建临时对话…", "Creating an ephemeral conversation…")
            do { try appServerClient?.startThread() }
            catch { failChat(error.localizedDescription) }
        case .threadStarted(let id):
            chatThreadID = id
            guard let client = appServerClient else { return }
            startPendingChatTurn(client: client, threadID: id)
        case .turnStarted(let id):
            chatTurnID = id
        case .agentDelta(let delta):
            appendAssistantDelta(delta)
        case .agentMessage(let text):
            finalizeAssistantMessage(text)
        case .toolActivity(let id, let title, let detail, let completed):
            updateToolActivity(id: id, title: title, detail: detail, completed: completed)
        case .tokenUsage(let usage):
            currentTaskUsage = usage
            lastTokenUsage = usage
        case .approval(let approval):
            chatApprovals.append(approval)
            chatScrollRevision += 1
            taskPhase = .awaitingApproval
            status = text("等待你的授权决定", "Waiting for your approval")
        case .turnCompleted(let completionStatus, let error):
            completeChatTurn(status: completionStatus, error: error)
        case .failure(let message):
            failChat(message)
        case .terminated(let code):
            if isRunning {
                failChat(text("对话引擎意外退出，代码：\(code)", "Conversation engine exited unexpectedly: \(code)"))
            }
        }
    }

    private func appendAssistantDelta(_ delta: String) {
        if let activeAssistantMessageID,
           let index = chatMessages.firstIndex(where: { $0.id == activeAssistantMessageID }) {
            chatMessages[index].text += delta
        } else {
            let message = ChatMessage(role: .assistant, text: delta, isComplete: false)
            activeAssistantMessageID = message.id
            chatMessages.append(message)
        }
        chatScrollRevision += 1
    }

    private func finalizeAssistantMessage(_ text: String) {
        if let activeAssistantMessageID,
           let index = chatMessages.firstIndex(where: { $0.id == activeAssistantMessageID }) {
            if chatMessages[index].text.isEmpty || !text.hasPrefix(chatMessages[index].text) {
                chatMessages[index].text = text
            }
            chatMessages[index].isComplete = true
        } else if !text.isEmpty {
            let message = ChatMessage(role: .assistant, text: text)
            activeAssistantMessageID = message.id
            chatMessages.append(message)
        }
        chatScrollRevision += 1
    }

    private func updateToolActivity(id: String, title: String, detail: String?, completed: Bool) {
        let body = detail.map { "\(title)\n\($0)" } ?? title
        if let index = chatMessages.firstIndex(where: { $0.toolID == id }) {
            chatMessages[index].text = body
            chatMessages[index].isComplete = completed
        } else {
            chatMessages.append(ChatMessage(
                role: .tool,
                text: body,
                toolID: id,
                isComplete: completed
            ))
        }
        chatScrollRevision += 1
    }

    private func completeChatTurn(status completionStatus: String, error: String?) {
        if let activeAssistantMessageID,
           let index = chatMessages.firstIndex(where: { $0.id == activeAssistantMessageID }) {
            chatMessages[index].isComplete = true
        }
        if let error, !error.isEmpty {
            chatMessages.append(ChatMessage(role: .system, text: error))
        }
        commitCurrentTokenUsage()
        cleanupChatAttachments()
        chatTurnID = nil
        activeAssistantMessageID = nil
        isRunning = false
        cancellationRequested = false
        chatApprovals.removeAll()
        if completionStatus == "failed" {
            taskPhase = .failed
            status = text("本轮对话失败", "This turn failed")
        } else if completionStatus == "interrupted" {
            taskPhase = .idle
            status = text("已停止本轮回复，可以继续对话", "Turn stopped; you can continue chatting")
        } else {
            taskPhase = .completed
            status = text(
                "本轮完成；可继续追问，官方 Codex 聊天未改变",
                "Turn completed; continue chatting. Official Codex history is unchanged"
            )
        }
        chatScrollRevision += 1
    }

    private func failChat(_ message: String) {
        chatMessages.append(ChatMessage(role: .system, text: message))
        cleanupChatAttachments()
        if let directory = pendingChatTurn?.attachmentBundle.directoryPath {
            try? FileManager.default.removeItem(atPath: directory)
        }
        pendingChatTurn = nil
        chatTurnID = nil
        activeAssistantMessageID = nil
        isRunning = false
        isPreparing = false
        taskPhase = .failed
        status = text("插件内对话失败", "In-app chat failed")
        errorMessage = message
        chatScrollRevision += 1
    }

    func resolveApproval(_ approval: AppServerApprovalRequest, decision: String) {
        do {
            try appServerClient?.respond(to: approval, decision: decision)
            chatApprovals.removeAll { $0.id == approval.id }
            let result = decision == "decline" || decision == "cancel"
                ? text("已拒绝授权", "Approval declined")
                : (decision == "acceptForSession"
                   ? text("本次对话内已授权", "Approved for this conversation")
                   : text("已授权一次", "Approved once"))
            chatMessages.append(ChatMessage(role: .tool, text: result))
            if chatApprovals.isEmpty {
                taskPhase = .running
                status = text("已提交授权，继续运行…", "Approval submitted; continuing…")
            }
            chatScrollRevision += 1
        } catch {
            errorMessage = text("无法提交授权：", "Could not submit approval: ") + error.localizedDescription
        }
    }

    func startNewChat() {
        appServerClient?.stop()
        appServerClient = nil
        cleanupChatAttachments()
        if let directory = pendingChatTurn?.attachmentBundle.directoryPath {
            try? FileManager.default.removeItem(atPath: directory)
        }
        pendingChatTurn = nil
        chatThreadID = nil
        chatTurnID = nil
        activeAssistantMessageID = nil
        chatMessages = []
        chatApprovals = []
        chatSessionModelName = ""
        currentTaskUsage = TokenUsage()
        lastTokenUsage = TokenUsage()
        isRunning = false
        isPreparing = false
        taskPhase = .idle
        status = text("新对话已就绪", "New conversation ready")
        chatScrollRevision += 1
    }

    private func cleanupChatAttachments() {
        if let directory = activeChatAttachmentDirectory {
            try? FileManager.default.removeItem(atPath: directory)
        }
        activeChatAttachmentDirectory = nil
    }

    func runQuickTask() {
        guard !isRunning, !isPreparing else { return }
        guard !hasChatSession else {
            errorMessage = text(
                "当前有一个多轮对话。请先在多轮对话窗口点击“新对话”，再运行单次任务。",
                "A multi-turn conversation is active. Start a new conversation before running a one-shot task."
            )
            return
        }
        guard validateInputs(requirePrompt: true) else { return }
        guard FileManager.default.isExecutableFile(atPath: CodexInvocation.executablePath) else {
            errorMessage = text("没有找到 Codex CLI：", "Codex CLI was not found: ") + CodexInvocation.executablePath
            return
        }

        isPreparing = true
        status = attachments.isEmpty
            ? text("正在准备任务…", "Preparing task…")
            : text("正在安全准备 \(attachments.count) 个附件…", "Preparing \(attachments.count) attachments securely…")
        let knownKey = cachedAPIKey
        let allowLegacyKeyFallback = selectedProviderProfile.id == ModelProviderProfile.defaultProfileID
        let attachmentSnapshot = attachments
        Task { [weak self] in
            let preparation: (String?, PreparedAttachmentBundle?, String?) = await Task.detached(priority: .userInitiated) {
                let key = knownKey ?? (allowLegacyKeyFallback ? Self.resolveAPIKeyOffMain() : nil)
                guard let key, !key.isEmpty else { return (nil, nil, nil) }
                do {
                    return (key, Optional(try AttachmentStager.prepare(attachmentSnapshot)), Optional<String>.none)
                } catch {
                    return (key, Optional<PreparedAttachmentBundle>.none, error.localizedDescription)
                }
            }.value
            guard let self else { return }
            isPreparing = false
            guard let apiKey = preparation.0, !apiKey.isEmpty else {
                errorMessage = text(
                    "没有检测到 API Key。请在设置中填写，或继续使用 launchctl setenv。",
                    "No API Key detected. Add one in Settings or continue using launchctl setenv."
                )
                status = text("缺少 API Key", "API Key missing")
                return
            }
            guard let attachmentBundle = preparation.1 else {
                errorMessage = preparation.2 ?? text("附件准备失败。", "Could not prepare attachments.")
                status = text("附件准备失败", "Attachment preparation failed")
                return
            }
            cachedAPIKey = apiKey
            cachedAPIKeys[selectedProviderProfile.id] = apiKey
            startQuickTask(apiKey: apiKey, attachmentBundle: attachmentBundle)
        }
    }

    private func startQuickTask(apiKey: String, attachmentBundle: PreparedAttachmentBundle) {

        let process = Process()
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        let stdinPipe = Pipe()
        process.executableURL = URL(fileURLWithPath: CodexInvocation.executablePath)
        process.arguments = CodexInvocation.quickArguments(
            modelID: selectedModel.runtimeModelID,
            workspace: workspacePath,
            inheritCodexPlugins: inheritCodexPlugins,
            reasoningEffort: reasoningEffort,
            provider: providerSettings,
            attachmentDirectory: attachmentBundle.directoryPath,
            imagePaths: attachmentBundle.imagePaths
        )
        var environment = ProcessInfo.processInfo.environment
        environment[CodexInvocation.apiKeyEnvironmentName] = apiKey
        process.environment = environment
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        process.standardInput = stdinPipe

        output = ""
        status = inheritCodexPlugins
            ? text(
                "\(selectedModel.name) · \(reasoningEffort.displayName(language: language))推理正在运行，可使用已启用的 Codex 插件…",
                "\(selectedModel.name) · \(reasoningEffort.displayName(language: language)) reasoning is running with enabled Codex plugins…"
            )
            : text(
                "\(selectedModel.name) · \(reasoningEffort.displayName(language: language))推理正在兼容模式运行…",
                "\(selectedModel.name) · \(reasoningEffort.displayName(language: language)) reasoning is running in compatibility mode…"
            )
        taskPhase = .running
        isRunning = true
        cancellationRequested = false
        stdoutJSONBuffer = ""
        currentTaskUsage = TokenUsage()
        lastTokenUsage = TokenUsage()
        runningProcess = process

        let consumeJSONData: (Data) -> Void = { [weak self] data in
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            Task { @MainActor in self?.consumeJSONOutput(text) }
        }
        let appendErrorData: (Data) -> Void = { [weak self] data in
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            Task { @MainActor in self?.appendOutput(text) }
        }
        stdoutPipe.fileHandleForReading.readabilityHandler = { consumeJSONData($0.availableData) }
        stderrPipe.fileHandleForReading.readabilityHandler = { appendErrorData($0.availableData) }
        process.terminationHandler = { [weak self] finished in
            stdoutPipe.fileHandleForReading.readabilityHandler = nil
            stderrPipe.fileHandleForReading.readabilityHandler = nil
            let stdoutTail = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
            let stderrTail = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            if let stagedDirectory = attachmentBundle.directoryPath {
                try? FileManager.default.removeItem(atPath: stagedDirectory)
            }
            Task { @MainActor in
                guard let self else { return }
                if let text = String(data: stdoutTail, encoding: .utf8), !text.isEmpty {
                    self.consumeJSONOutput(text, flush: true)
                } else {
                    self.consumeJSONOutput("", flush: true)
                }
                if let text = String(data: stderrTail, encoding: .utf8), !text.isEmpty {
                    self.appendOutput(text)
                }
                self.commitCurrentTokenUsage()
                self.isRunning = false
                self.runningProcess = nil
                if self.cancellationRequested {
                    self.taskPhase = .idle
                    self.status = self.text("任务已停止", "Task stopped")
                } else if finished.terminationStatus == 0 {
                    self.taskPhase = .completed
                    self.status = self.text(
                        "执行完成；官方 Codex 任务与聊天未改变",
                        "Completed; official Codex tasks and chats are unchanged"
                    )
                } else {
                    self.taskPhase = .failed
                    self.status = self.text(
                        "执行失败，退出码：\(finished.terminationStatus)",
                        "Failed with exit code \(finished.terminationStatus)"
                    )
                }
            }
        }

        do {
            try process.run()
            let taskPrompt = CodexInvocation.composePrompt(
                prompt,
                selectedPluginIDs: inheritCodexPlugins ? Array(selectedPluginIDs) : [],
                attachments: attachmentBundle.items
            )
            stdinPipe.fileHandleForWriting.write(Data(taskPrompt.utf8))
            stdinPipe.fileHandleForWriting.closeFile()
        } catch {
            stdoutPipe.fileHandleForReading.readabilityHandler = nil
            stderrPipe.fileHandleForReading.readabilityHandler = nil
            if let stagedDirectory = attachmentBundle.directoryPath {
                try? FileManager.default.removeItem(atPath: stagedDirectory)
            }
            isRunning = false
            runningProcess = nil
            taskPhase = .failed
            errorMessage = text("无法启动 Codex CLI：", "Could not start Codex CLI: ") + error.localizedDescription
            status = text("启动失败", "Launch failed")
        }
    }

    private func appendOutput(_ text: String) {
        output.append(text)
        let normalized = text.lowercased()
        let approvalSignals = [
            "waiting for approval", "approval required", "requires approval",
            "requesting permission", "authorization required", "待授权", "需要授权", "需要批准"
        ]
        if isRunning && approvalSignals.contains(where: { normalized.contains($0) }) {
            taskPhase = .awaitingApproval
            status = self.text(
                "插件或工具正在等待授权；展开侧栏查看详情",
                "A plugin or tool is awaiting approval; expand the sidebar for details"
            )
        }
    }

    private func consumeJSONOutput(_ text: String, flush: Bool = false) {
        stdoutJSONBuffer.append(text)
        while let newline = stdoutJSONBuffer.firstIndex(of: "\n") {
            let line = String(stdoutJSONBuffer[..<newline])
            stdoutJSONBuffer.removeSubrange(...newline)
            handleJSONLine(line)
        }
        if flush, !stdoutJSONBuffer.isEmpty {
            handleJSONLine(stdoutJSONBuffer)
            stdoutJSONBuffer = ""
        }
    }

    private func handleJSONLine(_ line: String) {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard let event = CodexJSONEventParser.parse(trimmed) else {
            appendOutput(trimmed + "\n")
            return
        }
        if let text = event.displayText, !text.isEmpty {
            appendOutput(text + (text.hasSuffix("\n") ? "" : "\n"))
        }
        if let usage = event.usage {
            currentTaskUsage = usage
            lastTokenUsage = usage
        }
    }

    private func commitCurrentTokenUsage() {
        guard !currentTaskUsage.isEmpty else { return }
        tokenStatistics.record(currentTaskUsage)
        if let data = try? JSONEncoder().encode(tokenStatistics) {
            defaults.set(data, forKey: tokenStatisticsKey)
        }
    }

    func cancelTask() {
        if let process = runningProcess, process.isRunning {
            cancellationRequested = true
            process.interrupt()
            status = text("正在停止…", "Stopping…")
            return
        }
        if let client = appServerClient {
            cancellationRequested = true
            if let chatThreadID, let chatTurnID {
                do {
                    try client.interrupt(threadID: chatThreadID, turnID: chatTurnID)
                    status = text("正在停止本轮回复…", "Stopping this turn…")
                } catch {
                    errorMessage = text("无法停止本轮回复：", "Could not stop this turn: ") + error.localizedDescription
                }
            } else if isRunning {
                client.stop()
                appServerClient = nil
                cleanupChatAttachments()
                if let directory = pendingChatTurn?.attachmentBundle.directoryPath {
                    try? FileManager.default.removeItem(atPath: directory)
                }
                pendingChatTurn = nil
                isRunning = false
                isPreparing = false
                taskPhase = .idle
                status = text("对话连接已停止", "Conversation connection stopped")
            }
            return
        }
    }

    private func validateInputs(requirePrompt: Bool) -> Bool {
        var isDirectory: ObjCBool = false
        guard !workspacePath.isEmpty,
              FileManager.default.fileExists(atPath: workspacePath, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            errorMessage = text("请先选择一个有效的任务文件夹。", "Choose a valid task folder first.")
            return false
        }
        if requirePrompt && prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errorMessage = text("请输入要交给模型执行的任务。", "Enter a task for the model.")
            return false
        }
        return true
    }

    nonisolated private static func resolveAPIKeyOffMain() -> String? {
        if let inherited = ProcessInfo.processInfo.environment[CodexInvocation.apiKeyEnvironmentName], !inherited.isEmpty {
            return inherited
        }
        if let value = runAndReadOffMain(
            "/bin/launchctl",
            ["getenv", CodexInvocation.apiKeyEnvironmentName]
        ), !value.isEmpty {
            return value
        }
        if let session = runAndReadOffMain("/bin/launchctl", ["print", "gui/\(getuid())"]) {
            for line in session.split(separator: "\n") {
                let text = line.trimmingCharacters(in: .whitespaces)
                let prefix = CodexInvocation.apiKeyEnvironmentName + " =>"
                if text.hasPrefix(prefix) {
                    let value = text.replacingOccurrences(of: prefix, with: "")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if !value.isEmpty { return value }
                }
            }
        }
        return nil
    }

    nonisolated private static func runAndReadOffMain(_ executable: String, _ arguments: [String]) -> String? {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardOutput = pipe
        do {
            try process.run()
            process.waitUntilExit()
            return (String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        } catch {
            return nil
        }
    }
}

struct AssistantView: View {
    @ObservedObject var viewModel: AssistantViewModel
    @ObservedObject var panel: PanelWindowManager
    @State private var dropTargeted = false
    @State private var showAddModel = false
    @State private var showPluginPicker = false
    @State private var showSettings = false
    @State private var showChat = false

    var body: some View {
        Group {
            if panel.isCollapsed {
                collapsedView
                    .frame(width: PanelWindowManager.collapsedSize.width, height: PanelWindowManager.collapsedSize.height)
            } else {
                expandedView
                    .frame(width: PanelWindowManager.expandedSize.width, height: PanelWindowManager.expandedSize.height)
            }
        }
        .foregroundStyle(PaperPalette.ink)
        .background(PaperPalette.background)
        .clipShape(RoundedRectangle(cornerRadius: panel.isCollapsed ? 22 : 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: panel.isCollapsed ? 22 : 18, style: .continuous)
                .stroke(PaperPalette.lineStrong.opacity(0.86), lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.11), radius: 22, x: -5, y: 8)
        .alert(
            viewModel.text("操作未完成", "Action not completed"),
            isPresented: Binding(
                get: { viewModel.errorMessage != nil },
                set: { if !$0 { viewModel.errorMessage = nil } }
            )
        ) {
            Button(viewModel.text("知道了", "OK"), role: .cancel) { viewModel.errorMessage = nil }
        } message: {
            Text(viewModel.errorMessage ?? viewModel.text("未知错误", "Unknown error"))
        }
        .overlay {
            if showPluginPicker || showAddModel || showSettings || showChat {
                ZStack {
                    Color.black.opacity(0.10)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            showPluginPicker = false
                            showAddModel = false
                            showSettings = false
                            showChat = false
                        }
                    if showPluginPicker {
                        PluginPickerView(viewModel: viewModel) { showPluginPicker = false }
                            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .stroke(PaperPalette.lineStrong))
                            .shadow(color: Color.black.opacity(0.14), radius: 18, y: 8)
                    }
                    if showAddModel {
                        AddModelView(viewModel: viewModel) { showAddModel = false }
                            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .stroke(PaperPalette.lineStrong))
                            .shadow(color: Color.black.opacity(0.14), radius: 18, y: 8)
                    }
                    if showSettings {
                        SettingsView(viewModel: viewModel) { showSettings = false }
                            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .stroke(PaperPalette.lineStrong))
                            .shadow(color: Color.black.opacity(0.14), radius: 18, y: 8)
                    }
                    if showChat {
                        InAppChatView(viewModel: viewModel) { showChat = false }
                            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .stroke(PaperPalette.lineStrong))
                            .shadow(color: Color.black.opacity(0.14), radius: 18, y: 8)
                    }
                }
            }
        }
    }

    private var collapsedView: some View {
        Button { panel.expandAndActivate() } label: {
            VStack(spacing: 10) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(PaperPalette.faint)
                ZStack {
                    Circle()
                        .fill(viewModel.taskPhase.color.opacity(0.11))
                        .frame(width: 43, height: 43)
                    Circle()
                        .stroke(viewModel.taskPhase.color.opacity(0.25), lineWidth: 1)
                        .frame(width: 43, height: 43)
                    Image(systemName: viewModel.taskPhase.systemImage)
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(viewModel.taskPhase.color)
                }
                Text(viewModel.taskPhase.title(language: viewModel.language))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(viewModel.taskPhase.color)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(viewModel.text("向左展开 Codex with OpenAI's Enemies", "Expand Codex with OpenAI's Enemies to the left"))
    }

    private var expandedView: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(PaperPalette.line).frame(height: 1)
            ScrollView {
                VStack(spacing: 12) {
                    workspaceSection
                    modelSection
                    pluginSection
                    promptSection
                    actions
                    outputSection
                    safetyFooter
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
            }
            .scrollIndicators(.hidden)
        }
        .background(PaperPalette.background)
    }

    private var header: some View {
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(hex: "EFEAE2"))
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .scaledToFit()
                    .padding(3)
            }
            .frame(width: 36, height: 36)

            VStack(alignment: .leading, spacing: 3) {
                Text("Codex with OpenAI's Enemies")
                    .font(.system(size: 17, weight: .semibold, design: .serif))
                    .foregroundStyle(PaperPalette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                HStack(spacing: 5) {
                    Circle().fill(viewModel.taskPhase.color).frame(width: 5, height: 5)
                    Text("\(viewModel.text("Codex 已连接", "Codex connected")) · \(viewModel.taskPhase.title(language: viewModel.language))")
                }
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(PaperPalette.muted)
            }
            Spacer(minLength: 6)
            Button { showSettings = true } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(PaperPalette.muted)
                    .frame(width: 28, height: 28)
                    .background(PaperPalette.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(PaperPalette.line))
            }
            .buttonStyle(.plain)
            .disabled(viewModel.hasChatSession)
            .help(viewModel.hasChatSession
                  ? viewModel.text("请先在多轮对话中点击“新对话”，再修改连接设置", "Start a new conversation before changing connection settings")
                  : viewModel.text("设置", "Settings"))

            Button { NSApp.terminate(nil) } label: {
                Image(systemName: "power")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(PaperPalette.muted)
                    .frame(width: 28, height: 28)
                    .background(PaperPalette.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(PaperPalette.line))
            }
            .buttonStyle(.plain)
            .help(viewModel.text("完全退出 Codex with OpenAI's Enemies", "Quit Codex with OpenAI's Enemies"))

            Button { panel.collapse() } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(PaperPalette.muted)
                    .frame(width: 28, height: 28)
                    .background(PaperPalette.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(PaperPalette.line))
            }
            .buttonStyle(.plain)
            .help(viewModel.text("向右收起为状态浮窗", "Collapse right into the status window"))
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(PaperPalette.surface)
    }

    private var workspaceSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader(viewModel.text("工作目录", "Task folder"), systemImage: "folder")
            HStack(spacing: 7) {
                Button { viewModel.chooseWorkspace() } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "folder")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(PaperPalette.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(viewModel.workspaceName)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(PaperPalette.ink)
                                .lineLimit(1)
                            Text(viewModel.workspacePath.isEmpty
                                 ? viewModel.text("点击选择，或把文件夹拖到这里", "Click to choose, or drop a folder here")
                                 : viewModel.workspacePath)
                                .font(.system(size: 9.5))
                                .foregroundStyle(PaperPalette.muted)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer()
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(PaperPalette.faint)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 42)
                    .background(dropTargeted ? PaperPalette.accentSoft : PaperPalette.surfaceRaised,
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(dropTargeted ? PaperPalette.accent : PaperPalette.line))
                }
                .buttonStyle(.plain)
                .onDrop(of: [UTType.fileURL], isTargeted: $dropTargeted, perform: viewModel.acceptDrop)

                if !viewModel.recentWorkspaces.isEmpty {
                    Menu {
                        ForEach(viewModel.recentWorkspaces, id: \.self) { path in
                            Button(URL(fileURLWithPath: path).lastPathComponent) { viewModel.setWorkspace(path) }
                        }
                    } label: {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(PaperPalette.muted)
                            .frame(width: 34, height: 40)
                            .background(PaperPalette.surfaceRaised, in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(PaperPalette.line))
                    }
                    .menuStyle(.borderlessButton)
                    .frame(width: 36)
                }
            }
        }
        .disabled(viewModel.hasChatSession)
    }

    private var modelSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                sectionHeader(viewModel.text("模型", "Model"), systemImage: "cpu")
                Spacer()
                if !viewModel.selectedModel.isBuiltIn {
                    Button(role: .destructive) { viewModel.deleteSelectedCustomModel() } label: {
                        Image(systemName: "trash").font(.system(size: 10.5))
                    }
                    .buttonStyle(.plain)
                    .help(viewModel.text("删除当前自定义模型", "Delete the selected custom model"))
                }
                Button { showAddModel = true } label: {
                    Label(viewModel.text("新增模型", "Add model"), systemImage: "plus")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(PaperPalette.accent)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 9) {
                Circle()
                    .fill(Color(hex: viewModel.selectedModel.accentHex))
                    .frame(width: 8, height: 8)
                Picker("", selection: $viewModel.selectedModelID) {
                    ForEach(viewModel.models) { model in
                        Text("\(model.name)  ·  \(viewModel.provider(for: model).displayName)").tag(model.id)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 12)
            .frame(height: 38)
            .background(PaperPalette.surfaceRaised, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(PaperPalette.line))

            HStack(spacing: 8) {
                Text(viewModel.selectedModel.runtimeModelID)
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(PaperPalette.muted)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                Text(viewModel.selectedProviderProfile.displayName)
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(PaperPalette.accent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(PaperPalette.accentSoft, in: Capsule())
                Spacer(minLength: 4)
                HStack(spacing: 5) {
                    Image(systemName: "brain.head.profile")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(PaperPalette.accent)
                    Text(viewModel.text("推理强度", "Reasoning"))
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(PaperPalette.muted)
                    Picker(viewModel.text("推理强度", "Reasoning effort"), selection: $viewModel.reasoningEffort) {
                        ForEach(ReasoningEffort.allCases) { effort in
                            Text(effort.displayName(language: viewModel.language)).tag(effort)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 52)
                }
                .padding(.leading, 8)
                .frame(height: 26)
                .background(PaperPalette.surfaceRaised, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(PaperPalette.line))
                .help(viewModel.text(
                    "参考 GPT 的推理强度设置：低、更快；中、均衡；高、更深入",
                    "GPT-style reasoning effort: Low is faster, Medium is balanced, High is deeper"
                ))
            }
            if let note = viewModel.selectedModel.availabilityNote {
                Label(
                    note == "平台 Responses 通道待修复"
                        ? viewModel.text(note, "The provider's Responses endpoint still needs repair")
                        : note,
                    systemImage: "exclamationmark.triangle"
                )
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(PaperPalette.warning)
            }
        }
        .disabled(viewModel.hasChatSession)
    }

    private var pluginSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionHeader(viewModel.text("Codex 插件", "Codex plugins"), systemImage: "puzzlepiece.extension")
            VStack(spacing: 0) {
                Rectangle().fill(PaperPalette.line).frame(height: 1)
                Toggle(isOn: $viewModel.inheritCodexPlugins) {
                    HStack(spacing: 10) {
                        Image(systemName: "puzzlepiece.extension")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(PaperPalette.accent)
                            .frame(width: 20)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(viewModel.text("使用 Codex 插件", "Use Codex plugins"))
                                .font(.system(size: 12, weight: .semibold))
                            Text(viewModel.inheritCodexPlugins
                                 ? viewModel.text("只读继承 Plugins、Skills、MCP 与授权规则", "Read-only inheritance of Plugins, Skills, MCP, and approval rules")
                                 : viewModel.text("兼容模式：不加载用户插件配置", "Compatibility mode: user plugin configuration is not loaded"))
                                .font(.system(size: 9.2))
                                .foregroundStyle(PaperPalette.muted)
                        }
                    }
                }
                .toggleStyle(.switch)
                .tint(PaperPalette.accent)
                .controlSize(.small)
                .padding(.horizontal, 12)
                .frame(height: 44)

                Rectangle().fill(PaperPalette.line).frame(height: 1).padding(.leading, 42)

                Button { showPluginPicker = true } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "square.grid.2x2")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(PaperPalette.accent)
                            .frame(width: 20)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(viewModel.text("选择已安装插件", "Choose installed plugins"))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(PaperPalette.ink)
                            Text(viewModel.pluginSelectionSummary)
                                .font(.system(size: 9.2))
                                .foregroundStyle(PaperPalette.muted)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(PaperPalette.faint)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 42)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!viewModel.inheritCodexPlugins)
                Rectangle().fill(PaperPalette.line).frame(height: 1)
            }
        }
        .disabled(viewModel.hasChatSession)
    }

    private var promptSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionHeader(viewModel.text("任务", "Task"), systemImage: "text.alignleft")
            VStack(spacing: 0) {
                NativeTaskEditor(text: $viewModel.prompt)
                    .padding(.horizontal, 10)
                    .padding(.top, 8)
                    .frame(height: 90)
                    .onDrop(of: [UTType.fileURL], isTargeted: nil, perform: viewModel.acceptDrop)
                    .overlay(alignment: .topLeading) {
                        if viewModel.prompt.isEmpty {
                            Text(viewModel.text("描述要交给补充模型完成的任务…", "Describe the task for the supplemental model…"))
                                .font(.system(size: 12.5))
                                .foregroundStyle(PaperPalette.faint)
                                .padding(.horizontal, 15)
                                .padding(.vertical, 17)
                                .allowsHitTesting(false)
                        }
                    }

                if !viewModel.attachments.isEmpty {
                    Rectangle().fill(PaperPalette.line).frame(height: 1)
                    ScrollView(.horizontal) {
                        HStack(spacing: 6) {
                            ForEach(viewModel.attachments) { attachment in
                                HStack(spacing: 6) {
                                    Image(systemName: attachment.isImage ? "photo" : attachmentIcon(attachment))
                                        .font(.system(size: 9.5, weight: .medium))
                                        .foregroundStyle(PaperPalette.accent)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(attachment.displayName)
                                            .font(.system(size: 9.5, weight: .semibold))
                                            .lineLimit(1)
                                        Text(attachment.formattedSize)
                                            .font(.system(size: 8))
                                            .foregroundStyle(PaperPalette.muted)
                                    }
                                    Button { viewModel.removeAttachment(attachment) } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 10))
                                            .foregroundStyle(PaperPalette.faint)
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(viewModel.isRunning || viewModel.isPreparing)
                                }
                                .padding(.horizontal, 8)
                                .frame(height: 32)
                                .background(PaperPalette.accentSoft.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(PaperPalette.line))
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                    }
                    .scrollIndicators(.hidden)
                }

                Rectangle().fill(PaperPalette.line).frame(height: 1)

                HStack(spacing: 13) {
                    Button { viewModel.chooseAttachments() } label: {
                        Label(viewModel.text("添加附件", "Add files"), systemImage: "paperclip")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(PaperPalette.accent)
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.isRunning || viewModel.isPreparing)

                    Button {
                        if viewModel.activeSkillQuery == nil {
                            viewModel.prompt += (viewModel.prompt.isEmpty || viewModel.prompt.last?.isWhitespace == true) ? "$" : " $"
                        }
                    } label: {
                        Label(viewModel.text("$ 插入 Skill", "$ Insert Skill"), systemImage: "wand.and.stars")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(PaperPalette.accent)
                    }
                    .buttonStyle(.plain)
                    .disabled(!viewModel.inheritCodexPlugins || viewModel.isLibraryLoading)
                    Spacer()
                    Text(viewModel.attachments.isEmpty
                         ? "\(referencedSkillCount) / \(viewModel.installedSkills.count) Skills"
                         : viewModel.text("\(viewModel.attachments.count) 个附件", "\(viewModel.attachments.count) files"))
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(PaperPalette.muted)
                }
                .padding(.horizontal, 12)
                .frame(height: 34)

                if viewModel.activeSkillQuery != nil {
                    Rectangle().fill(PaperPalette.line).frame(height: 1)
                    skillSuggestions
                }
            }
            .background(PaperPalette.surfaceRaised, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .stroke(viewModel.activeSkillQuery == nil ? PaperPalette.line : PaperPalette.accent.opacity(0.72))
            }
        }
    }

    private var skillSuggestions: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(viewModel.activeSkillQuery?.isEmpty == true
                     ? viewModel.text("所有已安装 Skills", "All installed Skills")
                     : viewModel.text("搜索结果", "Search results"))
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(PaperPalette.muted)
                Spacer()
                Text("\(viewModel.filteredSkills.count)")
                    .font(.system(size: 9.5))
                    .foregroundStyle(PaperPalette.muted)
            }
            .padding(.horizontal, 11)
            .padding(.top, 7)

            if viewModel.filteredSkills.isEmpty {
                Text(viewModel.text("没有匹配的 Skill，换一个关键词试试。", "No matching Skill. Try another keyword."))
                    .font(.system(size: 10))
                    .foregroundStyle(PaperPalette.muted)
                    .padding(11)
            } else {
                ScrollView {
                    LazyVStack(spacing: 1) {
                        ForEach(viewModel.filteredSkills) { skill in
                            Button { viewModel.insertSkill(skill) } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "dollarsign.circle")
                                        .foregroundStyle(PaperPalette.accent)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(skill.invocation)
                                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                            .foregroundStyle(PaperPalette.ink)
                                        Text(skill.description)
                                            .font(.system(size: 9))
                                            .foregroundStyle(PaperPalette.muted)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                }
                                .padding(.horizontal, 11)
                                .padding(.vertical, 5)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 148)
            }
        }
        .padding(.bottom, 7)
        .background(PaperPalette.accentSoft.opacity(0.34))
    }

    private var actions: some View {
        HStack(spacing: 9) {
            Button {
                viewModel.isRunning ? viewModel.cancelTask() : viewModel.runQuickTask()
            } label: {
                Label(viewModel.isRunning
                      ? viewModel.text("停止任务", "Stop")
                      : (viewModel.isPreparing ? viewModel.text("准备中…", "Preparing…") : viewModel.text("执行任务", "Run task")),
                      systemImage: viewModel.isRunning ? "stop.fill" : (viewModel.isPreparing ? "hourglass" : "play.fill"))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(PaperPrimaryButtonStyle(color: viewModel.isRunning ? PaperPalette.danger : PaperPalette.accent))
            .disabled(viewModel.isPreparing || (viewModel.hasChatSession && !viewModel.isRunning))

            Button { showChat = true } label: {
                Label(viewModel.text("多轮对话", "Multi-turn chat"), systemImage: "bubble.left.and.bubble.right")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(PaperSecondaryButtonStyle())
            .disabled(viewModel.isPreparing || (viewModel.isRunning && !viewModel.hasChatSession))
            .help(viewModel.text(
                "在当前插件内连续追问、查看工具状态并处理授权；不写入官方 Codex 聊天记录",
                "Continue chatting, inspect tools, and handle approvals in this app; official Codex history is unchanged"
            ))
        }
    }

    private var outputSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Circle().fill(viewModel.taskPhase.color).frame(width: 6, height: 6)
                Text(viewModel.status)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(viewModel.taskPhase.color)
                    .lineLimit(2)
                Spacer()
                if !viewModel.lastTokenUsage.isEmpty {
                    Label(
                        "\(viewModel.lastTokenUsage.totalTokens > 0 ? viewModel.lastTokenUsage.totalTokens : viewModel.lastTokenUsage.inputTokens + viewModel.lastTokenUsage.outputTokens) tokens",
                        systemImage: "number.circle"
                    )
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(PaperPalette.muted)
                }
                if !viewModel.output.isEmpty {
                    Button(viewModel.text("清空", "Clear")) { viewModel.output = "" }
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(PaperPalette.muted)
                        .buttonStyle(.plain)
                }
            }

            ScrollView {
                Text(viewModel.output.isEmpty
                     ? viewModel.text("模型输出和插件状态会显示在这里。", "Model output and plugin status appear here.")
                     : viewModel.output)
                    .font(.system(size: 10.5, design: viewModel.output.isEmpty ? .default : .monospaced))
                    .foregroundStyle(viewModel.output.isEmpty ? PaperPalette.muted : PaperPalette.ink)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 46)
            .overlay(alignment: .bottom) { Rectangle().fill(PaperPalette.line).frame(height: 1) }
        }
    }

    private var safetyFooter: some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark.shield")
                .foregroundStyle(PaperPalette.success)
            Text(viewModel.text(
                "不改全局模型 · 不改 CODEX_HOME · 不重启官方 Codex",
                "No global model changes · No CODEX_HOME changes · No official Codex restart"
            ))
        }
        .font(.system(size: 9, weight: .medium))
        .foregroundStyle(PaperPalette.muted)
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private func sectionHeader(_ title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(PaperPalette.muted)
    }

    private var referencedSkillCount: Int {
        viewModel.installedSkills.reduce(into: 0) { count, skill in
            if viewModel.prompt.localizedCaseInsensitiveContains(skill.invocation) { count += 1 }
        }
    }

    private func attachmentIcon(_ attachment: TaskAttachment) -> String {
        switch attachment.sourceURL.pathExtension.lowercased() {
        case "pdf": return "doc.richtext"
        case "doc", "docx", "rtf": return "doc.text"
        case "ppt", "pptx": return "rectangle.on.rectangle.angled"
        case "xls", "xlsx", "csv": return "tablecells"
        default: return "doc"
        }
    }
}

struct InAppChatView: View {
    @ObservedObject var viewModel: AssistantViewModel
    let onClose: () -> Void
    private let bottomAnchor = "chat-bottom-anchor"

    var body: some View {
        VStack(spacing: 0) {
            chatHeader
            Rectangle().fill(PaperPalette.line).frame(height: 1)
            conversation
        }
        .foregroundStyle(PaperPalette.ink)
        .background(PaperPalette.background)
        .frame(width: 410, height: 648)
    }

    private var chatHeader: some View {
        VStack(spacing: 9) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(PaperPalette.accentSoft)
                    Image(systemName: "bubble.left.and.bubble.right.fill")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(PaperPalette.accent)
                }
                .frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.text("插件内多轮对话", "In-app multi-turn chat"))
                        .font(.system(size: 16, weight: .semibold, design: .serif))
                    Text(viewModel.chatSessionModelName.isEmpty
                         ? "\(viewModel.selectedModel.name) · \(viewModel.reasoningEffort.displayName(language: viewModel.language))"
                         : viewModel.chatSessionModelName)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(PaperPalette.muted)
                        .lineLimit(1)
                }
                Spacer()
                Button { viewModel.startNewChat() } label: {
                    Image(systemName: "plus.bubble")
                        .frame(width: 28, height: 28)
                        .background(PaperPalette.surface, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(PaperPalette.line))
                }
                .buttonStyle(.plain)
                .foregroundStyle(PaperPalette.muted)
                .help(viewModel.text("新对话", "New conversation"))
                Button { onClose() } label: {
                    Image(systemName: "xmark")
                        .frame(width: 28, height: 28)
                        .background(PaperPalette.surface, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(PaperPalette.line))
                }
                .buttonStyle(.plain)
                .foregroundStyle(PaperPalette.muted)
            }

            HStack(spacing: 7) {
                Circle().fill(viewModel.taskPhase.color).frame(width: 6, height: 6)
                Text(viewModel.status)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(viewModel.taskPhase.color)
                    .lineLimit(1)
                Spacer()
                if !viewModel.lastTokenUsage.isEmpty {
                    Label("\(displayTokenTotal) tokens", systemImage: "number.circle")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(PaperPalette.muted)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(PaperPalette.surface)
    }

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 10) {
                    if viewModel.chatMessages.isEmpty {
                        emptyState
                    } else {
                        ForEach(viewModel.chatMessages) { message in
                            ChatMessageRow(message: message, language: viewModel.language)
                        }
                    }
                    ForEach(viewModel.chatApprovals) { approval in
                        ChatApprovalCard(
                            approval: approval,
                            language: viewModel.language,
                            onDecision: { viewModel.resolveApproval(approval, decision: $0) }
                        )
                    }
                    Color.clear.frame(height: 1).id(bottomAnchor)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
            }
            .scrollIndicators(.hidden)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                chatComposer
            }
            .onAppear {
                proxy.scrollTo(bottomAnchor, anchor: .bottom)
            }
            .onChange(of: viewModel.chatScrollRevision) { _ in
                withAnimation(.easeOut(duration: 0.16)) {
                    proxy.scrollTo(bottomAnchor, anchor: .bottom)
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 11) {
            Spacer(minLength: 34)
            ZStack {
                Circle().fill(PaperPalette.accentSoft.opacity(0.75)).frame(width: 58, height: 58)
                Image(systemName: "ellipsis.message")
                    .font(.system(size: 23, weight: .light))
                    .foregroundStyle(PaperPalette.accent)
            }
            Text(viewModel.text("在这里直接连续追问", "Continue the conversation here"))
                .font(.system(size: 15, weight: .semibold, design: .serif))
            Text(viewModel.text(
                "同一临时会话会保留上下文，并显示插件工具、附件、Token 与授权请求。",
                "One ephemeral session keeps context and shows plugin tools, attachments, tokens, and approvals."
            ))
                .font(.system(size: 10.5))
                .foregroundStyle(PaperPalette.muted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 285)
            Label(
                viewModel.text("不会写入官方 Codex 聊天记录", "Not written to official Codex history"),
                systemImage: "checkmark.shield"
            )
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(PaperPalette.success)
            Spacer(minLength: 34)
        }
        .frame(maxWidth: .infinity, minHeight: 260)
    }

    private var chatComposer: some View {
        VStack(spacing: 0) {
            if viewModel.activeSkillQuery != nil {
                chatSkillSuggestions
                Rectangle().fill(PaperPalette.line).frame(height: 1)
            }
            if !viewModel.attachments.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(viewModel.attachments) { attachment in
                            HStack(spacing: 5) {
                                Image(systemName: attachment.isImage ? "photo" : "doc")
                                    .foregroundStyle(PaperPalette.accent)
                                Text(attachment.displayName)
                                    .lineLimit(1)
                                Button { viewModel.removeAttachment(attachment) } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(PaperPalette.faint)
                                }
                                .buttonStyle(.plain)
                                .disabled(viewModel.isRunning || viewModel.isPreparing)
                            }
                            .font(.system(size: 9.5, weight: .medium))
                            .padding(.horizontal, 8)
                            .frame(height: 28)
                            .background(PaperPalette.accentSoft.opacity(0.55), in: RoundedRectangle(cornerRadius: 7))
                            .overlay(RoundedRectangle(cornerRadius: 7).stroke(PaperPalette.line))
                        }
                    }
                    .padding(.horizontal, 13)
                    .padding(.top, 8)
                }
                .scrollIndicators(.hidden)
            }

            NativeTaskEditor(text: $viewModel.prompt)
                .frame(height: 64)
                .padding(.horizontal, 9)
                .padding(.top, 7)
                .onDrop(of: [UTType.fileURL], isTargeted: nil, perform: viewModel.acceptDrop)
                .overlay(alignment: .topLeading) {
                    if viewModel.prompt.isEmpty {
                        Text(viewModel.text("输入消息，继续这个任务…", "Message this task…"))
                            .font(.system(size: 12))
                            .foregroundStyle(PaperPalette.faint)
                            .padding(.horizontal, 15)
                            .padding(.vertical, 17)
                            .allowsHitTesting(false)
                    }
                }

            HStack(spacing: 12) {
                Button { viewModel.chooseAttachments() } label: {
                    Image(systemName: "paperclip")
                }
                .help(viewModel.text("添加附件", "Add attachments"))
                Button {
                    if viewModel.activeSkillQuery == nil {
                        viewModel.prompt += (viewModel.prompt.isEmpty || viewModel.prompt.last?.isWhitespace == true) ? "$" : " $"
                    }
                } label: {
                    Text("$").font(.system(size: 14, weight: .bold, design: .rounded))
                }
                .help(viewModel.text("搜索并插入 Skill", "Search and insert a Skill"))
                .disabled(viewModel.isLibraryLoading)
                Button { } label: {
                    Image(systemName: "puzzlepiece.extension")
                }
                .help(viewModel.text(
                    "当前会话可使用已启用的 Codex 插件；在主界面选择插件",
                    "This conversation can use enabled Codex plugins; choose them from the main view"
                ))
                .disabled(true)
                Spacer()
                if viewModel.isRunning {
                    Button { viewModel.cancelTask() } label: {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(PaperPalette.danger, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .help(viewModel.text("停止本轮回复", "Stop this turn"))
                } else {
                    Button { viewModel.sendChatMessage() } label: {
                        Image(systemName: viewModel.isPreparing ? "hourglass" : "arrow.up")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(canSend ? PaperPalette.accent : PaperPalette.faint, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSend)
                    .keyboardShortcut(.return, modifiers: .command)
                    .help(viewModel.text("发送（⌘↩）", "Send (⌘↩)"))
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(PaperPalette.accent)
            .padding(.horizontal, 14)
            .padding(.bottom, 10)
        }
        .background(PaperPalette.surfaceRaised)
        .overlay(alignment: .top) { Rectangle().fill(PaperPalette.line).frame(height: 1) }
    }

    private var chatSkillSuggestions: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(viewModel.text("Skills", "Skills"))
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(PaperPalette.muted)
                Spacer()
                Text("\(viewModel.filteredSkills.count)")
                    .font(.system(size: 9))
                    .foregroundStyle(PaperPalette.muted)
            }
            .padding(.horizontal, 12)
            .padding(.top, 7)
            if viewModel.filteredSkills.isEmpty {
                Text(viewModel.text("没有匹配的 Skill", "No matching Skill"))
                    .font(.system(size: 10))
                    .foregroundStyle(PaperPalette.muted)
                    .padding(10)
            } else {
                ScrollView {
                    LazyVStack(spacing: 1) {
                        ForEach(viewModel.filteredSkills.prefix(30)) { skill in
                            Button { viewModel.insertSkill(skill) } label: {
                                HStack(spacing: 8) {
                                    Text(skill.invocation)
                                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                    Text(skill.description)
                                        .font(.system(size: 9))
                                        .foregroundStyle(PaperPalette.muted)
                                        .lineLimit(1)
                                    Spacer()
                                }
                                .foregroundStyle(PaperPalette.ink)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 112)
            }
        }
        .padding(.bottom, 6)
        .background(PaperPalette.accentSoft.opacity(0.38))
    }

    private var canSend: Bool {
        !viewModel.isPreparing &&
        !viewModel.isRunning &&
        !viewModel.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var displayTokenTotal: Int {
        viewModel.lastTokenUsage.totalTokens > 0
            ? viewModel.lastTokenUsage.totalTokens
            : viewModel.lastTokenUsage.inputTokens + viewModel.lastTokenUsage.outputTokens
    }
}

private struct ChatMessageRow: View {
    let message: ChatMessage
    let language: AppLanguage

    var body: some View {
        switch message.role {
        case .user:
            HStack {
                Spacer(minLength: 52)
                Text(message.text)
                    .font(.system(size: 11.5))
                    .textSelection(.enabled)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(PaperPalette.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .foregroundStyle(.white)
            }
        case .assistant:
            HStack(alignment: .top, spacing: 8) {
                ZStack {
                    Circle().fill(PaperPalette.accentSoft).frame(width: 25, height: 25)
                    Image(systemName: "sparkles")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(PaperPalette.accent)
                }
                VStack(alignment: .leading, spacing: 5) {
                    Text(message.text.isEmpty ? language.text("正在思考…", "Thinking…") : message.text)
                        .font(.system(size: 11.5))
                        .foregroundStyle(PaperPalette.ink)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if !message.isComplete {
                        ProgressView().controlSize(.mini).tint(PaperPalette.accent)
                    }
                }
                Spacer(minLength: 22)
            }
        case .tool:
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: message.isComplete ? "checkmark.circle" : "gearshape.2")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(message.isComplete ? PaperPalette.success : PaperPalette.warning)
                Text(message.text)
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(PaperPalette.muted)
                    .textSelection(.enabled)
                    .lineLimit(5)
                Spacer()
                if !message.isComplete { ProgressView().controlSize(.mini) }
            }
            .padding(9)
            .background(PaperPalette.surface, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(PaperPalette.line))
        case .system:
            Label(message.text, systemImage: "exclamationmark.circle")
                .font(.system(size: 10))
                .foregroundStyle(PaperPalette.danger)
                .padding(9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PaperPalette.danger.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
        }
    }
}

private struct ChatApprovalCard: View {
    let approval: AppServerApprovalRequest
    let language: AppLanguage
    let onDecision: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "hand.raised.fill")
                    .foregroundStyle(PaperPalette.warning)
                VStack(alignment: .leading, spacing: 2) {
                    Text(language.text("需要授权", "Approval required"))
                        .font(.system(size: 11.5, weight: .semibold))
                    Text(localizedTitle)
                        .font(.system(size: 9.5))
                        .foregroundStyle(PaperPalette.muted)
                }
                Spacer()
            }
            if !approval.detail.isEmpty {
                Text(approval.detail)
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(PaperPalette.ink)
                    .textSelection(.enabled)
                    .lineLimit(7)
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PaperPalette.surfaceRaised, in: RoundedRectangle(cornerRadius: 8))
            }
            HStack(spacing: 7) {
                Button(language.text("拒绝", "Deny")) { onDecision("decline") }
                    .buttonStyle(PaperSecondaryButtonStyle())
                Spacer()
                if approval.allowsSessionApproval {
                    Button(language.text("本次对话允许", "Allow for chat")) { onDecision("acceptForSession") }
                        .buttonStyle(PaperSecondaryButtonStyle())
                }
                Button(language.text("允许一次", "Allow once")) { onDecision("accept") }
                    .buttonStyle(PaperPrimaryButtonStyle(color: PaperPalette.warning))
            }
        }
        .padding(11)
        .background(PaperPalette.warning.opacity(0.08), in: RoundedRectangle(cornerRadius: 11))
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(PaperPalette.warning.opacity(0.42)))
    }

    private var localizedTitle: String {
        switch approval.kind {
        case .command: return language.text("运行终端命令", "Run terminal command")
        case .fileChange: return language.text("修改文件", "Change files")
        case .permissions: return language.text("获取额外权限", "Use additional permissions")
        case .unsupported: return language.text("插件需要额外交互", "Plugin needs additional input")
        }
    }
}

struct PaperPrimaryButtonStyle: ButtonStyle {
    let color: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 12)
            .frame(height: 38)
            .background(configuration.isPressed ? PaperPalette.accentPressed : color,
                        in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}

struct PaperSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(PaperPalette.ink)
            .padding(.horizontal, 12)
            .frame(height: 38)
            .background(configuration.isPressed ? PaperPalette.accentSoft.opacity(0.55) : PaperPalette.surfaceRaised,
                        in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(PaperPalette.lineStrong))
    }
}

struct PluginPickerView: View {
    @ObservedObject var viewModel: AssistantViewModel
    let onClose: () -> Void
    @State private var search = ""

    private var filteredPlugins: [InstalledPlugin] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return viewModel.installedPlugins }
        return viewModel.installedPlugins.filter {
            $0.displayName.localizedCaseInsensitiveContains(query) ||
            $0.id.localizedCaseInsensitiveContains(query) ||
            $0.marketplace.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 11) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(viewModel.text("选择已安装插件", "Choose installed plugins"))
                        .font(.system(size: 19, weight: .semibold, design: .serif))
                    Text(viewModel.text(
                        "为当前任务设定优先插件，不会修改 Codex 的启用状态。",
                        "Prioritize plugins for this task without changing Codex plugin state."
                    ))
                        .font(.system(size: 10))
                        .foregroundStyle(PaperPalette.muted)
                }
                Spacer()
                Button { viewModel.refreshCodexLibrary() } label: { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(.plain)
                    .foregroundStyle(PaperPalette.muted)
                    .disabled(viewModel.isLibraryLoading)
                    .help(viewModel.text("重新读取 Codex 插件和 Skills", "Refresh Codex plugins and Skills"))
                Button { onClose() } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain)
                    .foregroundStyle(PaperPalette.muted)
            }
            .padding(18)

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(PaperPalette.faint)
                TextField(viewModel.text("搜索名称、来源或关键词", "Search name, source, or keyword"), text: $search)
                    .textFieldStyle(.plain)
                if !search.isEmpty {
                    Button { search = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain)
                        .foregroundStyle(PaperPalette.faint)
                }
            }
            .padding(.horizontal, 11)
            .frame(height: 38)
            .background(PaperPalette.surfaceRaised, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(PaperPalette.line))
            .padding(.horizontal, 18)
            .padding(.bottom, 11)

            Button { viewModel.clearPluginSelection() } label: {
                HStack(spacing: 10) {
                    Image(systemName: viewModel.selectedPluginIDs.isEmpty ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(PaperPalette.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(viewModel.text("自动匹配（推荐）", "Auto match (recommended)"))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(PaperPalette.ink)
                        Text(viewModel.text(
                            "让 Codex 根据任务自行选择全部已启用插件",
                            "Let Codex choose from all enabled plugins for the task"
                        ))
                            .font(.system(size: 9.5))
                            .foregroundStyle(PaperPalette.muted)
                    }
                    Spacer()
                }
                .padding(11)
                .background(viewModel.selectedPluginIDs.isEmpty ? PaperPalette.accentSoft.opacity(0.55) : .clear,
                            in: RoundedRectangle(cornerRadius: 9))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 18)

            Rectangle().fill(PaperPalette.line).frame(height: 1).padding(.vertical, 10)

            if viewModel.isLibraryLoading {
                Spacer()
                ProgressView(viewModel.text("正在读取 Codex 插件…", "Loading Codex plugins…"))
                    .tint(PaperPalette.accent)
                Spacer()
            } else if filteredPlugins.isEmpty {
                Spacer()
                VStack(spacing: 8) {
                    Image(systemName: "puzzlepiece.extension")
                        .font(.system(size: 28))
                        .foregroundStyle(PaperPalette.faint)
                    Text(viewModel.text("没有匹配的已安装插件", "No matching installed plugins"))
                        .foregroundStyle(PaperPalette.muted)
                }
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(filteredPlugins) { plugin in pluginRow(plugin) }
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 12)
                }
                .scrollIndicators(.hidden)
            }

            HStack {
                Text(viewModel.text(
                    "共 \(viewModel.installedPlugins.count) 个 · 已启用 \(viewModel.installedPlugins.filter(\.enabled).count) 个",
                    "\(viewModel.installedPlugins.count) total · \(viewModel.installedPlugins.filter(\.enabled).count) enabled"
                ))
                    .font(.system(size: 10))
                    .foregroundStyle(PaperPalette.muted)
                Spacer()
                Button(viewModel.text("完成", "Done")) { onClose() }
                    .buttonStyle(PaperPrimaryButtonStyle(color: PaperPalette.accent))
                    .frame(width: 86)
            }
            .padding(16)
            .background(PaperPalette.surface)
            .overlay(alignment: .top) { Rectangle().fill(PaperPalette.line).frame(height: 1) }
        }
        .foregroundStyle(PaperPalette.ink)
        .background(PaperPalette.background)
        .frame(width: 410, height: 540)
    }

    private func pluginRow(_ plugin: InstalledPlugin) -> some View {
        let selected = viewModel.selectedPluginIDs.contains(plugin.id)
        return Button { if plugin.enabled { viewModel.togglePlugin(plugin.id) } } label: {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(plugin.enabled ? PaperPalette.accentSoft : PaperPalette.line.opacity(0.55))
                    Image(systemName: "puzzlepiece.extension")
                        .foregroundStyle(plugin.enabled ? PaperPalette.accent : PaperPalette.faint)
                }
                .frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(plugin.displayName)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(PaperPalette.ink)
                        if !plugin.enabled {
                            Text(viewModel.text("未启用", "Disabled"))
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundStyle(PaperPalette.muted)
                        }
                    }
                    Text(plugin.id)
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(PaperPalette.muted)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? PaperPalette.accent : PaperPalette.faint)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(selected ? PaperPalette.accentSoft.opacity(0.45) : .clear,
                        in: RoundedRectangle(cornerRadius: 9))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(plugin.enabled ? 1 : 0.58)
    }
}

private struct LegacySettingsView: View {
    @ObservedObject var viewModel: AssistantViewModel
    let onClose: () -> Void
    @State private var providerID: String
    @State private var displayName: String
    @State private var baseURL: String
    @State private var apiKey: String
    @State private var modelID: String
    @State private var language: AppLanguage
    @State private var localError: String?
    @State private var isSaving = false

    init(viewModel: AssistantViewModel, onClose: @escaping () -> Void) {
        self.viewModel = viewModel
        self.onClose = onClose
        _providerID = State(initialValue: viewModel.providerSettings.providerID)
        _displayName = State(initialValue: viewModel.providerSettings.displayName)
        _baseURL = State(initialValue: viewModel.providerSettings.baseURL)
        _apiKey = State(initialValue: viewModel.settingsAPIKey)
        _modelID = State(initialValue: viewModel.selectedModel.id)
        _language = State(initialValue: viewModel.language)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(language.text("设置", "Settings"))
                        .font(.system(size: 19, weight: .semibold, design: .serif))
                    Text(language.text(
                        "配置仅作用于补充模型，不修改官方 Codex。",
                        "Configuration applies only to supplemental models."
                    ))
                    .font(.system(size: 10))
                    .foregroundStyle(PaperPalette.muted)
                }
                Spacer()
                Button { onClose() } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain)
                    .foregroundStyle(PaperPalette.muted)
            }
            .padding(18)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    settingsSection(language.text("连接", "Connection"), icon: "network") {
                        settingsField("API Provider", placeholder: "aibot", text: $providerID)
                        settingsField(language.text("显示名称", "Display name"), placeholder: "AIBot Platform", text: $displayName)
                        settingsField("Base URL", placeholder: "https://example.com/v1", text: $baseURL)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("API Key")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(PaperPalette.muted)
                            SecureField(language.text("保存在 macOS 钥匙串", "Stored in macOS Keychain"), text: $apiKey)
                                .textFieldStyle(.plain)
                                .padding(.horizontal, 10)
                                .frame(height: 35)
                                .background(PaperPalette.surfaceRaised, in: RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(PaperPalette.line))
                        }
                        settingsField("Model ID", placeholder: "vendor/model-name", text: $modelID)
                        HStack {
                            Text(language.text("API 协议", "API protocol"))
                            Spacer()
                            Text("Responses")
                                .foregroundStyle(PaperPalette.ink)
                        }
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(PaperPalette.muted)
                    }

                    settingsSection(language.text("语言", "Language"), icon: "globe") {
                        Picker(language.text("界面语言", "Interface language"), selection: $language) {
                            ForEach(AppLanguage.allCases) { option in
                                Text(option.displayName).tag(option)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    settingsSection(language.text("Token 使用统计", "Token usage"), icon: "number.circle") {
                        HStack(spacing: 8) {
                            tokenCard(language.text("任务", "Tasks"), value: viewModel.tokenStatistics.taskCount)
                            tokenCard(language.text("输入", "Input"), value: viewModel.tokenStatistics.inputTokens)
                            tokenCard(language.text("输出", "Output"), value: viewModel.tokenStatistics.outputTokens)
                            tokenCard(language.text("总计", "Total"), value: viewModel.tokenStatistics.totalTokens)
                        }
                        HStack {
                            Text(language.text(
                                "仅统计在应用内执行且 API 返回 usage 的任务。",
                                "Counts in-app tasks only when the API returns usage."
                            ))
                            .font(.system(size: 9))
                            .foregroundStyle(PaperPalette.muted)
                            Spacer()
                            Button(language.text("清零", "Reset"), role: .destructive) {
                                viewModel.resetTokenStatistics()
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 9.5, weight: .semibold))
                        }
                    }

                    if let localError {
                        Label(localError, systemImage: "exclamationmark.circle")
                            .font(.system(size: 10))
                            .foregroundStyle(PaperPalette.danger)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)

            HStack {
                Label(language.text("API Key 使用钥匙串加密保存", "API Key is stored in Keychain"), systemImage: "lock.shield")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(PaperPalette.success)
                Spacer()
                Button(language.text("取消", "Cancel")) { onClose() }
                    .buttonStyle(PaperSecondaryButtonStyle())
                Button(isSaving ? language.text("保存中…", "Saving…") : language.text("保存", "Save")) {
                    isSaving = true
                    localError = nil
                    Task {
                        let error = await viewModel.applySettings(
                            providerID: providerID,
                            displayName: displayName,
                            baseURL: baseURL,
                            apiKey: apiKey,
                            modelID: modelID,
                            language: language
                        )
                        isSaving = false
                        if let error {
                            localError = error
                        } else {
                            onClose()
                        }
                    }
                }
                .buttonStyle(PaperPrimaryButtonStyle(color: PaperPalette.accent))
                .disabled(isSaving)
            }
            .padding(14)
            .background(PaperPalette.surface)
            .overlay(alignment: .top) { Rectangle().fill(PaperPalette.line).frame(height: 1) }
        }
        .foregroundStyle(PaperPalette.ink)
        .background(PaperPalette.background)
        .frame(width: 410, height: 620)
    }

    private func settingsSection<Content: View>(
        _ title: String,
        icon: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(PaperPalette.muted)
            VStack(alignment: .leading, spacing: 10) { content() }
                .padding(12)
                .background(PaperPalette.surface, in: RoundedRectangle(cornerRadius: 11))
                .overlay(RoundedRectangle(cornerRadius: 11).stroke(PaperPalette.line))
        }
    }

    private func settingsField(_ label: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(PaperPalette.muted)
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .padding(.horizontal, 10)
                .frame(height: 35)
                .background(PaperPalette.surfaceRaised, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(PaperPalette.line))
        }
    }

    private func tokenCard(_ label: String, value: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 8.5, weight: .medium))
                .foregroundStyle(PaperPalette.muted)
            Text(value.formatted(.number.notation(.compactName)))
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(PaperPalette.ink)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PaperPalette.surfaceRaised, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(PaperPalette.line))
    }
}

private struct LegacyAddModelView: View {
    @ObservedObject var viewModel: AssistantViewModel
    let onClose: () -> Void
    @State private var modelID = ""
    @State private var name = ""
    @State private var vendor = ""
    @State private var localError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(viewModel.text("新增自定义模型", "Add custom model"))
                        .font(.system(size: 19, weight: .semibold, design: .serif))
                    Text(viewModel.text(
                        "模型只保存在这个补充工具中，不会写入 Codex 配置。",
                        "The model is saved only in this supplemental tool, not in Codex configuration."
                    ))
                        .font(.system(size: 10.5))
                        .foregroundStyle(PaperPalette.muted)
                }
                Spacer()
                Button { onClose() } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain)
                    .foregroundStyle(PaperPalette.muted)
            }

            paperField(viewModel.text("模型 ID *", "Model ID *"), placeholder: viewModel.text("例如：vendor/model-name", "e.g. vendor/model-name"), text: $modelID)
            paperField(viewModel.text("显示名称", "Display name"), placeholder: viewModel.text("留空则使用模型 ID 末段", "Uses the last Model ID segment if empty"), text: $name)
            paperField(viewModel.text("服务商", "Provider"), placeholder: viewModel.text("例如：Alibaba", "e.g. Alibaba"), text: $vendor)

            if let localError {
                Label(localError, systemImage: "exclamationmark.circle")
                    .font(.system(size: 11))
                    .foregroundStyle(PaperPalette.danger)
            }

            HStack(spacing: 9) {
                Spacer()
                Button(viewModel.text("取消", "Cancel")) { onClose() }
                    .buttonStyle(PaperSecondaryButtonStyle())
                    .frame(width: 86)
                Button(viewModel.text("添加并选中", "Add and select")) {
                    if let error = viewModel.addCustomModel(id: modelID, name: name, vendor: vendor) {
                        localError = error
                    } else {
                        onClose()
                    }
                }
                .buttonStyle(PaperPrimaryButtonStyle(color: PaperPalette.accent))
                .frame(width: 122)
            }
        }
        .foregroundStyle(PaperPalette.ink)
        .padding(22)
        .frame(width: 400)
        .background(PaperPalette.background)
    }

    private func paperField(_ label: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(PaperPalette.muted)
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .padding(.horizontal, 11)
                .frame(height: 38)
                .background(PaperPalette.surfaceRaised, in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(PaperPalette.line))
        }
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}
