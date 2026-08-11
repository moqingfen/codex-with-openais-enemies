import Foundation

struct InstalledPlugin: Identifiable, Hashable, Codable, Sendable {
    let id: String
    let name: String
    let marketplace: String
    let enabled: Bool

    var displayName: String {
        name.split(separator: "-").map { part in
            part.prefix(1).uppercased() + part.dropFirst()
        }.joined(separator: " ")
    }
}

struct InstalledSkill: Identifiable, Hashable, Codable, Sendable {
    let id: String
    let name: String
    let description: String
    let source: String

    var invocation: String { "$\(name)" }
}

enum CodexLibrary {
    static func discover() -> ([InstalledPlugin], [InstalledSkill]) {
        (discoverPlugins(), discoverSkills())
    }

    static func discoverPlugins() -> [InstalledPlugin] {
        let configURL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".codex/config.toml")
        guard let text = try? String(contentsOf: configURL, encoding: .utf8) else { return [] }
        return parsePluginConfig(text)
    }

    static func parsePluginConfig(_ text: String) -> [InstalledPlugin] {
        var results: [InstalledPlugin] = []
        var currentID: String?
        var currentEnabled = true

        func appendCurrent() {
            guard let pluginID = currentID else { return }
            let parts = pluginID.split(separator: "@", maxSplits: 1).map(String.init)
            results.append(InstalledPlugin(
                id: pluginID,
                name: parts.first ?? pluginID,
                marketplace: parts.count > 1 ? parts[1] : "local",
                enabled: currentEnabled
            ))
        }

        for rawLine in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.hasPrefix("[") {
                appendCurrent()
                currentID = nil
                currentEnabled = true
                if line.hasPrefix("[plugins."), line.hasSuffix("]") {
                    var value = String(line.dropFirst("[plugins.".count).dropLast())
                    if value.hasPrefix("\"") && value.hasSuffix("\"") {
                        value = String(value.dropFirst().dropLast())
                    }
                    if !value.isEmpty && !value.contains("\".") { currentID = value }
                }
            } else if currentID != nil, line.hasPrefix("enabled") {
                let value = line.split(separator: "=", maxSplits: 1).last?
                    .trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                currentEnabled = value != "false"
            }
        }
        appendCurrent()
        return Array(Dictionary(grouping: results, by: \.id).compactMap { $0.value.last })
            .sorted { lhs, rhs in
                if lhs.enabled != rhs.enabled { return lhs.enabled && !rhs.enabled }
                return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
            }
    }

    static func discoverSkills() -> [InstalledSkill] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let roots = [
            home.appendingPathComponent(".codex/skills"),
            home.appendingPathComponent(".agents/skills"),
            home.appendingPathComponent(".codex/plugins/cache"),
            home.appendingPathComponent(".cache/codex-runtimes/codex-primary-runtime/plugins"),
        ]
        var byName: [String: InstalledSkill] = [:]
        let keys: [URLResourceKey] = [.isRegularFileKey, .isDirectoryKey]

        for root in roots where FileManager.default.fileExists(atPath: root.path) {
            guard let enumerator = FileManager.default.enumerator(
                at: root,
                includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else { continue }
            for case let url as URL in enumerator where url.lastPathComponent == "SKILL.md" {
                guard let skill = readSkill(at: url) else { continue }
                let key = skill.name.lowercased()
                if let existing = byName[key] {
                    if sourceRank(skill.source) < sourceRank(existing.source) { byName[key] = skill }
                } else {
                    byName[key] = skill
                }
            }
        }
        return byName.values.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    static func readSkill(at url: URL) -> InstalledSkill? {
        guard let data = try? Data(contentsOf: url),
              let text = String(data: data.prefix(24_000), encoding: .utf8) else { return nil }
        return parseSkillMetadata(text, path: url.path)
    }

    static func parseSkillMetadata(_ text: String, path: String) -> InstalledSkill? {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var rawName: String?
        var description = ""
        var readingDescription = false

        for line in lines.prefix(80) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed == "---", rawName != nil { break }
            if trimmed.hasPrefix("name:") {
                rawName = cleanYAMLValue(String(trimmed.dropFirst("name:".count)))
                readingDescription = false
            } else if trimmed.hasPrefix("description:") {
                let value = cleanYAMLValue(String(trimmed.dropFirst("description:".count)))
                if value == ">" || value == "|" || value.isEmpty {
                    readingDescription = true
                } else {
                    description = value
                    readingDescription = false
                }
            } else if readingDescription {
                if line.hasPrefix(" ") || line.hasPrefix("\t") {
                    if !trimmed.isEmpty { description += (description.isEmpty ? "" : " ") + trimmed }
                } else {
                    readingDescription = false
                }
            }
        }

        let fallback = URL(fileURLWithPath: path).deletingLastPathComponent().lastPathComponent
        guard var name = rawName, !name.isEmpty || !fallback.isEmpty else { return nil }
        if name.isEmpty { name = fallback }
        if let prefix = pluginPrefix(for: path), !name.contains(":") {
            name = "\(prefix):\(name)"
        }
        return InstalledSkill(
            id: name,
            name: name,
            description: description.isEmpty ? "已安装的 Codex Skill" : description,
            source: path
        )
    }

    private static func cleanYAMLValue(_ value: String) -> String {
        var result = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if (result.hasPrefix("\"") && result.hasSuffix("\"")) ||
            (result.hasPrefix("'") && result.hasSuffix("'")) {
            result = String(result.dropFirst().dropLast())
        }
        return result
    }

    private static func pluginPrefix(for path: String) -> String? {
        let components = URL(fileURLWithPath: path).pathComponents
        if let cacheIndex = components.firstIndex(of: "cache"),
           cacheIndex + 2 < components.count,
           components[cacheIndex + 1].hasPrefix("openai-") {
            return components[cacheIndex + 2]
        }
        if let skillsIndex = components.lastIndex(of: "skills"), skillsIndex > 0,
           let pluginsIndex = components[..<skillsIndex].lastIndex(of: "plugins"),
           pluginsIndex + 1 < skillsIndex {
            let candidate = components[pluginsIndex + 1]
            if !candidate.hasPrefix("openai-") { return candidate }
            if pluginsIndex + 2 < skillsIndex { return components[pluginsIndex + 2] }
        }
        return nil
    }

    private static func sourceRank(_ source: String) -> Int {
        if source.contains("/.codex/skills/") && !source.contains("codex-skills-collection") { return 0 }
        if source.contains("/.agents/skills/") { return 1 }
        if source.contains("/.codex/skills/") { return 2 }
        return 3
    }
}
