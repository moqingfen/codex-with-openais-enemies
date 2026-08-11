import Foundation

enum AppLanguage: String, CaseIterable, Codable, Identifiable, Sendable {
    case chinese = "zh-Hans"
    case english = "en"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .chinese: return "中文"
        case .english: return "English"
        }
    }

    func text(_ chinese: String, _ english: String) -> String {
        self == .chinese ? chinese : english
    }
}

struct ProviderSettings: Codable, Equatable, Sendable {
    var providerID: String
    var displayName: String
    var baseURL: String
    var modelID: String

    static let defaultValue = ProviderSettings(
        providerID: "aibot",
        displayName: "AIBot Platform",
        baseURL: "https://maragate.aibotplatform.com/v1",
        modelID: "alibaba/qwen3.8-max"
    )
}

struct ModelProviderProfile: Identifiable, Codable, Equatable, Hashable, Sendable {
    static let defaultProfileID = "provider-aibot-default"

    let id: String
    var providerID: String
    var displayName: String
    var baseURL: String
    var accentHex: String
    var symbolName: String
    var isBuiltIn: Bool

    static let defaultValue = ModelProviderProfile(
        id: defaultProfileID,
        providerID: ProviderSettings.defaultValue.providerID,
        displayName: ProviderSettings.defaultValue.displayName,
        baseURL: ProviderSettings.defaultValue.baseURL,
        accentHex: "C96645",
        symbolName: "network",
        isBuiltIn: true
    )

    var keychainAccount: String { "provider.\(id)" }

    func runtimeSettings(modelID: String) -> ProviderSettings {
        ProviderSettings(
            providerID: providerID,
            displayName: displayName,
            baseURL: baseURL,
            modelID: modelID
        )
    }
}

struct TokenUsage: Codable, Equatable, Sendable {
    var inputTokens: Int = 0
    var cachedInputTokens: Int = 0
    var outputTokens: Int = 0
    var reasoningOutputTokens: Int = 0
    var totalTokens: Int = 0

    var isEmpty: Bool {
        inputTokens == 0 && cachedInputTokens == 0 && outputTokens == 0 && totalTokens == 0
    }
}

struct TokenUsageStatistics: Codable, Equatable, Sendable {
    var taskCount: Int = 0
    var inputTokens: Int = 0
    var cachedInputTokens: Int = 0
    var outputTokens: Int = 0
    var reasoningOutputTokens: Int = 0
    var totalTokens: Int = 0

    mutating func record(_ usage: TokenUsage) {
        guard !usage.isEmpty else { return }
        taskCount += 1
        inputTokens += usage.inputTokens
        cachedInputTokens += usage.cachedInputTokens
        outputTokens += usage.outputTokens
        reasoningOutputTokens += usage.reasoningOutputTokens
        totalTokens += usage.totalTokens > 0
            ? usage.totalTokens
            : usage.inputTokens + usage.outputTokens
    }
}

struct ParsedCodexEvent: Sendable {
    let displayText: String?
    let usage: TokenUsage?
}

enum CodexJSONEventParser {
    static func parse(_ line: String) -> ParsedCodexEvent? {
        guard let data = line.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        let type = object["type"] as? String ?? ""
        let usage = findUsage(in: object)

        if type == "item.completed" || type == "item_completed" {
            let item = object["item"] as? [String: Any]
            let itemType = item?["type"] as? String ?? ""
            if itemType == "agent_message" {
                let text = (item?["text"] as? String)
                    ?? (item?["message"] as? String)
                    ?? contentText(item?["content"])
                return ParsedCodexEvent(displayText: text, usage: usage)
            }
        }
        if type == "agent_message" {
            let text = (object["message"] as? String)
                ?? (object["text"] as? String)
                ?? contentText(object["content"])
            return ParsedCodexEvent(displayText: text, usage: usage)
        }
        if type == "error" || type == "turn.failed" || type == "turn_failed" {
            let message = (object["message"] as? String)
                ?? ((object["error"] as? [String: Any])?["message"] as? String)
            return ParsedCodexEvent(displayText: message.map { "Error: \($0)" }, usage: usage)
        }
        if type.contains("approval_request") || type == "request_permissions" {
            return ParsedCodexEvent(displayText: "Approval required", usage: usage)
        }
        if usage != nil {
            return ParsedCodexEvent(displayText: nil, usage: usage)
        }
        return ParsedCodexEvent(displayText: nil, usage: nil)
    }

