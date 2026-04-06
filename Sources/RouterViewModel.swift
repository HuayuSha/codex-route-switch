import AppKit
import Foundation

@MainActor
final class RouterViewModel: ObservableObject {
    @Published var providerName = "codexzh"
    @Published var localBaseURL = "http://127.0.0.1:8787/v1"
    @Published var selectedRoute = "codexzh"
    @Published var resetRoute = "codexzh"

    @Published var codexzhBaseURL = "https://api.codexzh.com/v1"
    @Published var codexzhKey = ""
    @Published var route4399aiBaseURL = "https://api.4399ai.cn/v1"
    @Published var route4399aiKey = ""
    @Published var codexSharedBaseURL = "https://api.codexzh.com/v1"
    @Published var codexSharedKey = ""

    @Published var activeMode = "codexzh"
    @Published var lastResetDate = "-"
    @Published var switchedAt = "-"
    @Published var statusMessage: String?
    @Published var hasError = false

    private let manager = RouterManager()

    var configPath: String { manager.configPath.path }
    var authPath: String { manager.authPath.path }
    var routerConfigPath: String { manager.routerConfigPath.path }
    var menuBarTitle: String {
        switch activeMode {
        case "codex_shared": return "S"
        case "4399ai": return "4"
        default: return "Z"
        }
    }

    func load() {
        do {
            let settings = try manager.loadSettings()
            let state = manager.loadState()
            providerName = settings.providerName
            localBaseURL = settings.localBaseURL
            selectedRoute = settings.selectedRoute
            resetRoute = settings.resetRoute
            codexzhBaseURL = route(named: "codexzh", in: settings)?.baseURL ?? "https://api.codexzh.com/v1"
            codexzhKey = route(named: "codexzh", in: settings)?.apiKey ?? ""
            route4399aiBaseURL = route(named: "4399ai", in: settings)?.baseURL ?? "https://api.4399ai.cn/v1"
            route4399aiKey = route(named: "4399ai", in: settings)?.apiKey ?? ""
            codexSharedBaseURL = route(named: "codex_shared", in: settings)?.baseURL ?? codexzhBaseURL
            codexSharedKey = route(named: "codex_shared", in: settings)?.apiKey ?? ""
            activeMode = state.activeMode
            lastResetDate = state.lastResetDate
            switchedAt = state.switchedAt ?? "-"
            statusMessage = "配置已升级成更通用的 `selectedRoute + routes{}` 结构。你手动改只需要盯 `selectedRoute` 和 `routes`。"
            hasError = false
        } catch {
            statusMessage = error.localizedDescription
            hasError = true
        }
    }

    func save() {
        do {
            try manager.saveSettings(buildSettings())
            try manager.activate(routeName: selectedRoute.trimmingCharacters(in: .whitespacesAndNewlines))
            load()
            statusMessage = "已保存通用路由配置，并切到 `\(selectedRoute)`。"
            hasError = false
        } catch {
            statusMessage = error.localizedDescription
            hasError = true
        }
    }

    func applySelectedRoute() {
        do {
            try manager.activate(routeName: selectedRoute.trimmingCharacters(in: .whitespacesAndNewlines))
            load()
            statusMessage = "已切到 `\(selectedRoute)`。"
            hasError = false
        } catch {
            statusMessage = error.localizedDescription
            hasError = true
        }
    }

    func switchToRoute(_ routeName: String) {
        selectedRoute = routeName
        applySelectedRoute()
    }

    func openFile(_ path: String) {
        let targetURL = URL(fileURLWithPath: path).deletingLastPathComponent()
        let candidates = [
            URL(fileURLWithPath: "/Applications/Visual Studio Code.app"),
            URL(fileURLWithPath: "/Applications/Visual Studio Code - Insiders.app")
        ]

        if let appURL = candidates.first(where: { FileManager.default.fileExists(atPath: $0.path) }) {
            let configuration = NSWorkspace.OpenConfiguration()
            NSWorkspace.shared.open([targetURL], withApplicationAt: appURL, configuration: configuration) { _, _ in }
        } else {
            NSWorkspace.shared.open(targetURL)
        }
    }

    private func buildSettings() -> RouterSettings {
        RouterSettings(
            providerName: providerName,
            localBaseURL: localBaseURL,
            selectedRoute: selectedRoute,
            resetRoute: resetRoute,
            fallbackOrder: ["codexzh", "4399ai", "codex_shared"],
            routes: [
                RouteDefinition(name: "codexzh", label: "codexzh", baseURL: codexzhBaseURL, apiKey: codexzhKey),
                RouteDefinition(name: "4399ai", label: "4399ai", baseURL: route4399aiBaseURL, apiKey: route4399aiKey),
                RouteDefinition(name: "codex_shared", label: "codex_shared", baseURL: codexSharedBaseURL, apiKey: codexSharedKey)
            ]
        )
    }

    private func route(named routeName: String, in settings: RouterSettings) -> RouteDefinition? {
        settings.routes.first(where: { $0.name == routeName })
    }
}
