<div align="center">
  <img src="Assets/AppIcon-1024.png" alt="Codex with OpenAI's Enemies 图标" width="144">
  <h1>Codex with OpenAI's Enemies</h1>
  <p><strong>在独立的 macOS 伴侣应用中使用第三方模型，同时保留官方 Codex 的任务文件夹、聊天记录和工作环境。</strong></p>

  <p>
    <a href="README.md">English</a> ·
    <a href="README.zh-CN.md">简体中文</a>
  </p>

  <p>
    <a href="https://github.com/moqingfen/codex-with-openais-enemies/releases/latest"><img alt="最新版本" src="https://img.shields.io/github/v/release/moqingfen/codex-with-openais-enemies?display_name=tag&style=flat-square"></a>
    <img alt="macOS 13+" src="https://img.shields.io/badge/macOS-13%2B-111111?style=flat-square&logo=apple">
    <img alt="SwiftUI" src="https://img.shields.io/badge/UI-SwiftUI-F05138?style=flat-square&logo=swift&logoColor=white">
    <a href="LICENSE"><img alt="MIT License" src="https://img.shields.io/github/license/moqingfen/codex-with-openais-enemies?style=flat-square"></a>
    <a href="https://github.com/moqingfen/codex-with-openais-enemies/stargazers"><img alt="GitHub Stars" src="https://img.shields.io/github/stars/moqingfen/codex-with-openais-enemies?style=flat-square"></a>
  </p>

  <p>
    <a href="https://github.com/moqingfen/codex-with-openais-enemies/releases/latest"><strong>下载 macOS 版本</strong></a>
    ·
    <a href="docs/USAGE.zh-CN.md">完整使用说明</a>
    ·
    <a href="docs/USAGE.md">English Guide</a>
  </p>
</div>

> [!IMPORTANT]
> 这是一个非官方的 Codex 伴侣应用。它不会替换 Codex Desktop，也不会修改官方 Codex 的模型配置。

## 为什么做这个项目

很多人把长期任务、工作目录、插件、Skills 和重要聊天记录都保存在 Codex Desktop 中。直接把整个 Codex 环境切换到第三方渠道，可能造成任务目录和聊天列表暂时不可见，或者产生难以理解的配置状态。

这个项目选择了更安全的方式：第三方渠道运行在独立的 macOS 伴侣应用中，渠道和模型配置只注入当前任务启动的 Codex 进程。

```mermaid
flowchart LR
    A["官方 Codex Desktop"] -->|"保持不变"| B["任务、文件夹与聊天记录"]
    C["Codex with OpenAI's Enemies"] --> D["选择的渠道与模型"]
    D --> E["临时 Codex 进程"]
    E --> F["用户选择的任务文件夹"]
    A -. "只读发现 Plugins 与 Skills" .-> C
```

## 核心能力

| 能力 | 说明 |
|---|---|
| 多渠道管理 | 保存多个 Responses 兼容渠道，每个渠道拥有独立 Base URL 和钥匙串凭据。 |
| 完整模型管理 | 搜索、筛选、新增、编辑、删除和选择模型；不同渠道可以使用相同 Model ID。 |
| 两种任务模式 | 支持单次任务，也支持应用内临时多轮对话。 |
| Codex 能力继承 | 发现已安装的插件和 Skills，可选择优先插件，并通过 `$` 调用 Skill。 |
| 多类型附件 | 支持 PDF、DOCX、PPTX、表格、文本和常见图片。 |
| 授权流程 | 在对话中处理命令、文件修改和额外权限请求。 |
| 推理强度 | 为所选模型设置低、中、高推理强度。 |
| 右侧窄栏 | 可从屏幕右侧展开，也可收起为任务状态小浮窗。 |
| Token 统计 | 渠道返回 usage 时，统计输入、输出、缓存、推理和总 Token。 |
| 中英文界面 | 可在设置中切换英语和简体中文。 |

## 快速开始

