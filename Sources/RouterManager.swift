import Foundation

struct RouteDefinition {
    var name: String
    var label: String
    var baseURL: String
    var apiKey: String
}

struct RouterSettings {
    var providerName: String
    var localBaseURL: String
    var selectedRoute: String
    var resetRoute: String
    var fallbackOrder: [String]
    var routes: [RouteDefinition]
}

struct RouterState {
    var activeMode: String
    var lastResetDate: String
    var switchedAt: String?
}

enum RouterError: LocalizedError {
    case missingFile(String)
    case invalidBaseURL
    case invalidRouteName

    var errorDescription: String? {
        switch self {
        case .missingFile(let path):
            return "找不到文件：\(path)"
        case .invalidBaseURL:
            return "请输入合法的上游 base URL"
        case .invalidRouteName:
            return "线路名不能为空，且只能使用字母、数字、`-`、`_`、`.`"
        }
    }
}

final class RouterManager {
    let codexHome: URL
    let configPath: URL
    let authPath: URL
    let routerConfigPath: URL
    let statePath: URL

    init(fileManager: FileManager = .default) {
        let env = ProcessInfo.processInfo.environment
        let homePath: String
        if let configured = env["CODEX_HOME"], !configured.isEmpty {
            homePath = configured
        } else {
            homePath = fileManager.homeDirectoryForCurrentUser.appendingPathComponent(".codex").path
        }
        codexHome = URL(fileURLWithPath: homePath)
        configPath = codexHome.appendingPathComponent("config.toml")
        authPath = codexHome.appendingPathComponent("auth.json")
        routerConfigPath = codexHome.appendingPathComponent("etc/codexzh-router.json")
        statePath = codexHome.appendingPathComponent("tmp/codexzh-router-state.json")
    }

    func loadSettings() throws -> RouterSettings {
        guard FileManager.default.fileExists(atPath: routerConfigPath.path) else {
            throw RouterError.missingFile(routerConfigPath.path)
        }
        let data = try Data(contentsOf: routerConfigPath)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]

        if let routes = json["routes"] as? [String: Any] {
            let fallbackOrder = json["fallbackOrder"] as? [String] ?? Array(routes.keys)
            let definitions = fallbackOrder.compactMap { routeName -> RouteDefinition? in
                guard let route = routes[routeName] as? [String: Any] else { return nil }
                return RouteDefinition(
                    name: routeName,
                    label: route["label"] as? String ?? routeName,
                    baseURL: route["baseUrl"] as? String ?? "",
                    apiKey: route["apiKey"] as? String ?? ""
                )
            }
            return RouterSettings(
                providerName: json["providerName"] as? String ?? "codexzh",
                localBaseURL: json["localBaseUrl"] as? String ?? "http://127.0.0.1:8787/v1",
                selectedRoute: json["selectedRoute"] as? String ?? definitions.first?.name ?? "codexzh",
                resetRoute: json["resetRoute"] as? String ?? "codexzh",
                fallbackOrder: fallbackOrder,
                routes: definitions
            )
        }

