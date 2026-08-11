# Codex with OpenAI's Enemies

<img src="Assets/AppIcon-1024.png" alt="Codex with OpenAI's Enemies icon" width="128">

An unofficial macOS companion for Codex Desktop that runs supplemental, OpenAI Responses-compatible model providers without changing the official Codex model configuration, task folders, or chat history.

## Highlights

- Multiple independent model channels, each with its own provider ID, Base URL, and API key.
- Searchable model list with channel filtering and model add, edit, delete, and selection.
- Provider-scoped model identity, so the same API model ID can exist under different channels.
- In-app ephemeral multi-turn chat, streaming output, inline approvals, attachments, and token statistics.
- Read-only discovery of installed Codex plugins and Skills.
- Compact Claude-inspired side panel with collapsed task status.
- Chinese and English interface.

## Security and isolation

- API keys are stored in macOS Keychain, not in source files or `UserDefaults`.
- Provider overrides are passed only to the spawned Codex process.
- The app does not write `~/.codex/config.toml`.
- The app does not change `CODEX_HOME`.
- The app does not restart or replace official Codex Desktop.
- In-app chat threads are ephemeral and do not enter official Codex chat history.

Do not commit API keys, `.env` files, exported Keychain data, or personalized Codex configuration to this repository.

## Requirements

- macOS 13 or later on Apple silicon.
- Codex Desktop installed with its bundled CLI at `/Applications/ChatGPT.app/Contents/Resources/codex`.
- An OpenAI Responses-compatible third-party endpoint.

## Download

Download the signed ad-hoc macOS build from [GitHub Releases](../../releases/latest).

Because the app is ad-hoc signed rather than notarized, macOS may require you to approve the first launch in **System Settings → Privacy & Security**.

## Build

```bash
./scripts/build.sh
```

The app bundle is created under `dist/`.

Run the non-networked core checks with:

```bash
./scripts/test.sh
```

## Default channel

The bundled default profile targets the AIBot Responses-compatible endpoint and includes the three original model entries:

- `alibaba/deepseek-v4-flash-0731`
- `alibaba/qwen3.8-max`
- `zhipu/glm-5.2`

No API key is bundled. Add credentials in **Settings → Models → Model channels** after launch.

## Disclaimer

This is an independent companion application and is not affiliated with, endorsed by, or distributed by OpenAI. “Codex” and “OpenAI” are trademarks of their respective owner.
