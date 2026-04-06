# CodexRouteSwitch

一个原生的 macOS 菜单栏小应用，用来在**保持同一个 Codex provider 名称不变**的前提下，切换不同的 OpenAI-compatible 上游线路，从而尽量保持同一组聊天记录。

## 适用场景

- 你希望 `model_provider` 固定不变，避免历史记录因 provider 名不同而分裂
- 你需要在多条上游线路之间手动切换
- 你希望在余额不足、额度耗尽之类的场景下自动回退到下一条线路
- 你希望用一个简单的菜单栏 GUI 管理这些配置，而不是反复手改本地文件

## 配置格式

本项目使用一个更容易手改、也更容易扩展的本地配置结构：

```json
{
  "providerName": "your-provider-name",
  "localBaseUrl": "http://127.0.0.1:8787/v1",
  "selectedRoute": "primary",
  "resetRoute": "primary",
  "fallbackOrder": ["primary", "secondary", "shared"],
  "routes": {
    "primary": { "label": "primary", "baseUrl": "https://api.example.com/v1", "apiKey": "YOUR_KEY" },
    "secondary": { "label": "secondary", "baseUrl": "https://backup.example.com/v1", "apiKey": "YOUR_KEY" },
    "shared": { "label": "shared", "baseUrl": "https://shared.example.com/v1", "apiKey": "YOUR_KEY" }
  }
}
```

## 手动修改时主要看什么

- `selectedRoute`：当前想走哪条线路
- `resetRoute`：每天重置时默认回到哪条线路
- `routes`：每条线路对应的 `baseUrl` / `apiKey`
- `fallbackOrder`：自动回退顺序

## 自动逻辑

- `model_provider` 保持固定，历史记录分组尽量稳定
- `base_url` 指向本地代理，例如 `http://127.0.0.1:8787/v1`
- 当上游返回额度不足、余额不足、quota/credit/billing 等错误时，自动切到下一条线路
- 每天 0 点自动切回 `resetRoute`
- 如果电脑在 0 点时关机，则会在下一次启动或下一次请求时完成归位

## 本地文件

默认使用下面这些本地路径：

- `~/.codex/config.toml`
- `~/.codex/auth.json`
- `~/.codex/etc/codexzh-router.json`
- `~/.codex/tmp/codexzh-router-state.json`

## 安全建议

- 不要把真实 `apiKey` 提交到仓库
- 更推荐通过本地配置文件或环境变量注入密钥
- 发布开源版本前，确认 `.build/`、`dist/`、`.vscode/`、日志、缓存和本机配置都没有被纳入版本控制