1. 从 [GitHub Releases](https://github.com/moqingfen/codex-with-openais-enemies/releases/latest) 下载最新 ZIP。
2. 把应用移动到 `/Applications` 并打开。如果首次启动被 macOS 拦截，请前往 **系统设置 → 隐私与安全性** 允许打开。
3. 打开 **设置 → 模型 → 新增渠道**，填写渠道名称、渠道 ID、Base URL 和 API Key。
4. 点击 **新增模型**，选择所属渠道并填写准确的 API Model ID。
5. 选择任务文件夹、模型和推理强度，然后运行单次任务或打开应用内多轮对话。

字段解释、附件、插件、授权、迁移和故障排查请阅读[完整中文使用说明](docs/USAGE.zh-CN.md)。

## 常用操作流程

```text
新增渠道 → 新增模型 → 选择任务目录 → 选择插件/Skill
         → 添加附件 → 单次执行或多轮对话 → 处理授权
```

第三方进程只会获得你当前选择的任务文件夹。切换渠道和模型不会重启官方 Codex Desktop。

## 安全隔离

| 数据或行为 | 处理方式 |
|---|---|
| API Key | 按渠道独立保存在 macOS 钥匙串，不写入源码、仓库或应用安装包。 |
| 渠道配置 | 由伴侣应用保存，并在每次任务启动时单独注入。 |
| `~/.codex/config.toml` | 发现插件配置时只读访问，不由本应用改写。 |
| `CODEX_HOME` | 不修改。 |
| 官方 Codex 进程 | 不重启、不退出、不替换。 |
| 应用内对话 | 使用关闭持久化的临时 App Server 线程。 |
| 附件 | 复制到任务临时目录，任务结束后清理。 |

提交日志、截图或问题前请阅读 [SECURITY.md](SECURITY.md)，不要公开凭据和个人任务内容。

## 内置起始配置

默认渠道使用最初配置的 AIBot Responses 兼容地址，并内置以下模型：

- `alibaba/deepseek-v4-flash-0731`
- `alibaba/qwen3.8-max`
- `zhipu/glm-5.2`

应用不包含任何 API Key。DeepSeek 条目保留渠道兼容性提示，因为它的端点可用性可能与另外两个模型不同。

你可以在设置中继续添加任意渠道和模型，前提是该端点兼容内置 Codex CLI 所使用的 OpenAI Responses 协议。

## 环境要求与限制

- Apple 芯片 Mac，macOS 13 或更高版本。
- 已安装 Codex Desktop，且内置 CLI 位于 `/Applications/ChatGPT.app/Contents/Resources/codex`。
- 拥有兼容 OpenAI Responses 协议的第三方渠道。
- 下载版本使用临时签名，尚未经过 Apple 公证。
- Token 统计依赖渠道返回 usage 数据。
- 模型质量、可用性、工具支持和计费由所选渠道决定，不由本应用控制。

## 从源码构建

```bash
git clone https://github.com/moqingfen/codex-with-openais-enemies.git
cd codex-with-openais-enemies
./scripts/test.sh
./scripts/build.sh
```

应用会生成在 `dist/` 目录。构建脚本负责编译 SwiftUI 源码、复制图标与 `Info.plist`、执行临时签名并验证应用包。

## 项目结构

```text
Sources/                 SwiftUI 应用、App Server、任务调用和钥匙串逻辑
Assets/                  应用图标
docs/                    中英文使用说明
scripts/build.sh         可复现的本地构建脚本
scripts/test.sh          核心行为与隔离测试
SECURITY.md              凭据处理和安全报告说明
CHANGELOG.md             版本记录
LICENSE                  MIT 许可证
```

## Roadmap

- 渠道连接测试与在线模型发现。
- 不包含凭据的渠道/模型配置导入导出。
- 更细粒度的模型能力描述。
- 在签名条件具备后提供 Apple 公证版本。
- UI 截图和短视频演示。

## 参与贡献

欢迎提交 Bug、渠道兼容性信息、文档改进和范围清晰的 Pull Request。请先阅读 [CONTRIBUTING.md](CONTRIBUTING.md)，并从诊断材料中移除凭据、个人路径、Prompt 和任务内容。

## 许可证

本项目采用 [MIT License](LICENSE) 发布。Copyright © 2026 moqingfen。

## 如果这个项目对你有帮助

欢迎给仓库点一个 [Star](https://github.com/moqingfen/codex-with-openais-enemies) ⭐。Star 能帮助更多使用 macOS Codex 的用户发现这个项目，也会影响后续功能的优先级。

## 免责声明

这是一个独立的伴侣应用，与 OpenAI 不存在隶属、授权或发行关系。“Codex”和“OpenAI”是其各自所有者的商标。
