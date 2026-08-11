import SwiftUI

private enum SettingsTab: String, CaseIterable, Identifiable {
    case models, general, usage
    var id: String { rawValue }
}

private struct ProviderEditorItem: Identifiable {
    let id = UUID()
    let profile: ModelProviderProfile?
}

private struct ModelEditorItem: Identifiable {
    let id = UUID()
    let model: AssistantModel?
}

struct SettingsView: View {
    @ObservedObject var viewModel: AssistantViewModel
    let onClose: () -> Void
    @State private var tab: SettingsTab = .models
    @State private var providerEditor: ProviderEditorItem?
    @State private var modelEditor: ModelEditorItem?
    @State private var modelSearch = ""
    @State private var providerFilter = "all"
    @State private var pendingProviderDelete: ModelProviderProfile?
    @State private var pendingModelDelete: AssistantModel?
    @State private var localError: String?

    private var filteredModels: [AssistantModel] {
        let query = modelSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        return viewModel.models.filter { model in
            let providerMatches = providerFilter == "all" || model.resolvedProviderProfileID == providerFilter
            let queryMatches = query.isEmpty
                || model.name.localizedCaseInsensitiveContains(query)
                || model.runtimeModelID.localizedCaseInsensitiveContains(query)
                || model.vendor.localizedCaseInsensitiveContains(query)
            return providerMatches && queryMatches
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Picker("", selection: $tab) {
                Text(viewModel.text("模型", "Models")).tag(SettingsTab.models)
                Text(viewModel.text("通用", "General")).tag(SettingsTab.general)
                Text(viewModel.text("用量", "Usage")).tag(SettingsTab.usage)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 18)
            .padding(.bottom, 12)

            Group {
                switch tab {
                case .models: modelsPane
                case .general: generalPane
                case .usage: usagePane
                }
            }

            HStack {
                Label(
                    viewModel.text("独立配置 · 密钥存于 macOS 钥匙串", "Isolated config · Keys stored in macOS Keychain"),
                    systemImage: "lock.shield"
                )
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(PaperPalette.success)
                Spacer()
                Button(viewModel.text("完成", "Done")) { onClose() }
                    .buttonStyle(PaperPrimaryButtonStyle(color: PaperPalette.accent))
                    .frame(width: 82)
            }
            .padding(14)
            .background(PaperPalette.surface)
            .overlay(alignment: .top) { Rectangle().fill(PaperPalette.line).frame(height: 1) }
        }
        .foregroundStyle(PaperPalette.ink)
        .background(PaperPalette.background)
        .frame(width: 410, height: 620)
        .sheet(item: $providerEditor) { item in
            ProviderEditorView(viewModel: viewModel, profile: item.profile) { providerEditor = nil }
        }
        .sheet(item: $modelEditor) { item in
            ModelEditorView(viewModel: viewModel, model: item.model) { modelEditor = nil }
        }
        .alert(
            viewModel.text("删除模型渠道？", "Delete model channel?"),
            isPresented: Binding(
                get: { pendingProviderDelete != nil },
                set: { if !$0 { pendingProviderDelete = nil } }
            ),
            presenting: pendingProviderDelete
        ) { provider in
            Button(viewModel.text("取消", "Cancel"), role: .cancel) { pendingProviderDelete = nil }
            Button(viewModel.text("删除渠道和模型", "Delete channel and models"), role: .destructive) {
                Task {
                    localError = await viewModel.deleteProviderProfile(provider.id)
                    pendingProviderDelete = nil
                }
            }
        } message: { provider in
            Text(viewModel.text(
                "“\(provider.displayName)”及其 \(viewModel.modelCount(for: provider.id)) 个自定义模型将被移除。",
                "\"\(provider.displayName)\" and its \(viewModel.modelCount(for: provider.id)) custom models will be removed."
            ))
        }
        .alert(
            viewModel.text("删除模型？", "Delete model?"),
            isPresented: Binding(
                get: { pendingModelDelete != nil },
                set: { if !$0 { pendingModelDelete = nil } }
            ),
            presenting: pendingModelDelete
        ) { model in
            Button(viewModel.text("取消", "Cancel"), role: .cancel) { pendingModelDelete = nil }
            Button(viewModel.text("删除", "Delete"), role: .destructive) {
                viewModel.deleteModel(model.id)
                pendingModelDelete = nil
            }
        } message: { model in Text(model.name) }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(viewModel.text("设置", "Settings"))
                    .font(.system(size: 19, weight: .semibold, design: .serif))
                Text(viewModel.text(
                    "管理补充模型渠道，不改动官方 Codex 配置。",
                    "Manage supplemental model channels without changing official Codex."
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
    }

    private var modelsPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 17) {
                sectionTitle(
                    viewModel.text("模型渠道", "Model channels"),
                    subtitle: viewModel.text("每个渠道独立保存地址与密钥", "Each channel keeps its own endpoint and key"),
                    buttonTitle: viewModel.text("新增渠道", "Add channel")
                ) { providerEditor = ProviderEditorItem(profile: nil) }

                LazyVStack(spacing: 8) {
                    ForEach(viewModel.providerProfiles) { provider in providerRow(provider) }
                }

                sectionTitle(
                    viewModel.text("模型列表", "Model list"),
                    subtitle: viewModel.text("按渠道组织，可搜索、编辑与删除", "Organized by channel with search, edit, and delete"),
                    buttonTitle: viewModel.text("新增模型", "Add model")
                ) { modelEditor = ModelEditorItem(model: nil) }

                modelFilters
                if filteredModels.isEmpty {
                    VStack(spacing: 7) {
                        Image(systemName: "cube.transparent")
                            .font(.system(size: 24)).foregroundStyle(PaperPalette.faint)
                        Text(viewModel.text("没有匹配的模型", "No matching models"))
                            .font(.system(size: 11)).foregroundStyle(PaperPalette.muted)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                } else {
                    LazyVStack(spacing: 5) {
                        ForEach(filteredModels) { model in modelRow(model) }
                    }
                }
                if let localError {
                    Label(localError, systemImage: "exclamationmark.circle")
                        .font(.system(size: 10)).foregroundStyle(PaperPalette.danger)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 18)
        }
        .scrollIndicators(.hidden)
    }

    private func sectionTitle(
        _ title: String,
        subtitle: String,
        buttonTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 12, weight: .semibold))
                Text(subtitle).font(.system(size: 9)).foregroundStyle(PaperPalette.muted)
            }
            Spacer()
            Button(action: action) {
                Label(buttonTitle, systemImage: "plus").font(.system(size: 9.5, weight: .semibold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(PaperPalette.accent)
        }
    }

    private func providerRow(_ provider: ModelProviderProfile) -> some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color(hex: provider.accentHex).opacity(0.13))
                Image(systemName: provider.symbolName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color(hex: provider.accentHex))
            }
            .frame(width: 37, height: 37)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(provider.displayName).font(.system(size: 11.5, weight: .semibold))
                    if provider.isBuiltIn {
                        Text(viewModel.text("默认", "Default"))
                            .font(.system(size: 7.5, weight: .bold)).foregroundStyle(PaperPalette.accent)
                    }
                }
                Text("\(provider.providerID) · \(viewModel.modelCount(for: provider.id)) \(viewModel.text("个模型", "models"))")
                    .font(.system(size: 8.7, design: .monospaced)).foregroundStyle(PaperPalette.muted)
                Text(provider.baseURL)
                    .font(.system(size: 8.5)).foregroundStyle(PaperPalette.faint).lineLimit(1)
            }
            Spacer(minLength: 5)
            Image(systemName: viewModel.hasAPIKey(for: provider.id) ? "key.fill" : "key.slash")
                .font(.system(size: 9))
                .foregroundStyle(viewModel.hasAPIKey(for: provider.id) ? PaperPalette.success : PaperPalette.warning)
            miniIconButton("pencil") { providerEditor = ProviderEditorItem(profile: provider) }
            if !provider.isBuiltIn {
                miniIconButton("trash", destructive: true) { pendingProviderDelete = provider }
            }
        }
        .padding(10)
        .background(PaperPalette.surface, in: RoundedRectangle(cornerRadius: 11))
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(PaperPalette.line))
    }

    private var modelFilters: some View {
        HStack(spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(PaperPalette.faint)
                TextField(viewModel.text("搜索模型", "Search models"), text: $modelSearch)
                    .textFieldStyle(.plain)
            }
            .padding(.horizontal, 9)
            .frame(height: 33)
            .background(PaperPalette.surfaceRaised, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(PaperPalette.line))
            Picker("", selection: $providerFilter) {
                Text(viewModel.text("全部渠道", "All channels")).tag("all")
                ForEach(viewModel.providerProfiles) { provider in Text(provider.displayName).tag(provider.id) }
            }
            .labelsHidden()
            .frame(width: 112)
        }
    }

    private func modelRow(_ model: AssistantModel) -> some View {
        let selected = viewModel.selectedModelID == model.id
        let provider = viewModel.provider(for: model)
        return HStack(spacing: 9) {
            Button { viewModel.selectedModelID = model.id } label: {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? PaperPalette.accent : PaperPalette.faint)
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(model.name).font(.system(size: 11, weight: .semibold))
                    if model.isBuiltIn {
                        Text(viewModel.text("内置", "Built-in"))
                            .font(.system(size: 7.5, weight: .bold)).foregroundStyle(PaperPalette.muted)
                    }
                }
                Text(model.runtimeModelID)
                    .font(.system(size: 8.7, design: .monospaced)).foregroundStyle(PaperPalette.muted).lineLimit(1)
                Text(provider.displayName).font(.system(size: 8.5)).foregroundStyle(PaperPalette.faint)
            }
            Spacer()
            if !model.isBuiltIn {
                miniIconButton("pencil") { modelEditor = ModelEditorItem(model: model) }
                miniIconButton("trash", destructive: true) { pendingModelDelete = model }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(selected ? PaperPalette.accentSoft.opacity(0.52) : PaperPalette.surface,
                    in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(selected ? PaperPalette.accent.opacity(0.35) : PaperPalette.line))
    }

    private func miniIconButton(_ symbol: String, destructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: 9.5, weight: .semibold)) }
            .buttonStyle(.plain)
            .foregroundStyle(destructive ? PaperPalette.danger : PaperPalette.muted)
            .frame(width: 23, height: 23)
            .background(PaperPalette.surfaceRaised, in: RoundedRectangle(cornerRadius: 6))
    }

    private var generalPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                settingsCard(viewModel.text("语言", "Language"), icon: "globe") {
                    Picker(viewModel.text("界面语言", "Interface language"), selection: $viewModel.language) {
                        ForEach(AppLanguage.allCases) { option in Text(option.displayName).tag(option) }
                    }
                    .pickerStyle(.segmented)
                }
                settingsCard(viewModel.text("Codex 能力", "Codex capabilities"), icon: "puzzlepiece.extension") {
                    Toggle(viewModel.text("使用已安装插件与 Skills", "Use installed plugins and Skills"), isOn: $viewModel.inheritCodexPlugins)
                        .toggleStyle(.switch)
                    Text(viewModel.text(
                        "运行时读取现有能力，但第三方渠道与对话仍保持独立。",
                        "Existing capabilities are read at runtime while channels and chats remain isolated."
                    ))
                    .font(.system(size: 9.5)).foregroundStyle(PaperPalette.muted)
                }
                settingsCard(viewModel.text("安全隔离", "Safe isolation"), icon: "shield.lefthalf.filled") {
                    Label(viewModel.text("不写入 ~/.codex/config.toml", "Does not write ~/.codex/config.toml"), systemImage: "checkmark.circle.fill")
                    Label(viewModel.text("不切换 CODEX_HOME", "Does not switch CODEX_HOME"), systemImage: "checkmark.circle.fill")
                    Label(viewModel.text("不重启官方 Codex", "Does not restart official Codex"), systemImage: "checkmark.circle.fill")
                }
                .font(.system(size: 10))
                .foregroundStyle(PaperPalette.success)
            }
            .padding(18)
        }
        .scrollIndicators(.hidden)
    }

    private var usagePane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                settingsCard(viewModel.text("Token 使用统计", "Token usage"), icon: "number.circle") {
                    HStack(spacing: 8) {
                        tokenCard(viewModel.text("任务", "Tasks"), value: viewModel.tokenStatistics.taskCount)
                        tokenCard(viewModel.text("输入", "Input"), value: viewModel.tokenStatistics.inputTokens)
                        tokenCard(viewModel.text("输出", "Output"), value: viewModel.tokenStatistics.outputTokens)
                        tokenCard(viewModel.text("总计", "Total"), value: viewModel.tokenStatistics.totalTokens)
                    }
                    Text(viewModel.text(
                        "仅统计应用内任务，且依赖渠道返回 usage 数据。",
                        "Counts in-app tasks only and depends on channel usage data."
                    ))
                    .font(.system(size: 9.5)).foregroundStyle(PaperPalette.muted)
                    HStack {
                        Spacer()
                        Button(viewModel.text("清零统计", "Reset usage"), role: .destructive) {
                            viewModel.resetTokenStatistics()
                        }
                        .buttonStyle(PaperSecondaryButtonStyle())
                    }
                }
            }
            .padding(18)
        }
        .scrollIndicators(.hidden)
    }

    private func settingsCard<Content: View>(_ title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon)
                .font(.system(size: 11, weight: .semibold)).foregroundStyle(PaperPalette.muted)
            VStack(alignment: .leading, spacing: 11) { content() }
                .padding(12)
                .background(PaperPalette.surface, in: RoundedRectangle(cornerRadius: 11))
                .overlay(RoundedRectangle(cornerRadius: 11).stroke(PaperPalette.line))
        }
    }

    private func tokenCard(_ label: String, value: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.system(size: 8.5, weight: .medium)).foregroundStyle(PaperPalette.muted)
            Text(value.formatted(.number.notation(.compactName)))
                .font(.system(size: 12, weight: .semibold, design: .rounded))
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PaperPalette.surfaceRaised, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(PaperPalette.line))
    }
}

