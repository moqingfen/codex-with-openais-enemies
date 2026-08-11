<div align="center">
  <img src="Assets/AppIcon-1024.png" alt="Codex with OpenAI's Enemies icon" width="144">
  <h1>Codex with OpenAI's Enemies</h1>
  <p><strong>Bring third-party models into a focused macOS companion—without sacrificing your official Codex workspace, tasks, or chat history.</strong></p>

  <p>
    <a href="README.md">English</a> ·
    <a href="README.zh-CN.md">简体中文</a>
  </p>

  <p>
    <a href="https://github.com/moqingfen/codex-with-openais-enemies/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/moqingfen/codex-with-openais-enemies?display_name=tag&style=flat-square"></a>
    <img alt="macOS 13+" src="https://img.shields.io/badge/macOS-13%2B-111111?style=flat-square&logo=apple">
    <img alt="SwiftUI" src="https://img.shields.io/badge/UI-SwiftUI-F05138?style=flat-square&logo=swift&logoColor=white">
    <a href="LICENSE"><img alt="MIT License" src="https://img.shields.io/github/license/moqingfen/codex-with-openais-enemies?style=flat-square"></a>
    <a href="https://github.com/moqingfen/codex-with-openais-enemies/stargazers"><img alt="GitHub stars" src="https://img.shields.io/github/stars/moqingfen/codex-with-openais-enemies?style=flat-square"></a>
  </p>

  <p>
    <a href="https://github.com/moqingfen/codex-with-openais-enemies/releases/latest"><strong>Download for macOS</strong></a>
    ·
    <a href="docs/USAGE.md">User guide</a>
    ·
    <a href="docs/USAGE.zh-CN.md">中文使用说明</a>
  </p>
</div>

> [!IMPORTANT]
> This is an unofficial companion application. It does **not** replace Codex Desktop and does **not** modify your official Codex model configuration.

## Why this project exists

Codex Desktop is where many people keep long-running tasks, working folders, plugins, Skills, and valuable conversation history. Switching the entire Codex environment to a third-party provider can make that workspace disappear from view or create confusing state.

This app takes a safer approach: third-party providers run in a separate macOS companion, and their configuration is injected only into the individual Codex process started for that task.

```mermaid
flowchart LR
    A["Official Codex Desktop"] -->|"unchanged"| B["Your tasks, folders, and chats"]
    C["Codex with OpenAI's Enemies"] --> D["Selected provider + model"]
    D --> E["Ephemeral Codex process"]
    E --> F["Your chosen task folder"]
    A -. "read-only plugin and Skill discovery" .-> C
```

## What you get

| Capability | What it does |
|---|---|
| Multi-provider channels | Save multiple Responses-compatible endpoints, each with an independent Base URL and Keychain credential. |
| Mature model management | Search, filter, add, edit, delete, and select models; reuse the same API model ID across providers. |
| Two execution modes | Run a focused one-shot task or continue in an in-app ephemeral multi-turn conversation. |
| Codex capabilities | Discover installed plugins and Skills, choose preferred plugins, and invoke Skills with `$`. |
| Attachments | Add PDF, DOCX, PPTX, spreadsheets, text files, and common image formats. |
| Approval flow | Review command, file-change, and permission requests directly in the conversation. |
| Reasoning control | Choose Low, Medium, or High reasoning effort per selected model. |
| Compact side panel | Expand from the right edge or collapse into a small task-status window. |
| Usage visibility | Track input, output, cached, reasoning, and total tokens when the provider returns usage data. |
| Bilingual UI | Switch between English and Simplified Chinese. |

## Quick start

