import Foundation

@main
struct TestHarness {
    static func main() {
        let workspace = "/tmp/Test Project's Folder"
        let models = AssistantModel.builtIns + [
            .custom(id: "vendor/new-model", name: "New Model", vendor: "Vendor")
        ]
        var failed = false

        for model in models {
            let pluginArgs = CodexInvocation.quickArguments(
                modelID: model.runtimeModelID,
                workspace: workspace,
                inheritCodexPlugins: true,
                reasoningEffort: .high
            )
            let isolatedArgs = CodexInvocation.quickArguments(
                modelID: model.runtimeModelID,
                workspace: workspace,
                inheritCodexPlugins: false,
                reasoningEffort: .low
            )
            let interactive = CodexInvocation.interactiveArguments(
                modelID: model.runtimeModelID,
                workspace: workspace,
                inheritCodexPlugins: true,
                reasoningEffort: .medium
            )
            let shell = CodexInvocation.interactiveShellCommand(
                modelID: model.runtimeModelID,
                workspace: workspace,
                inheritCodexPlugins: true,
                reasoningEffort: .high
            )

            let checks = [
                pluginArgs.contains("--ephemeral"),
                !pluginArgs.contains("--ignore-user-config"),
                isolatedArgs.contains("--ignore-user-config"),
                pluginArgs.contains("workspace-write"),
                pluginArgs.contains(model.runtimeModelID),
                pluginArgs.contains(workspace),
                pluginArgs.contains(CodexInvocation.providerOverride(.defaultValue)),
                pluginArgs.contains("--json"),
                pluginArgs.contains(#"model_reasoning_effort="high""#),
                isolatedArgs.contains(#"model_reasoning_effort="low""#),
                interactive.contains(#"model_reasoning_effort="medium""#),
                shell.contains(#"model_reasoning_effort="high""#),
                interactive.contains(#"history.persistence="none""#),
                shell.contains(#"history.persistence="none""#),
                interactive.contains(model.runtimeModelID),
                shell.contains("launchctl getenv AIBOT_API_KEY"),
                shell.contains("security find-generic-password"),
                shell.contains("Test Project'\"'\"'s Folder"),
                !pluginArgs.joined(separator: " ").contains("config.toml"),
                !shell.contains("CODEX_HOME="),
            ]
            if checks.contains(false) {
                failed = true
                FileHandle.standardError.write(Data("failed: \(model.id)\n".utf8))
            } else {
                print("passed: \(model.id)")
            }
        }

        let secondProvider = ModelProviderProfile(
            id: "provider-second",
            providerID: "second_gateway",
            displayName: "Second Gateway",
            baseURL: "https://second.example.com/v1",
            accentHex: "7C3AED",
            symbolName: "network",
            isBuiltIn: false
        )
        let duplicateAcrossChannels = AssistantModel.custom(
            id: "alibaba/qwen3.8-max",
            name: "Qwen via Second Gateway",
            vendor: "Alibaba",
            providerProfileID: secondProvider.id
        )
        let channelChecks = [
            secondProvider.runtimeSettings(modelID: duplicateAcrossChannels.runtimeModelID).providerID == "second_gateway",
            duplicateAcrossChannels.runtimeModelID == "alibaba/qwen3.8-max",
            duplicateAcrossChannels.id != duplicateAcrossChannels.runtimeModelID,
            duplicateAcrossChannels.resolvedProviderProfileID == secondProvider.id,
            secondProvider.keychainAccount == "provider.provider-second",
        ]
        if channelChecks.contains(false) {
            failed = true
            FileHandle.standardError.write(Data("failed: multi-channel model identity\n".utf8))
        } else {
            print("passed: multi-channel model identity")
        }

        let customProvider = ProviderSettings(
            providerID: "custom_provider",
            displayName: "Custom \"Provider\"",
            baseURL: "https://gateway.example.com/v1",
            modelID: "vendor/model-x"
        )
        let customProviderArgs = CodexInvocation.quickArguments(
            modelID: customProvider.modelID,
            workspace: workspace,
            inheritCodexPlugins: true,
            reasoningEffort: .medium,
            provider: customProvider
        )
        let providerChecks = [
            customProviderArgs.contains(#"model_provider="custom_provider""#),
            customProviderArgs.contains(where: { $0.contains("model_providers.custom_provider=") }),
            customProviderArgs.contains(where: { $0.contains(#"name="Custom \"Provider\"""#) }),
            customProviderArgs.contains(where: { $0.contains("https://gateway.example.com/v1") }),
            !customProviderArgs.joined(separator: " ").contains("config.toml"),
        ]
        if providerChecks.contains(false) {
            failed = true
            FileHandle.standardError.write(Data("failed: custom provider settings\n".utf8))
        } else {
            print("passed: custom provider settings")
        }

        let appServerArgs = CodexInvocation.appServerArguments(
            reasoningEffort: .high,
            provider: customProvider
        )
        let appServerRequest = try? CodexAppServerProtocol.request(
            id: 7,
            method: "thread/start",
            parameters: [
                "model": customProvider.modelID,
                "modelProvider": customProvider.providerID,
                "ephemeral": true,
            ]
        )
        let requestObject = appServerRequest.flatMap {
            try? JSONSerialization.jsonObject(with: $0) as? [String: Any]
        }
        let tokenEvent = CodexAppServerProtocol.parseEvent(
            #"{"method":"thread/tokenUsage/updated","params":{"threadId":"t1","turnId":"u1","tokenUsage":{"last":{"inputTokens":81,"cachedInputTokens":12,"outputTokens":19,"reasoningOutputTokens":7,"totalTokens":100},"total":{"inputTokens":81,"cachedInputTokens":12,"outputTokens":19,"reasoningOutputTokens":7,"totalTokens":100}}}}"#
        )
        let appServerUsage = tokenEvent.flatMap { CodexAppServerProtocol.tokenUsage(from: $0.params) }
        let appServerChecks = [
            appServerArgs.first == "app-server",
            appServerArgs.contains("--stdio"),
            appServerArgs.contains(#"model_provider="custom_provider""#),
            appServerArgs.contains(where: { $0.contains("https://gateway.example.com/v1") }),
            appServerArgs.contains(#"history.persistence="none""#),
            !appServerArgs.joined(separator: " ").contains("CODEX_HOME"),
            !appServerArgs.joined(separator: " ").contains("config.toml"),
            requestObject?["method"] as? String == "thread/start",
            ((requestObject?["params"] as? [String: Any])?["ephemeral"] as? Bool) == true,
            appServerUsage?.inputTokens == 81,
            appServerUsage?.cachedInputTokens == 12,
            appServerUsage?.outputTokens == 19,
            appServerUsage?.reasoningOutputTokens == 7,
            appServerUsage?.totalTokens == 100,
        ]
        if appServerChecks.contains(false) {
            failed = true
            FileHandle.standardError.write(Data("failed: App Server protocol and isolation\n".utf8))
        } else {
            print("passed: App Server protocol and isolation")
        }

        let messageEvent = CodexJSONEventParser.parse(
            #"{"type":"item.completed","item":{"type":"agent_message","text":"Hello from model"}}"#
        )
        let usageEvent = CodexJSONEventParser.parse(
            #"{"type":"turn.completed","usage":{"input_tokens":120,"cached_input_tokens":20,"output_tokens":30,"reasoning_output_tokens":10,"total_tokens":150}}"#
        )
        var usageStatistics = TokenUsageStatistics()
        if let usage = usageEvent?.usage { usageStatistics.record(usage) }
        let tokenChecks = [
            messageEvent?.displayText == "Hello from model",
            usageEvent?.usage?.inputTokens == 120,
            usageEvent?.usage?.cachedInputTokens == 20,
            usageEvent?.usage?.outputTokens == 30,
            usageStatistics.taskCount == 1,
            usageStatistics.totalTokens == 150,
        ]
        if tokenChecks.contains(false) {
            failed = true
            FileHandle.standardError.write(Data("failed: JSONL token usage parser\n".utf8))
        } else {
            print("passed: JSONL token usage parser")
        }

        let pluginConfig = """
        [plugins."browser@openai-bundled"]
        enabled = true
        [plugins."disabled@local"]
        enabled = false
        """
        let parsedPlugins = CodexLibrary.parsePluginConfig(pluginConfig)
        let browserSkill = CodexLibrary.parseSkillMetadata(
            """
            ---
            name: control-browser
            description: Search and control browser tabs.
            ---
            """,
            path: "/Users/test/.codex/plugins/cache/openai-bundled/browser/1.0/skills/control-browser/SKILL.md"
        )
        let composed = CodexInvocation.composePrompt(
            "Use $browser:control-browser to inspect this page",
            selectedPluginIDs: ["browser@openai-bundled"]
        )
        let libraryChecks = [
            parsedPlugins.count == 2,
            parsedPlugins.first(where: { $0.id == "browser@openai-bundled" })?.enabled == true,
            parsedPlugins.first(where: { $0.id == "disabled@local" })?.enabled == false,
            browserSkill?.name == "browser:control-browser",
            browserSkill?.description.contains("Search and control") == true,
            composed.contains("browser@openai-bundled"),
            composed.contains("$browser:control-browser"),
        ]
        if libraryChecks.contains(false) {
            failed = true
            FileHandle.standardError.write(Data("failed: plugin/skill library\n".utf8))
        } else {
            print("passed: plugin/skill library")
        }

        let fixtureRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("codex-enemies-v10-tests-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: fixtureRoot, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: fixtureRoot) }
            let imageURL = fixtureRoot.appendingPathComponent("reference image.png")
            let documentURL = fixtureRoot.appendingPathComponent("brief deck.pptx")
            try Data("fake-png".utf8).write(to: imageURL)
            try Data("fake-pptx".utf8).write(to: documentURL)
            let prepared = try AttachmentStager.prepare([
                TaskAttachment(sourceURL: imageURL, byteCount: 8, isImage: true),
                TaskAttachment(sourceURL: documentURL, byteCount: 9, isImage: false),
            ])
            let attachmentArgs = CodexInvocation.quickArguments(
                modelID: AssistantModel.defaultModel.id,
                workspace: workspace,
                inheritCodexPlugins: true,
                reasoningEffort: .medium,
                attachmentDirectory: prepared.directoryPath,
                imagePaths: prepared.imagePaths
            )
            let attachmentPrompt = CodexInvocation.composePrompt(
                "Analyze the attachments",
                selectedPluginIDs: [],
                attachments: prepared.items
            )
            let attachmentShell = CodexInvocation.interactiveShellCommand(
                modelID: AssistantModel.defaultModel.id,
                workspace: workspace,
                inheritCodexPlugins: true,
                reasoningEffort: .medium,
                initialPrompt: attachmentPrompt,
                attachmentDirectory: prepared.directoryPath,
                imagePaths: prepared.imagePaths
            )
            let attachmentChecks = [
                prepared.items.count == 2,
                prepared.imagePaths.count == 1,
                prepared.directoryPath.map { attachmentArgs.contains($0) } == true,
                attachmentArgs.contains("--add-dir"),
                attachmentArgs.contains("-i"),
                attachmentArgs.last == "-",
                attachmentPrompt.contains("reference image.png"),
                attachmentPrompt.contains("brief deck.pptx"),
                attachmentShell.contains("/bin/rm -rf --"),
                prepared.directoryPath.map { attachmentShell.contains(CodexInvocation.shellQuote($0)) } == true,
                prepared.items.allSatisfy { FileManager.default.fileExists(atPath: $0.stagedPath) },
            ]
            if attachmentChecks.contains(false) {
                failed = true
                FileHandle.standardError.write(Data("failed: attachment pipeline\n".utf8))
            } else {
                print("passed: attachment staging and invocation")
            }
            if let stagedDirectory = prepared.directoryPath {
                try? FileManager.default.removeItem(atPath: stagedDirectory)
            }
        } catch {
            failed = true
            FileHandle.standardError.write(Data("failed: attachment pipeline: \(error)\n".utf8))
        }

        let discovered = CodexLibrary.discover()
        let discoveryChecks = [
            !discovered.0.isEmpty,
            !discovered.1.isEmpty,
            discovered.1.contains(where: { $0.name.localizedCaseInsensitiveContains("ppt") }),
            discovered.1.contains(where: { $0.name.localizedCaseInsensitiveContains("browser") }),
        ]
        if discoveryChecks.contains(false) {
            failed = true
            FileHandle.standardError.write(Data("failed: live Codex library discovery\n".utf8))
        } else {
            print("passed: live discovery (\(discovered.0.count) plugins, \(discovered.1.count) skills)")
        }
        exit(failed ? 1 : 0)
    }
}