    private static func contentText(_ value: Any?) -> String? {
        if let text = value as? String { return text }
        guard let items = value as? [[String: Any]] else { return nil }
        let parts = items.compactMap { item in
            (item["text"] as? String) ?? (item["output_text"] as? String)
        }
        return parts.isEmpty ? nil : parts.joined(separator: "\n")
    }

    private static func findUsage(in object: [String: Any]) -> TokenUsage? {
        let direct = object["usage"] as? [String: Any]
        let info = object["info"] as? [String: Any]
        let last = info?["last_token_usage"] as? [String: Any]
        let total = info?["total_token_usage"] as? [String: Any]
        guard let usage = direct ?? last ?? total else { return nil }
        let result = TokenUsage(
            inputTokens: integer(usage["input_tokens"]),
            cachedInputTokens: integer(usage["cached_input_tokens"]),
            outputTokens: integer(usage["output_tokens"]),
            reasoningOutputTokens: integer(usage["reasoning_output_tokens"]),
            totalTokens: integer(usage["total_tokens"])
        )
        return result.isEmpty ? nil : result
    }

    private static func integer(_ value: Any?) -> Int {
        if let value = value as? Int { return value }
        if let value = value as? NSNumber { return value.intValue }
        if let value = value as? String { return Int(value) ?? 0 }
        return 0
    }
}

struct TaskAttachment: Identifiable, Hashable, Sendable {
    let id: UUID
    let sourceURL: URL
    let displayName: String
    let byteCount: Int64
    let isImage: Bool

    init(sourceURL: URL, byteCount: Int64, isImage: Bool) {
        self.id = UUID()
        self.sourceURL = sourceURL
        self.displayName = sourceURL.lastPathComponent
        self.byteCount = byteCount
        self.isImage = isImage
    }

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: byteCount, countStyle: .file)
    }
}

struct PreparedAttachment: Hashable, Sendable {
    let displayName: String
    let stagedPath: String
    let isImage: Bool
}

struct PreparedAttachmentBundle: Sendable {
    let directoryPath: String?
    let items: [PreparedAttachment]

    static let empty = PreparedAttachmentBundle(directoryPath: nil, items: [])

    var imagePaths: [String] {
        items.filter(\.isImage).map(\.stagedPath)
    }
}

enum AttachmentStager {
    static func prepare(_ attachments: [TaskAttachment]) throws -> PreparedAttachmentBundle {
        guard !attachments.isEmpty else { return .empty }

        let fileManager = FileManager.default
        let root = fileManager.temporaryDirectory
            .appendingPathComponent("CodexEnemiesAttachments", isDirectory: true)
        let taskDirectory = root
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: taskDirectory, withIntermediateDirectories: true)

        var prepared: [PreparedAttachment] = []
        var usedNames: Set<String> = []
        for attachment in attachments {
            let stagedName = uniqueFilename(attachment.displayName, usedNames: &usedNames)
            let destination = taskDirectory.appendingPathComponent(stagedName)
            do {
                try fileManager.copyItem(at: attachment.sourceURL, to: destination)
            } catch {
                try? fileManager.removeItem(at: taskDirectory)
                throw NSError(
                    domain: "CodexEnemiesAttachments",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "无法读取附件 \(attachment.displayName)：\(error.localizedDescription)"]
                )
            }
            prepared.append(PreparedAttachment(
                displayName: attachment.displayName,
                stagedPath: destination.path,
                isImage: attachment.isImage
            ))
        }
        return PreparedAttachmentBundle(directoryPath: taskDirectory.path, items: prepared)
    }

    private static func uniqueFilename(_ filename: String, usedNames: inout Set<String>) -> String {
        let safeName = filename.isEmpty ? "attachment" : filename
        guard usedNames.insert(safeName.lowercased()).inserted else {
            let url = URL(fileURLWithPath: safeName)
            let base = url.deletingPathExtension().lastPathComponent
            let ext = url.pathExtension
            var index = 2
            while true {
                let candidate = ext.isEmpty ? "\(base)-\(index)" : "\(base)-\(index).\(ext)"
                if usedNames.insert(candidate.lowercased()).inserted { return candidate }
                index += 1
            }
        }
        return safeName
    }
}

struct AssistantModel: Identifiable, Codable, Equatable, Hashable {
    let id: String
    var apiModelID: String? = nil
    var providerProfileID: String? = nil
    var name: String
    var shortName: String
    var vendor: String
    var detail: String
    var accentHex: String
    var isBuiltIn: Bool
    var availabilityNote: String?