private struct ProviderEditorView: View {
    @ObservedObject var viewModel: AssistantViewModel
    let profile: ModelProviderProfile?
    let onClose: () -> Void
    @State private var providerID: String
    @State private var displayName: String
    @State private var baseURL: String
    @State private var apiKey: String
    @State private var localError: String?
    @State private var isSaving = false

    init(viewModel: AssistantViewModel, profile: ModelProviderProfile?, onClose: @escaping () -> Void) {
        self.viewModel = viewModel
        self.profile = profile
        self.onClose = onClose
        _providerID = State(initialValue: profile?.providerID ?? "")
        _displayName = State(initialValue: profile?.displayName ?? "")
        _baseURL = State(initialValue: profile?.baseURL ?? "")
        _apiKey = State(initialValue: profile.map { viewModel.apiKey(for: $0.id) } ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(profile == nil ? viewModel.text("新增模型渠道", "Add model channel") : viewModel.text("编辑模型渠道", "Edit model channel"))
                        .font(.system(size: 18, weight: .semibold, design: .serif))
                    Text(viewModel.text("支持 OpenAI Responses 兼容 API", "Supports OpenAI Responses-compatible APIs"))
                        .font(.system(size: 10)).foregroundStyle(PaperPalette.muted)
                }
                Spacer()
                Button { onClose() } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain).foregroundStyle(PaperPalette.muted)
            }
            editorField(viewModel.text("渠道名称 *", "Channel name *"), placeholder: "AIBot Platform", text: $displayName)
            editorField(viewModel.text("渠道 ID *", "Channel ID *"), placeholder: "aibot", text: $providerID)
            editorField("Base URL *", placeholder: "https://example.com/v1", text: $baseURL)
            VStack(alignment: .leading, spacing: 6) {
                Text("API Key").font(.system(size: 10, weight: .semibold)).foregroundStyle(PaperPalette.muted)
                SecureField(viewModel.text("保存在 macOS 钥匙串", "Stored in macOS Keychain"), text: $apiKey)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 10)
                    .frame(height: 36)
                    .background(PaperPalette.surfaceRaised, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(PaperPalette.line))
            }
            Label(viewModel.text("每个渠道的密钥独立保存", "Each channel stores its key separately"), systemImage: "lock.shield")
                .font(.system(size: 9.5)).foregroundStyle(PaperPalette.success)
            if let localError {
                Label(localError, systemImage: "exclamationmark.circle")
                    .font(.system(size: 10)).foregroundStyle(PaperPalette.danger)
            }
            HStack {
                Spacer()
                Button(viewModel.text("取消", "Cancel")) { onClose() }.buttonStyle(PaperSecondaryButtonStyle())
                Button(isSaving ? viewModel.text("保存中…", "Saving…") : viewModel.text("保存渠道", "Save channel")) {
                    isSaving = true
                    localError = nil
                    Task {
                        localError = await viewModel.saveProviderProfile(
                            existingID: profile?.id,
                            providerID: providerID,
                            displayName: displayName,
                            baseURL: baseURL,
                            apiKey: apiKey
                        )
                        isSaving = false
                        if localError == nil { onClose() }
                    }
                }
                .buttonStyle(PaperPrimaryButtonStyle(color: PaperPalette.accent))
                .disabled(isSaving)
            }
        }
        .padding(20)
        .frame(width: 400)
        .foregroundStyle(PaperPalette.ink)
        .background(PaperPalette.background)
    }
}

