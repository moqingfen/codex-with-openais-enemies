import Foundation

struct CodexAppServerConfiguration: Sendable {
    let modelID: String
    let workspace: String
    let reasoningEffort: ReasoningEffort
    let provider: ProviderSettings
    let apiKey: String
}

enum AppServerApprovalKind: String, Sendable {
    case command
    case fileChange
    case permissions
    case unsupported
}

enum AppServerRequestID: Hashable, Sendable {
    case integer(Int)
    case string(String)

    init?(_ value: Any?) {
        if let value = value as? NSNumber {
            self = .integer(value.intValue)
        } else if let value = value as? String {
            self = .string(value)
        } else {
            return nil
        }
    }

    var jsonValue: Any {
        switch self {
        case .integer(let value): return value
        case .string(let value): return value
        }
    }
}

struct AppServerApprovalRequest: Identifiable, Sendable {
    let id: UUID
    let requestID: AppServerRequestID
    let kind: AppServerApprovalKind
    let method: String
    let title: String
    let detail: String
    let rawParameters: Data
    let allowsSessionApproval: Bool
}

enum ChatMessageRole: String, Sendable {
    case user
    case assistant
    case tool
    case system
}

struct ChatMessage: Identifiable, Sendable {
    let id: UUID
    let role: ChatMessageRole
    var text: String
    var toolID: String?
    var isComplete: Bool

    init(
        id: UUID = UUID(),
        role: ChatMessageRole,
        text: String,
        toolID: String? = nil,
        isComplete: Bool = true
    ) {
        self.id = id
        self.role = role
        self.text = text
        self.toolID = toolID
        self.isComplete = isComplete
    }
}

struct PendingChatTurn: Sendable {
    let prompt: String
    let preparedPrompt: String
    let attachmentBundle: PreparedAttachmentBundle
}

enum CodexAppServerEvent: Sendable {
    case ready
    case threadStarted(id: String)
    case turnStarted(id: String)
    case agentDelta(String)
    case agentMessage(String)
    case toolActivity(id: String, title: String, detail: String?, completed: Bool)
    case tokenUsage(TokenUsage)
    case approval(AppServerApprovalRequest)
    case turnCompleted(status: String, error: String?)
    case failure(String)
    case terminated(Int32)
}

enum CodexAppServerProtocol {
    static func request(
        id: Int,
        method: String,
        parameters: [String: Any]
    ) throws -> Data {
        try line([
            "jsonrpc": "2.0",
            "id": id,
            "method": method,
            "params": parameters,
        ])
    }

    static func notification(method: String, parameters: [String: Any] = [:]) throws -> Data {
        try line([
            "jsonrpc": "2.0",
            "method": method,
            "params": parameters,
        ])
    }

    static func response(id: AppServerRequestID, result: [String: Any]) throws -> Data {
        try line([
            "jsonrpc": "2.0",
            "id": id.jsonValue,
            "result": result,
        ])
    }

    static func parseEvent(_ line: String) -> (method: String, params: [String: Any])? {
        guard let data = line.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let method = object["method"] as? String else { return nil }
        return (method, object["params"] as? [String: Any] ?? [:])
    }

    static func tokenUsage(from parameters: [String: Any]) -> TokenUsage? {
        guard let tokenUsage = parameters["tokenUsage"] as? [String: Any],
              let last = tokenUsage["last"] as? [String: Any] else { return nil }
        let usage = TokenUsage(
            inputTokens: integer(last["inputTokens"]),
            cachedInputTokens: integer(last["cachedInputTokens"]),
            outputTokens: integer(last["outputTokens"]),
            reasoningOutputTokens: integer(last["reasoningOutputTokens"]),
            totalTokens: integer(last["totalTokens"])
        )
        return usage.isEmpty ? nil : usage
    }

    private static func integer(_ value: Any?) -> Int {
        if let value = value as? Int { return value }
        if let value = value as? NSNumber { return value.intValue }
        if let value = value as? String { return Int(value) ?? 0 }
        return 0
    }

    private static func line(_ object: [String: Any]) throws -> Data {
        var data = try JSONSerialization.data(withJSONObject: object, options: [])
        data.append(0x0A)
        return data
    }
}

final class CodexAppServerClient: @unchecked Sendable {
    var onEvent: ((CodexAppServerEvent) -> Void)?