    var runtimeModelID: String {
        let configured = apiModelID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return configured.isEmpty ? id : configured
    }

    var resolvedProviderProfileID: String {
        providerProfileID ?? ModelProviderProfile.defaultProfileID
    }

    static let builtIns: [AssistantModel] = [
        AssistantModel(
            id: "alibaba/deepseek-v4-flash-0731",
            name: "DeepSeek V4 Flash",
            shortName: "DeepSeek",
            vendor: "Alibaba",
            detail: "快速推理",
            accentHex: "2563EB",
            isBuiltIn: true,
            availabilityNote: "平台 Responses 通道待修复"
        ),
        AssistantModel(
            id: "alibaba/qwen3.8-max",
            name: "Qwen 3.8 Max",
            shortName: "Qwen",
            vendor: "Alibaba",
            detail: "复杂任务与工具协作",
            accentHex: "7C3AED",
            isBuiltIn: true,
            availabilityNote: nil
        ),
        AssistantModel(
            id: "zhipu/glm-5.2",
            name: "GLM 5.2",
            shortName: "GLM",
            vendor: "Zhipu AI",
            detail: "中文通用协作",
            accentHex: "059669",
            isBuiltIn: true,
            availabilityNote: nil
        ),
    ]

    static var defaultModel: AssistantModel {
        builtIns.first(where: { $0.id == "alibaba/qwen3.8-max" }) ?? builtIns[0]
    }

    static func custom(
        id: String,
        name: String,
        vendor: String,
        providerProfileID: String = ModelProviderProfile.defaultProfileID,
        configurationID: String? = nil
    ) -> AssistantModel {
        let trimmedID = id.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbackName = trimmedID.split(separator: "/").last.map(String.init) ?? trimmedID
        let resolvedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedVendor = vendor.trimmingCharacters(in: .whitespacesAndNewlines)
        return AssistantModel(
            id: configurationID ?? "model-\(UUID().uuidString.lowercased())",
            apiModelID: trimmedID,
            providerProfileID: providerProfileID,
            name: resolvedName.isEmpty ? fallbackName : resolvedName,
            shortName: resolvedName.isEmpty ? fallbackName : resolvedName,
            vendor: resolvedVendor.isEmpty ? "自定义" : resolvedVendor,
            detail: "自定义模型",
            accentHex: "D97706",
            isBuiltIn: false,
            availabilityNote: nil
        )
    }
}

enum ReasoningEffort: String, CaseIterable, Codable, Identifiable {
    case low
    case medium
    case high

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .low: return "低"
        case .medium: return "中"
        case .high: return "高"
        }
    }

    func displayName(language: AppLanguage) -> String {
        switch self {
        case .low: return language.text("低", "Low")
        case .medium: return language.text("中", "Medium")
        case .high: return language.text("高", "High")
        }
    }
}

enum CodexInvocation {
    static let executablePath = "/Applications/ChatGPT.app/Contents/Resources/codex"
    static let apiKeyEnvironmentName = "AIBOT_API_KEY"
    static let keychainService = "com.local.codex-supplement-models"
    static let keychainAccount = "third-party-api-key"

    static func providerOverride(_ provider: ProviderSettings) -> String {
        let name = tomlEscape(provider.displayName)
        let baseURL = tomlEscape(provider.baseURL)
        return #"model_providers.\#(provider.providerID)={ name="\#(name)", base_url="\#(baseURL)", env_key="AIBOT_API_KEY", wire_api="responses", requires_openai_auth=false }"#
    }

    static func quickArguments(
        modelID: String,
        workspace: String,
        inheritCodexPlugins: Bool,
        reasoningEffort: ReasoningEffort,
        provider: ProviderSettings = .defaultValue,
        attachmentDirectory: String? = nil,
        imagePaths: [String] = []
    ) -> [String] {
        var arguments = [
            "exec",
            "--ephemeral",
            "--json",
        ]
        if !inheritCodexPlugins {
            arguments.append("--ignore-user-config")
        }
        arguments += [
            "--color", "never",
            "--skip-git-repo-check",
            "--sandbox", "workspace-write",
            "-C", workspace,
            "-m", modelID,
            "-c", #"model_provider="\#(provider.providerID)""#,
            "-c", providerOverride(provider),
            "-c", #"model_reasoning_effort="\#(reasoningEffort.rawValue)""#,
            "-c", #"service_tier="default""#,
        ]
        if let attachmentDirectory, !attachmentDirectory.isEmpty {
            arguments += ["--add-dir", attachmentDirectory]
        }
        for imagePath in imagePaths {
            arguments += ["-i", imagePath]
        }
        arguments.append("-")
        return arguments
    }

