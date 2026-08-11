# Contributing

Thanks for helping improve Codex with OpenAI's Enemies.

## Before opening an issue

1. Check existing issues and the troubleshooting section in `docs/USAGE.md`.
2. Reproduce the problem with the latest release when practical.
3. Remove API keys, authorization headers, personal paths, prompts, attachments, and private task content.
4. Include the app version, macOS version, provider type, model ID, execution mode, and sanitized error text.

For sensitive vulnerabilities, use the process in `SECURITY.md` rather than a public issue.

## Pull requests

- Keep each pull request focused on one feature or fix.
- Explain the user impact and any compatibility assumptions.
- Preserve the isolation contract: do not write global Codex configuration, switch `CODEX_HOME`, restart official Codex, or persist supplemental chats into official history.
- Never add API keys or provider credentials to fixtures, screenshots, logs, or source.
- Run `./scripts/test.sh` and `./scripts/build.sh` before requesting review.
- Update English and Chinese documentation when changing user-visible behavior.

No external dependency should be added without explaining why it is needed and how it affects privacy, security, and the standalone build.

By submitting a contribution, you agree that it may be distributed under the repository's [MIT License](LICENSE).
