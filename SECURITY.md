# Security

## Credential handling

The app stores API keys in macOS Keychain under service `com.local.codex-supplement-models`, with a separate account for each provider profile. Credentials are injected only into the environment of the spawned Codex process.

API keys, exported Keychain data, `.env` files, and personalized Codex configuration must never be committed to this repository or attached to an issue.

## Reporting a vulnerability

Please open a GitHub security advisory for sensitive reports. For non-sensitive defects, use the issue tracker and remove personal paths, credentials, prompts, and task content from logs or screenshots.