    static func appServerArguments(
        reasoningEffort: ReasoningEffort,
        provider: ProviderSettings = .defaultValue
    ) -> [String] {
        [
            "app-server",
            "--stdio",
            "-c", #"model_provider="\#(provider.providerID)""#,
            "-c", providerOverride(provider),
            "-c", #"model_reasoning_effort="\#(reasoningEffort.rawValue)""#,
            "-c", #"service_tier="default""#,
            "-c", #"history.persistence="none""#,
        ]
    }

    static func interactiveArguments(
        modelID: String,
        workspace: String,
        inheritCodexPlugins: Bool,
        reasoningEffort: ReasoningEffort,
        provider: ProviderSettings = .defaultValue,
        attachmentDirectory: String? = nil,
        imagePaths: [String] = []
    ) -> [String] {
        var arguments: [String] = []
        if !inheritCodexPlugins {
            arguments.append("--ignore-user-config")
        }
        arguments += [
            "--sandbox", "workspace-write",
            "-C", workspace,
            "-m", modelID,
            "-c", #"model_provider="\#(provider.providerID)""#,
            "-c", providerOverride(provider),
            "-c", #"model_reasoning_effort="\#(reasoningEffort.rawValue)""#,
            "-c", #"service_tier="default""#,
            "-c", #"history.persistence="none""#,
        ]
        if let attachmentDirectory, !attachmentDirectory.isEmpty {
            arguments += ["--add-dir", attachmentDirectory]
        }
        for imagePath in imagePaths {
            arguments += ["-i", imagePath]
        }
        return arguments
    }

    static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\"'\"'") + "'"
    }

    static func tomlEscape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
    }

    static func composePrompt(
        _ prompt: String,
        selectedPluginIDs: [String],
        attachments: [PreparedAttachment] = []
    ) -> String {
        var context: [String] = []
        if !selectedPluginIDs.isEmpty {
            let plugins = selectedPluginIDs.sorted().joined(separator: ", ")
            context.append("""
            <codex_supplement_selection>
            The user explicitly selected these already-installed Codex plugins for this task: \(plugins).
            Prefer their capabilities when relevant. Follow any explicit $skill-name invocation in the user request.
            </codex_supplement_selection>
            """)
        }
        if !attachments.isEmpty {
            let manifest = attachments.map { item in
                "- \(item.displayName): \(item.stagedPath)"
            }.joined(separator: "\n")
            context.append("""
            <task_attachments>
            The user explicitly attached these local files. Read and use them when relevant. Image files are also attached through the native Codex image option.
            \(manifest)
            </task_attachments>
            """)
        }
        guard !context.isEmpty else { return prompt }
        return context.joined(separator: "\n\n") + "\n\n" + prompt
    }

    static func interactiveShellCommand(
        modelID: String,
        workspace: String,
        inheritCodexPlugins: Bool,
        reasoningEffort: ReasoningEffort,
        provider: ProviderSettings = .defaultValue,
        initialPrompt: String? = nil,
        attachmentDirectory: String? = nil,
        imagePaths: [String] = []
    ) -> String {
        var arguments = [executablePath] + interactiveArguments(
            modelID: modelID,
            workspace: workspace,
            inheritCodexPlugins: inheritCodexPlugins,
            reasoningEffort: reasoningEffort,
            provider: provider,
            attachmentDirectory: attachmentDirectory,
            imagePaths: imagePaths
        )
        if let initialPrompt, !initialPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            arguments.append(initialPrompt)
        }
        let command = arguments.map(shellQuote).joined(separator: " ")
        let keychainLookup = "/usr/bin/security find-generic-password -w -s "
            + shellQuote(keychainService) + " -a " + shellQuote(keychainAccount) + " 2>/dev/null"
        let launchctlLookup = "/bin/launchctl getenv " + apiKeyEnvironmentName
        let prefix = "export \(apiKeyEnvironmentName)=\"$(\(keychainLookup) || \(launchctlLookup))\"; clear; "
        if let attachmentDirectory, !attachmentDirectory.isEmpty {
            return prefix + command + "; codex_status=$?; /bin/rm -rf -- "
                + shellQuote(attachmentDirectory) + "; exit $codex_status"
        }
        return prefix + "exec " + command
    }
}
