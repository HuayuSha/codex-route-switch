import AppKit
import SwiftUI

struct ContentView: View {
    @ObservedObject var viewModel: RouterViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                heroCard
                statusCard
                editorCard
                footer
            }
            .padding(16)
        }
        .frame(width: 480, height: 760)
        .background(
            LinearGradient(
                colors: [Color(nsColor: .windowBackgroundColor), Color.blue.opacity(0.06)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .onAppear { viewModel.load() }
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Codex Route Switch")
                        .font(.system(size: 18, weight: .semibold))
                    Text("配置文件现在更通用：用 `selectedRoute` 指当前线路，用 `routes` 管各个供应商。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                statusPill(text: pillText, color: pillColor)
            }

            HStack(spacing: 12) {
                statCard(title: "Provider", value: viewModel.providerName)
                statCard(title: "Active Route", value: viewModel.activeMode)
            }
            HStack(spacing: 12) {
                statCard(title: "Selected Route", value: viewModel.selectedRoute)
                statCard(title: "Reset Route", value: viewModel.resetRoute)
            }
        }
        .heroCardStyle()
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Route Control")

            formField(title: "selectedRoute") {
                TextField("codexzh / 4399ai / codex_shared", text: $viewModel.selectedRoute)
                    .textFieldStyle(.roundedBorder)
            }

            formField(title: "resetRoute") {
                TextField("codexzh", text: $viewModel.resetRoute)
                    .textFieldStyle(.roundedBorder)
            }

            HStack(spacing: 10) {
                Button("Apply selectedRoute") { viewModel.applySelectedRoute() }
                    .buttonStyle(.borderedProminent)
                Button("Use codexzh") { viewModel.switchToRoute("codexzh") }
                Button("Use 4399ai") { viewModel.switchToRoute("4399ai") }
                Button("Use codex_shared") { viewModel.switchToRoute("codex_shared") }
            }

            LabeledValue(title: "Router Config", value: viewModel.routerConfigPath)
            LabeledValue(title: "Auth File", value: viewModel.authPath)
            LabeledValue(title: "Codex Config", value: viewModel.configPath)

            if let message = viewModel.statusMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(viewModel.hasError ? .red : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .cardStyle()
    }

    private var editorCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("routes")

            formField(title: "providerName") {
                TextField("codexzh", text: $viewModel.providerName)
                    .textFieldStyle(.roundedBorder)
            }

            formField(title: "localBaseUrl") {
                TextField("http://127.0.0.1:8787/v1", text: $viewModel.localBaseURL)
                    .textFieldStyle(.roundedBorder)
            }

            Divider().padding(.vertical, 2)

            routeEditor(title: "routes.codexzh", baseURL: $viewModel.codexzhBaseURL, apiKey: $viewModel.codexzhKey)
            Divider().padding(.vertical, 2)
            routeEditor(title: "routes.4399ai", baseURL: $viewModel.route4399aiBaseURL, apiKey: $viewModel.route4399aiKey)
            Divider().padding(.vertical, 2)
            routeEditor(title: "routes.codex_shared", baseURL: $viewModel.codexSharedBaseURL, apiKey: $viewModel.codexSharedKey)

            HStack(spacing: 10) {
                Button("Save All") { viewModel.save() }
                    .buttonStyle(.borderedProminent)
                Button("Open Router Config") { viewModel.openFile(viewModel.routerConfigPath) }
                Button("Open Auth") { viewModel.openFile(viewModel.authPath) }
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
            }
        }
        .cardStyle()
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("手动编辑时更简单：主要看 `selectedRoute`，需要扩展供应商时就在 `routes` 里新增条目。")
            Text("当前自动顺序仍然是：codexzh → 4399ai → codex_shared；每天 0 点自动回 `resetRoute`。")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 2)
    }

    private var pillText: String {
        switch viewModel.activeMode {
        case "codex_shared": return "codex_shared Active"
        case "4399ai": return "4399ai Active"
        default: return "codexzh Active"
        }
    }

    private var pillColor: Color {
        switch viewModel.activeMode {
        case "codex_shared": return .orange
        case "4399ai": return .blue
        default: return .green
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 13, weight: .semibold))
    }

    private func formField<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            content()
        }
    }

    private func routeEditor(title: String, baseURL: Binding<String>, apiKey: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            TextField("Base URL", text: baseURL)
                .textFieldStyle(.roundedBorder)
            SecureField("API Key", text: apiKey)
                .textFieldStyle(.roundedBorder)
        }
    }

    private func statCard(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption.monospaced())
                .lineLimit(1)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.65))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func statusPill(text: String, color: Color) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(color.opacity(0.14))
            .foregroundStyle(color)
            .clipShape(Capsule())
    }
}

private struct LabeledValue: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption.monospaced())
                .textSelection(.enabled)
                .lineLimit(3)
        }
    }
}

private extension View {
    func cardStyle() -> some View {
        self
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.regularMaterial)
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.45), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: Color.black.opacity(0.06), radius: 12, y: 4)
    }

    func heroCardStyle() -> some View {
        self
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                LinearGradient(
                    colors: [Color.blue.opacity(0.18), Color.purple.opacity(0.12)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.5), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