1. Download the latest ZIP from [GitHub Releases](https://github.com/moqingfen/codex-with-openais-enemies/releases/latest).
2. Move the app to `/Applications` and open it. If macOS blocks the first launch, approve it under **System Settings → Privacy & Security**.
3. Open **Settings → Models → Add channel**. Enter a channel name, provider ID, Base URL, and API key.
4. Click **Add model**, select the channel, and enter the exact API model ID.
5. Choose a task folder, select a model and reasoning effort, then run a one-shot task or open the in-app conversation.

For field-by-field setup, attachments, plugins, approvals, migration, and troubleshooting, read the [complete user guide](docs/USAGE.md).

## Typical workflow

```text
Add channel → Add model → Choose folder → Select plugins/Skills
            → Attach files → Run once or chat → Review approvals
```

The selected task folder is the only workspace passed to the supplemental process. Changing models or channels does not restart official Codex Desktop.

## Security model

| Data or behavior | Handling |
|---|---|
| API keys | Stored in macOS Keychain under a provider-specific account. Never bundled in the repository or app. |
| Provider configuration | Stored by this companion and injected per process. |
| `~/.codex/config.toml` | Read only when discovering existing plugin configuration; never rewritten by this app. |
| `CODEX_HOME` | Never changed. |
| Official Codex process | Never restarted or terminated by this app. |
| In-app conversations | Started as ephemeral App Server threads with persistence disabled. |
| Attachments | Copied into a temporary task directory and removed after the task. |

See [SECURITY.md](SECURITY.md) before sharing logs, screenshots, or bug reports.

## Built-in starting point

The default channel is configured for the original AIBot Responses-compatible endpoint and contains these model entries:

- `alibaba/deepseek-v4-flash-0731`
- `alibaba/qwen3.8-max`
- `zhipu/glm-5.2`

No API key is included. The DeepSeek entry remains marked with a provider-availability warning because endpoint compatibility may differ from the other models.

You can add arbitrary additional channels and models from Settings, provided the endpoint is compatible with the OpenAI Responses protocol expected by the bundled Codex CLI.

## Requirements and limitations

- Apple-silicon Mac running macOS 13 or later.
- Codex Desktop installed with its bundled CLI available at `/Applications/ChatGPT.app/Contents/Resources/codex`.
- A third-party endpoint compatible with the OpenAI Responses protocol.
- The downloadable build is ad-hoc signed, not Apple-notarized.
- Token statistics depend on the provider returning usage information.
- Provider quality, model availability, tool support, and billing are controlled by the selected provider—not this app.

## Build from source

```bash
git clone https://github.com/moqingfen/codex-with-openais-enemies.git
cd codex-with-openais-enemies
./scripts/test.sh
./scripts/build.sh
```

The app bundle is created under `dist/`. The build script compiles the SwiftUI sources, copies the icon and `Info.plist`, applies an ad-hoc signature, and verifies the resulting bundle.

## Project structure

```text
Sources/                 SwiftUI app, App Server client, invocation and Keychain logic
Assets/                  Application icon
docs/                    English and Chinese user guides
scripts/build.sh         Reproducible local app build
scripts/test.sh          Core behavior and isolation checks
SECURITY.md              Credential handling and security reporting
CHANGELOG.md             Release history
LICENSE                  MIT License
```

## Roadmap

- Provider connection test and model discovery.
- Export and import of provider/model profiles without credentials.
- More granular per-model capability metadata.
- Notarized distribution when signing infrastructure is available.
- UI screenshots and short demo video.

## Contributing

Bug reports, compatibility notes, documentation improvements, and focused pull requests are welcome. Please read [CONTRIBUTING.md](CONTRIBUTING.md) first and remove credentials, personal paths, prompts, and task content from diagnostic material.

## License

Released under the [MIT License](LICENSE). Copyright © 2026 moqingfen.

## Like the idea?

If this companion makes third-party models easier to use without disturbing your Codex workspace, please [star the repository](https://github.com/moqingfen/codex-with-openais-enemies) ⭐. Stars help other macOS Codex users discover the project and help prioritize the roadmap.

## Disclaimer

This is an independent companion application and is not affiliated with, endorsed by, or distributed by OpenAI. “Codex” and “OpenAI” are trademarks of their respective owner.