    private let ioQueue = DispatchQueue(label: "com.local.codex-enemies.app-server")
    private var process: Process?
    private var inputHandle: FileHandle?
    private var outputPipe: Pipe?
    private var errorPipe: Pipe?
    private var outputBuffer = Data()
    private var errorBuffer = ""
    private var nextRequestID = 1
    private var pendingMethods: [Int: String] = [:]
    private var configuration: CodexAppServerConfiguration?
    private var stoppedIntentionally = false

    deinit {
        stop()
    }

    func start(configuration: CodexAppServerConfiguration) throws {
        stop()
        self.configuration = configuration
        stoppedIntentionally = false

        let process = Process()
        let outputPipe = Pipe()
        let errorPipe = Pipe()
        let inputPipe = Pipe()
        process.executableURL = URL(fileURLWithPath: CodexInvocation.executablePath)
        process.arguments = CodexInvocation.appServerArguments(
            reasoningEffort: configuration.reasoningEffort,
            provider: configuration.provider
        )
        var environment = ProcessInfo.processInfo.environment
        environment[CodexInvocation.apiKeyEnvironmentName] = configuration.apiKey
        process.environment = environment
        process.standardOutput = outputPipe
        process.standardError = errorPipe
        process.standardInput = inputPipe

        self.process = process
        self.outputPipe = outputPipe
        self.errorPipe = errorPipe
        inputHandle = inputPipe.fileHandleForWriting
        outputBuffer = Data()
        errorBuffer = ""
        pendingMethods = [:]
        nextRequestID = 1

        outputPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            self?.ioQueue.async { self?.consumeOutput(data) }
        }
        errorPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            self?.ioQueue.async { self?.consumeError(data) }
        }
        process.terminationHandler = { [weak self] process in
            guard let self else { return }
            self.ioQueue.async {
                self.finishReading()
                if !self.stoppedIntentionally {
                    self.emit(.terminated(process.terminationStatus))
                }
            }
        }

        try process.run()
        try sendRequest(method: "initialize", parameters: [
            "clientInfo": [
                "name": "codex-with-openais-enemies",
                "title": "Codex with OpenAI's Enemies",
                "version": "11.0",
            ],
            "capabilities": [
                "experimentalApi": true,
            ],
        ])
    }

    func startThread() throws {
        guard let configuration else {
            throw clientError("App Server is not configured")
        }
        try sendRequest(method: "thread/start", parameters: [
            "model": configuration.modelID,
            "modelProvider": configuration.provider.providerID,
            "cwd": configuration.workspace,
            "runtimeWorkspaceRoots": [configuration.workspace],
            "approvalPolicy": "on-request",
            "approvalsReviewer": "user",
            "sandbox": "workspace-write",
            "ephemeral": true,
            "serviceTier": "default",
            "allowProviderModelFallback": false,
        ])
    }

    func startTurn(
        threadID: String,
        text: String,
        imagePaths: [String],
        attachmentDirectory: String?
    ) throws {
        guard let configuration else {
            throw clientError("App Server is not configured")
        }
        var input: [[String: Any]] = [["type": "text", "text": text]]
        input += imagePaths.map { ["type": "localImage", "path": $0] }
        var writableRoots: [String] = []
        if let attachmentDirectory, !attachmentDirectory.isEmpty {
            writableRoots.append(attachmentDirectory)
        }
        try sendRequest(method: "turn/start", parameters: [
            "threadId": threadID,
            "input": input,
            "model": configuration.modelID,
            "effort": configuration.reasoningEffort.rawValue,
            "cwd": configuration.workspace,
            "serviceTier": "default",
            "approvalPolicy": "on-request",
            "approvalsReviewer": "user",
            "sandboxPolicy": [
                "type": "workspaceWrite",
                "writableRoots": writableRoots,
                "networkAccess": false,
                "excludeSlashTmp": false,
                "excludeTmpdirEnvVar": false,
            ],
        ])
    }

    func interrupt(threadID: String, turnID: String) throws {
        try sendRequest(method: "turn/interrupt", parameters: [
            "threadId": threadID,
            "turnId": turnID,
        ])
    }

    func respond(to approval: AppServerApprovalRequest, decision: String) throws {
        let result: [String: Any]
        switch approval.kind {
        case .command, .fileChange:
            result = ["decision": decision]
        case .permissions:
            let parameters = (try? JSONSerialization.jsonObject(with: approval.rawParameters)) as? [String: Any]
            let requested = parameters?["permissions"] as? [String: Any] ?? [:]
            if decision == "decline" || decision == "cancel" {
                result = ["permissions": [String: Any](), "scope": "turn"]
            } else {
                result = [
                    "permissions": requested,
                    "scope": decision == "acceptForSession" ? "session" : "turn",
                ]
            }
        case .unsupported:
            if approval.method == "item/tool/requestUserInput" {
                result = ["answers": [String: Any]()]
            } else if approval.method == "mcpServer/elicitation" {
                result = ["action": decision == "cancel" ? "cancel" : "decline"]
            } else {
                result = [:]
            }
        }
        try ioQueue.sync {
            try write(CodexAppServerProtocol.response(id: approval.requestID, result: result))
        }
    }

    func stop() {
        stoppedIntentionally = true
        outputPipe?.fileHandleForReading.readabilityHandler = nil
        errorPipe?.fileHandleForReading.readabilityHandler = nil
        try? inputHandle?.close()
        if let process, process.isRunning {
            process.terminate()
        }
        process = nil
        inputHandle = nil
        outputPipe = nil
        errorPipe = nil
        configuration = nil
        pendingMethods = [:]
    }

    private func sendRequest(method: String, parameters: [String: Any]) throws {
        try ioQueue.sync {
            let id = nextRequestID
            nextRequestID += 1
            pendingMethods[id] = method
            try write(CodexAppServerProtocol.request(id: id, method: method, parameters: parameters))
        }
    }

    private func write(_ data: Data) throws {
        guard let inputHandle else { throw clientError("App Server input is closed") }
        try inputHandle.write(contentsOf: data)
    }

    private func consumeOutput(_ data: Data) {
        outputBuffer.append(data)
        while let newline = outputBuffer.firstIndex(of: 0x0A) {
            let lineData = outputBuffer[..<newline]
            outputBuffer.removeSubrange(...newline)
            handleLine(String(decoding: lineData, as: UTF8.self))
        }
    }

    private func consumeError(_ data: Data) {
        guard let text = String(data: data, encoding: .utf8) else { return }
        errorBuffer += text
        if errorBuffer.count > 12_000 {
            errorBuffer = String(errorBuffer.suffix(12_000))
        }
    }

    private func finishReading() {
        outputPipe?.fileHandleForReading.readabilityHandler = nil
        errorPipe?.fileHandleForReading.readabilityHandler = nil
        if let outputPipe {
            let data = outputPipe.fileHandleForReading.readDataToEndOfFile()
            consumeOutput(data)
        }
        if !outputBuffer.isEmpty {
            handleLine(String(decoding: outputBuffer, as: UTF8.self))
            outputBuffer = Data()
        }
        if let errorPipe {
            consumeError(errorPipe.fileHandleForReading.readDataToEndOfFile())
        }
    }

    private func handleLine(_ line: String) {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let data = trimmed.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }

        if let method = object["method"] as? String {
            let parameters = object["params"] as? [String: Any] ?? [:]
            if let requestID = AppServerRequestID(object["id"]) {
                handleServerRequest(id: requestID, method: method, parameters: parameters)
            } else {
                handleNotification(method: method, parameters: parameters)
            }
            return
        }

        guard let number = object["id"] as? NSNumber else { return }
        let requestID = number.intValue
        let method = pendingMethods.removeValue(forKey: requestID) ?? ""
        if let error = object["error"] as? [String: Any] {
            let message = (error["message"] as? String) ?? "Unknown App Server error"
            emit(.failure("\(method): \(message)"))
            return
        }
        let result = object["result"] as? [String: Any] ?? [:]
        switch method {
        case "initialize":
            do {
                try write(CodexAppServerProtocol.notification(method: "initialized"))
                emit(.ready)
            } catch {
                emit(.failure(error.localizedDescription))
            }
        case "thread/start":
            let thread = result["thread"] as? [String: Any]
            if let id = thread?["id"] as? String { emit(.threadStarted(id: id)) }
        case "turn/start":
            let turn = result["turn"] as? [String: Any]
            if let id = turn?["id"] as? String { emit(.turnStarted(id: id)) }
        default:
            break
        }
    }

    private func handleNotification(method: String, parameters: [String: Any]) {
        switch method {
        case "item/agentMessage/delta":
            if let delta = parameters["delta"] as? String, !delta.isEmpty { emit(.agentDelta(delta)) }
        case "thread/tokenUsage/updated":
            if let usage = CodexAppServerProtocol.tokenUsage(from: parameters) { emit(.tokenUsage(usage)) }
        case "item/started", "item/completed":
            handleItem(parameters, completed: method == "item/completed")
        case "turn/completed":
            let turn = parameters["turn"] as? [String: Any]
            let status = turn?["status"] as? String ?? "completed"
            let error = (turn?["error"] as? [String: Any])?["message"] as? String
            emit(.turnCompleted(status: status, error: error))
        case "error":
            let message = (parameters["error"] as? [String: Any])?["message"] as? String
                ?? parameters["message"] as? String
                ?? "Unknown App Server error"
            emit(.failure(message))
        default:
            break
        }
    }

    private func handleItem(_ parameters: [String: Any], completed: Bool) {
        guard let item = parameters["item"] as? [String: Any],
              let type = item["type"] as? String else { return }
        if type == "agentMessage", completed,
           let text = item["text"] as? String, !text.isEmpty {
            emit(.agentMessage(text))
            return
        }
        let ignored: Set<String> = ["userMessage", "agentMessage", "reasoning", "plan"]
        guard !ignored.contains(type) else { return }
        let id = item["id"] as? String ?? UUID().uuidString
        emit(.toolActivity(
            id: id,
            title: toolTitle(type: type, item: item),
            detail: toolDetail(type: type, item: item),
            completed: completed
        ))
    }

    private func handleServerRequest(
        id: AppServerRequestID,
        method: String,
        parameters: [String: Any]
    ) {
        let kind: AppServerApprovalKind
        let title: String
        let detail: String
        let allowsSession: Bool
        switch method {
        case "item/commandExecution/requestApproval":
            kind = .command
            title = "Command approval"
            detail = (parameters["command"] as? String)
                ?? (parameters["reason"] as? String)
                ?? "A command wants to run."
            allowsSession = true
        case "item/fileChange/requestApproval":
            kind = .fileChange
            title = "File change approval"
            detail = (parameters["reason"] as? String)
                ?? (parameters["grantRoot"] as? String)
                ?? "Codex wants to change files."
            allowsSession = true
        case "item/permissions/requestApproval":
            kind = .permissions
            title = "Additional permissions"
            let reason = parameters["reason"] as? String
            let cwd = parameters["cwd"] as? String
            detail = [reason, cwd].compactMap { $0 }.joined(separator: "\n")
            allowsSession = true
        default:
            kind = .unsupported
            title = "Input required"
            detail = "The plugin requested an interaction that this V11 build cannot render yet: \(method)"
            allowsSession = false
        }
        let raw = (try? JSONSerialization.data(withJSONObject: parameters)) ?? Data("{}".utf8)
        emit(.approval(AppServerApprovalRequest(
            id: UUID(),
            requestID: id,
            kind: kind,
            method: method,
            title: title,
            detail: detail,
            rawParameters: raw,
            allowsSessionApproval: allowsSession
        )))
    }

    private func toolTitle(type: String, item: [String: Any]) -> String {
        switch type {
        case "commandExecution": return "Terminal"
        case "fileChange": return "File changes"
        case "mcpToolCall":
            let server = item["server"] as? String
            let tool = item["tool"] as? String
            return [server, tool].compactMap { $0 }.joined(separator: " · ").nilIfEmpty ?? "Plugin tool"
        case "webSearch": return "Web search"
        case "dynamicToolCall": return item["tool"] as? String ?? "Tool"
        default: return type.replacingOccurrences(of: "_", with: " ")
        }
    }

    private func toolDetail(type: String, item: [String: Any]) -> String? {
        if let command = item["command"] as? String { return command }
        if let query = item["query"] as? String { return query }
        if let name = item["name"] as? String { return name }
        if let status = item["status"] as? String { return status }
        return nil
    }

    private func emit(_ event: CodexAppServerEvent) {
        DispatchQueue.main.async { [weak self] in self?.onEvent?(event) }
    }

    private func clientError(_ message: String) -> NSError {
        NSError(
            domain: "CodexAppServerClient",
            code: 1,
            userInfo: [NSLocalizedDescriptionKey: message]
        )
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