private struct ModelEditorView: View {
    @ObservedObject var viewModel: AssistantViewModel
    let model: AssistantModel?
    let onClose: () -> Void
    @State private var providerProfileID: String
    @State private var modelID: String
    @State private var name: String
    @State private var vendor: String
    @State private var detail: String
    @State private var localError: String?

    init(viewModel: AssistantViewModel, model: AssistantModel?, onClose: @escaping () -> Void) {
        self.viewModel = viewModel
        self.model = model
        self.onClose = onClose
        _providerProfileID = State(initialValue: model?.resolvedProviderProfileID ?? viewModel.selectedProviderProfile.id)
        _modelID = State(initialValue: model?.runtimeModelID ?? "")
        _name = State(initialValue: model?.name ?? "")
        _vendor = State(initialValue: model?.vendor ?? "")
        _detail = State(initialValue: model?.detail ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(model == nil ? viewModel.text("新增模型", "Add model") : viewModel.text("编辑模型", "Edit model"))
                        .font(.system(size: 18, weight: .semibold, design: .serif))
                    Text(viewModel.text("同一 Model ID 可用于不同渠道", "The same Model ID may be used across channels"))
                        .font(.system(size: 9.5)).foregroundStyle(PaperPalette.muted)
                }
                Spacer()
                Button { onClose() } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain).foregroundStyle(PaperPalette.muted)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(viewModel.text("模型渠道 *", "Model channel *"))
                    .font(.system(size: 10, weight: .semibold)).foregroundStyle(PaperPalette.muted)
                Picker("", selection: $providerProfileID) {
                    ForEach(viewModel.providerProfiles) { provider in Text(provider.displayName).tag(provider.id) }
                }
                .labelsHidden().frame(maxWidth: .infinity)
            }
            editorField("Model ID *", placeholder: "vendor/model-name", text: $modelID)
            editorField(viewModel.text("显示名称", "Display name"), placeholder: viewModel.text("留空则自动生成", "Auto-generated if empty"), text: $name)
            editorField(viewModel.text("模型厂商", "Model vendor"), placeholder: "Alibaba / Zhipu AI", text: $vendor)
            editorField(viewModel.text("用途说明", "Usage note"), placeholder: viewModel.text("例如：快速推理", "e.g. Fast reasoning"), text: $detail)
            if let localError {
                Label(localError, systemImage: "exclamationmark.circle")
                    .font(.system(size: 10)).foregroundStyle(PaperPalette.danger)
            }
            HStack {
                Spacer()
                Button(viewModel.text("取消", "Cancel")) { onClose() }.buttonStyle(PaperSecondaryButtonStyle())
                Button(viewModel.text("保存并选中", "Save and select")) {
                    localError = viewModel.saveModel(
                        existingID: model?.id,
                        apiModelID: modelID,
                        name: name,
                        vendor: vendor,
                        detail: detail,
                        providerProfileID: providerProfileID
                    )
                    if localError == nil { onClose() }
                }
                .buttonStyle(PaperPrimaryButtonStyle(color: PaperPalette.accent))
            }
        }
        .padding(20)
        .frame(width: 400)
        .foregroundStyle(PaperPalette.ink)
        .background(PaperPalette.background)
    }
}