        let legacyPrimary = json["upstreamBaseUrl"] as? String ?? "https://api.codexzh.com/v1"
        let legacyRoutes = [
            RouteDefinition(name: "codexzh", label: "codexzh", baseURL: legacyPrimary, apiKey: json["primaryApiKey"] as? String ?? ""),
            RouteDefinition(name: "4399ai", label: "4399ai", baseURL: json["extraBaseUrl"] as? String ?? "https://api.4399ai.cn/v1", apiKey: json["extraApiKey"] as? String ?? ""),
            RouteDefinition(name: "codex_shared", label: "codex_shared", baseURL: json["backupBaseUrl"] as? String ?? legacyPrimary, apiKey: json["backupApiKey"] as? String ?? "")
        ]
        return RouterSettings(
            providerName: "codexzh",
            localBaseURL: "http://127.0.0.1:8787/v1",
            selectedRoute: json["preferredRoute"] as? String ?? "codexzh",
            resetRoute: "codexzh",
            fallbackOrder: ["codexzh", "4399ai", "codex_shared"],
            routes: legacyRoutes
        )
    }

    func loadState() -> RouterState {
        guard let data = try? Data(contentsOf: statePath),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return RouterState(activeMode: "codexzh", lastResetDate: "-", switchedAt: nil)
        }
        return RouterState(
            activeMode: json["active"] as? String ?? "codexzh",
            lastResetDate: json["lastResetDate"] as? String ?? "-",
            switchedAt: json["switchedAt"] as? String
        )
    }

    func saveSettings(_ settings: RouterSettings) throws {
        try validateRouteName(settings.selectedRoute)
        try validateRouteName(settings.resetRoute)
        for route in settings.routes {
            try validateRouteName(route.name)
            try validateBaseURL(route.baseURL)
        }

        try FileManager.default.createDirectory(at: routerConfigPath.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: statePath.deletingLastPathComponent(), withIntermediateDirectories: true)

        var routesJSON: [String: Any] = [:]
        for route in settings.routes {
            routesJSON[route.name] = [
                "label": route.label,
                "baseUrl": route.baseURL.trimmingCharacters(in: .whitespacesAndNewlines),
                "apiKey": route.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
            ]
        }

        let json: [String: Any] = [
            "version": 2,
            "providerName": settings.providerName,
            "localBaseUrl": settings.localBaseURL,
            "selectedRoute": settings.selectedRoute.trimmingCharacters(in: .whitespacesAndNewlines),
            "resetRoute": settings.resetRoute.trimmingCharacters(in: .whitespacesAndNewlines),
            "dailyReset": ["hour": 0, "minute": 0],
            "fallbackOrder": settings.fallbackOrder,
            "routes": routesJSON,
            "insufficientPatterns": ["insufficient", "余额", "quota", "credit", "billing", "balance", "额度"],
            "listenHost": "127.0.0.1",
            "listenPort": 8787
        ]
        let data = try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: routerConfigPath, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: routerConfigPath.path)

        try ensureCodexConfig(providerName: settings.providerName, localBaseURL: settings.localBaseURL)
    }

    func activate(routeName: String) throws {
        try validateRouteName(routeName)
        var settings = try loadSettings()
        guard let route = settings.routes.first(where: { $0.name == routeName }) else {
            throw RouterError.invalidRouteName
        }
        let state: [String: Any] = [
            "active": route.name,
            "lastResetDate": Self.todayString(),
            "switchedAt": ISO8601DateFormatter().string(from: Date())
        ]
        let stateData = try JSONSerialization.data(withJSONObject: state, options: [.prettyPrinted, .sortedKeys])
        try stateData.write(to: statePath, options: .atomic)
        let authData = try JSONSerialization.data(withJSONObject: ["OPENAI_API_KEY": route.apiKey], options: [.prettyPrinted, .sortedKeys])
        try authData.write(to: authPath, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: authPath.path)

        settings.selectedRoute = route.name
        try saveSettings(settings)
    }

    private func ensureCodexConfig(providerName: String, localBaseURL: String) throws {
        guard FileManager.default.fileExists(atPath: configPath.path) else {
            throw RouterError.missingFile(configPath.path)
        }
        let text = try String(contentsOf: configPath, encoding: .utf8)
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

        for i in lines.indices {
            if lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("model_provider") {
                let indent = String(lines[i].prefix { $0 == " " || $0 == "\t" })
                lines[i] = "\(indent)model_provider = \"\(providerName)\""
                break
            }
        }

        var inside = false
        for i in lines.indices {
            let trimmed = lines[i].trimmingCharacters(in: .whitespaces)
            if trimmed == "[model_providers.\(providerName)]" {
                inside = true
                continue
            }
            if inside, trimmed.starts(with: "[") && trimmed.hasSuffix("]") {
                break
            }
            if inside, trimmed.hasPrefix("base_url = ") {
                let indent = String(lines[i].prefix { $0 == " " || $0 == "\t" })
                lines[i] = "\(indent)base_url = \"\(localBaseURL)\""
            }
        }

        try (lines.joined(separator: "\n") + "\n").write(to: configPath, atomically: true, encoding: .utf8)
    }

    private func validateBaseURL(_ value: String) throws {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), url.scheme != nil, url.host != nil else {
            throw RouterError.invalidBaseURL
        }
    }

    private func validateRouteName(_ value: String) throws {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              trimmed.range(of: #"^[A-Za-z0-9._-]+$"#, options: .regularExpression) != nil else {
            throw RouterError.invalidRouteName
        }
    }

    private static func todayString() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.timeZone = TimeZone.current
        return formatter.string(from: Date())
    }
}
