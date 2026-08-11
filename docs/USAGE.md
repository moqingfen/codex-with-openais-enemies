# User Guide

[English](USAGE.md) · [简体中文](USAGE.zh-CN.md) · [Back to README](../README.md)

This guide covers installation, channel and model setup, daily workflows, plugins and Skills, attachments, approvals, usage statistics, migration, and troubleshooting.

## 1. Install the app

1. Open the [latest release](https://github.com/moqingfen/codex-with-openais-enemies/releases/latest).
2. Download `Codex-with-OpenAIs-Enemies-v12-macOS.zip`.
3. Unzip it and move the app to `/Applications`.
4. Open the app.

The build is ad-hoc signed but not Apple-notarized. If macOS blocks the first launch:

1. Open **System Settings → Privacy & Security**.
2. Find the blocked-app notice.
3. Click **Open Anyway** and confirm.

This approval applies only to this companion app. It does not change official Codex Desktop.

## 2. Understand the window

The app is designed as a narrow panel attached to the right side of the screen.

- **Expand:** click the collapsed status window or the left chevron.
- **Collapse:** click the right chevron in the header.
- **Quit:** click the power button. This quits only the companion.
- **Task state:** the collapsed window shows Idle, Running, Approval required, Completed, or Failed.

## 3. Add a model channel

Open **Settings → Models** and click **Add channel**.

| Field | Meaning | Example |
|---|---|---|
| Channel name | Human-readable name shown in the UI. | `AIBot Platform` |
| Channel ID | Local Codex provider identifier. Use letters, numbers, `_`, or `-`. | `aibot` |
| Base URL | Root URL of the OpenAI Responses-compatible API. | `https://example.com/v1` |
| API Key | Credential for this channel. Stored in macOS Keychain. | Your provider key |

Each channel has its own Keychain account. Editing one channel does not replace another channel's credential.

The key icon in the channel list indicates whether a credential is saved. A saved credential does not guarantee that the endpoint or model is available; it only confirms local Keychain storage.

## 4. Add and manage models

Click **Add model** in **Settings → Models**.

1. Choose the model channel.
2. Enter the exact API **Model ID** expected by the provider.
3. Optionally add a display name, model vendor, and usage note.
4. Click **Save and select**.

Models are unique by the combination of channel and API Model ID. The same API Model ID can exist under multiple channels.

Use the search box to match display name, Model ID, or vendor. Use the channel menu to filter the list. Custom models can be edited or deleted. The three bundled models are protected from accidental editing and deletion.

Deleting a custom channel also removes its custom model entries after confirmation. It does not delete files in your task folders or modify official Codex.

## 5. Choose a task folder

Click **Task folder** in the main panel and select the directory the model should work in. You can also drag a folder or supported file onto the panel.

The selected path is passed to the supplemental Codex process as its working directory. The app does not change the folder associated with any official Codex task.

While an in-app chat session is active, folder, model, provider, and reasoning changes are disabled. Click **New conversation** first if you need to change the execution context.

## 6. Choose a model and reasoning effort

The main model picker shows the model display name and its channel. The row below shows the exact runtime Model ID.

Reasoning effort options:

- **Low:** faster and usually less expensive for simple tasks.
- **Medium:** balanced default.
- **High:** deeper reasoning for complex work, with potentially higher latency and token use.

Provider implementations may interpret or ignore reasoning effort differently.

## 7. Use Codex plugins and Skills

Keep **Use Codex plugins** enabled to discover your existing Codex capabilities without copying or modifying their installation state.

- Click the plugin selector to search installed plugins and prioritize one or more for the task.
- Leave plugin selection on **Auto match** to let Codex choose from enabled capabilities.
- Type `$` in the task editor to open the installed Skill list.
- Continue typing after `$` to search Skill names and descriptions.
- Select a Skill to insert its invocation into the prompt.

Plugin and Skill discovery is read-only. Actual plugin behavior still depends on its own installation, authentication, MCP availability, permissions, and compatibility with the selected provider.

In-app multi-turn chat currently requires **Use Codex plugins** to remain enabled. One-shot execution remains available in compatibility mode when it is disabled.

## 8. Add attachments

Click the attachment button in the task editor. Supported categories include:

- PDF
- Word documents (`.doc`, `.docx`)
- PowerPoint presentations (`.ppt`, `.pptx`)
- Spreadsheets and CSV
- Plain text, Markdown, JSON, XML, and source files
- Common image formats

The app stages attachments in a temporary task directory. Images are also passed through Codex's native image option. The temporary directory is removed after completion, cancellation, or conversation cleanup.

The selected provider and model must still be capable of understanding the attachment. Adding a file does not guarantee native document parsing by every model.

## 9. Run a one-shot task

1. Choose a folder, model, reasoning effort, and optional plugins.
2. Write the task and add attachments if needed.
3. Click the primary run button.
4. Review streamed output and status.
5. Stop the task if necessary.

One-shot execution uses an ephemeral Codex invocation and JSON event stream. It cannot run while an in-app conversation exists; start a new conversation to clear the chat context first.

## 10. Use in-app multi-turn chat

Open the conversation view and send the first message. The app starts a Codex App Server with:

- the selected provider and runtime Model ID;
- the selected task folder;
- the chosen reasoning effort;
- history persistence disabled;
- an ephemeral thread.

Follow-up messages stay in that temporary conversation until you click **New conversation**, quit the companion, or the process ends. They do not appear in official Codex Desktop's chat history.

Use **Stop** to interrupt the current turn. Use **New conversation** to discard the current temporary thread and unlock provider, model, folder, and reasoning settings.

## 11. Handle approvals

Tools may request approval before running commands, changing files, or using additional permissions. The conversation displays a dedicated approval card.

- **Deny:** reject the operation.
- **Allow once:** allow this request only.
- **Allow for chat:** when available, approve similar requests for the current temporary session.

Read command text, file paths, and permission details before approving. Provider choice does not remove the need to review tool actions.

## 12. Read token statistics

Open **Settings → Usage** to view task count, input tokens, output tokens, and total tokens. Cached input and reasoning tokens are retained internally when returned.

Statistics are best-effort:

- the provider must return compatible usage data;
- missing usage is not estimated;
- totals cover tasks run inside this companion, not official Codex usage;
- reset clears the companion's local counters only.

## 13. Change language

Open **Settings → General** and select English or 中文. The selection is stored locally and applies immediately to the companion interface.

## 14. Upgrade from V11

V12 migrates the following local settings automatically:

- the default AIBot provider configuration;
- the three bundled models and existing custom models;
- the legacy API key into the default provider's Keychain account;
- selected model and reasoning effort;
- language and token statistics;
- plugin inheritance and selected plugins.

The legacy Keychain item is retained for rollback. Migration does not alter official Codex configuration or history.

## 15. Troubleshooting

| Symptom | What to check |
|---|---|
| No API Key detected | Open the selected channel and save its key. Confirm the row displays the key icon. |
| HTTP 401 or 403 | Verify the key, provider account status, Base URL, and model permission. |
| Model not found | Copy the exact Model ID from the provider. Confirm it belongs to the selected channel. |
| Chat cannot start | Enable **Use Codex plugins**, verify Codex Desktop is installed, and start a new conversation after changing configuration. |
| Plugins or Skills missing | Refresh the plugin library, verify they are enabled in official Codex, and check their local installation. |
| Tool does not work | The selected model/provider may not support the tool protocol or required output format. |
| Attachment ignored | Confirm the model supports the file type and ask it explicitly to read the staged attachment. |
| DeepSeek entry fails | The configured provider's Responses route may not currently support that model even when other models work. |
| Settings are locked | An in-app conversation is active. Open chat and click **New conversation**. |
| macOS blocks launch | Use **System Settings → Privacy & Security → Open Anyway** for the downloaded app. |

## 16. Data and privacy checklist

Before opening an issue:

- remove API keys and authorization headers;
- redact personal paths and usernames;
- remove prompt, attachment, and task content that should remain private;
- avoid uploading exported Keychain items or personalized Codex configuration;
- include app version, macOS version, provider type, and sanitized error text.

For sensitive vulnerabilities, follow [SECURITY.md](../SECURITY.md).