struct AddModelView: View {
    @ObservedObject var viewModel: AssistantViewModel
    let onClose: () -> Void
    @State private var providerProfileID: String
    @State private var modelID = ""
    @State private var name = ""
    @State private var vendor = ""
    @State private var localError: String?

    init(viewModel: AssistantViewModel, onClose: @escaping () -> Void) {
        self.viewModel = viewModel
        self.onClose = onClose
        _providerProfileID = State(initialValue: viewModel.selectedProviderProfile.id)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(viewModel.text("新增自定义模型", "Add custom model"))
                        .font(.system(size: 19, weight: .semibold, design: .serif))
                    Text(viewModel.text("选择渠道后添加，不会写入 Codex 配置。", "Choose a channel; Codex configuration is not modified."))
                        .font(.system(size: 10.5)).foregroundStyle(PaperPalette.muted)
                }
                Spacer()
                Button { onClose() } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain).foregroundStyle(PaperPalette.muted)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(viewModel.text("模型渠道 *", "Model channel *"))
                    .font(.system(size: 10, weight: .semibold)).foregroundStyle(PaperPalette.muted)
                Picker("", selection: $providerProfileID) {
                    ForEach(viewModel.providerProfiles) { provider in Text(provider.displayName).tag(provider.id) }
                }
                .labelsHidden().frame(maxWidth: .infinity)
            }
            editorField(viewModel.text("模型 ID *", "Model ID *"), placeholder: "vendor/model-name", text: $modelID)
            editorField(viewModel.text("显示名称", "Display name"), placeholder: viewModel.text("留空则自动生成", "Auto-generated if empty"), text: $name)
            editorField(viewModel.text("模型厂商", "Model vendor"), placeholder: "Alibaba / Zhipu AI", text: $vendor)
            if let localError {
                Label(localError, systemImage: "exclamationmark.circle")
                    .font(.system(size: 10)).foregroundStyle(PaperPalette.danger)
            }
            HStack {
                Spacer()
                Button(viewModel.text("取消", "Cancel")) { onClose() }.buttonStyle(PaperSecondaryButtonStyle())
                Button(viewModel.text("添加并选中", "Add and select")) {
                    localError = viewModel.addCustomModel(
                        id: modelID,
                        name: name,
                        vendor: vendor,
                        providerProfileID: providerProfileID
                    )
                    if localError == nil { onClose() }
                }
                .buttonStyle(PaperPrimaryButtonStyle(color: PaperPalette.accent))
            }
        }
        .padding(20)
        .frame(width: 400)
        .foregroundStyle(PaperPalette.ink)
        .background(PaperPalette.background)
    }
}

private func editorField(_ label: String, placeholder: String, text: Binding<String>) -> some View {
    VStack(alignment: .leading, spacing: 6) {
        Text(label).font(.system(size: 10, weight: .semibold)).foregroundStyle(PaperPalette.muted)
        TextField(placeholder, text: text)
            .textFieldStyle(.plain)
            .padding(.horizontal, 10)
            .frame(height: 36)
            .background(PaperPalette.surfaceRaised, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(PaperPalette.line))
    }
}
