# AGENTS.md — Kimi Quota Widget Lite

> 项目级规则，适用于本仓库全部目录。冲突时优先于全局规则，不覆盖系统安全边界。
> 背景细节：工作原理见 `docs/how-it-works.zh-CN.md`（英文 `how-it-works.md`），安全边界见 `SECURITY.md`。

## 项目一句话

原生 macOS 菜单栏 + 小组件工具，只读显示 Kimi Code 剩余额度。与 codex-quota-widget-lite 同源但独立维护；**不回头改 Codex 版仓库**。

## 硬边界（改代码前必须读）

1. **只读额度，不碰用户数据**：禁止读取对话、会话文件、prompt 历史、项目文件；禁止请求辅助功能/屏幕录制权限。`test.sh` 内置禁词扫描（`AXUIElement`、`session_index`、`/v1/messages` 等），命中即失败——不要绕过该扫描。
2. **外发请求仅两个域名**：`auth.kimi.com`（刷新 token）与 `api.kimi.com`（查额度）。禁止新增第三方请求、遥测、自动更新下载。
3. **凭据安全**：token/API Key 只出现在钥匙串和 CLI 凭据文件，禁止写入快照、日志、其他任何文件；凭据文件原子写回、权限 0600。
4. **沙箱分工不可改**：主 App 非沙箱（读 CLI 凭据所需）；Widget 扩展必须沙箱、不联网、只读快照文件。
5. **上游接口宽容解析**：`/coding/v1/usages` 未公开文档，字段是字符串数字混合、ISO 时间双格式；解析保持宽容，UA 固定 `KimiCLI/x.y` 形式。改解析逻辑必须同步更新 `docs/how-it-works` 双语文档。
6. **产物禁 Emoji**（全局规则）：菜单栏/小组件 UI 用文字标签与 SF Symbols。

## 构建与验证命令

| 目的 | 命令 |
|---|---|
| 全量验证（改代码后必跑） | `./test.sh` |
| 重新生成 Xcode 工程（改 `project.yml` 后） | `./scripts/generate-project.sh`（需 `brew install xcodegen`） |
| Release 构建（ad-hoc 签名） | `scripts/build.sh`（`SIGNING_IDENTITY` 可覆盖） |
| 安装到本机 | `./install.sh` → `~/Applications/Kimi Quota Lite.app` |
| PKG 安装包 | `./scripts/build-installer.sh` → `.build/installer/` |
| 卸载 | `./uninstall.sh`（`--purge-data` 清快照缓存） |

`test.sh` 依次执行：swiftc 自测二进制（`--self-test`，warnings-as-errors）→ xcodebuild Debug 构建 → plist/entitlements lint → zsh 语法检查 → 禁词扫描。CI（`.github/workflows/ci.yml`）就是跑 `./test.sh`，本地过了 CI 才过。

## 结构要点

- `Sources/`：主 App（`AppDelegate`、`KimiUsageService`、`QuotaVisuals`、`main`）+ 共享的 `WidgetSnapshot.swift`（同时编入 Widget target，改动影响两边）。
- `WidgetExtension/`：Widget 扩展，只读快照渲染。
- `project.yml`：XcodeGen 规格，是工程配置的真源；`KimiHelper.xcodeproj` 由它生成，**不手改 xcodeproj**。
- 版本号真源：`Resources/Info.plist`（`CFBundleShortVersionString` / `CFBundleVersion`），构建脚本从中读取。
- Bundle ID：`com.makerjackie.kimi-quota-lite`（Widget 加 `.widget` 后缀）；Keychain service `com.makerjackie.kimi-quota-lite`。
- 部署目标 macOS 13+，Swift 5，Hardened Runtime 开启。

## 文档同步义务

- 改接口解析/token 流程/网络行为 → 同步 `docs/how-it-works.zh-CN.md` 与 `docs/how-it-works.md`。
- 改权限、外发请求、凭据处理 → 同步 `SECURITY.md`。
- 改安装/卸载/命令 → 同步 `README.md` 与 `README.en.md`（双语保持同步）。

## Git 约定

- 仓库尚无首次提交；提交信息用 `type: 简述`（`feat:` / `fix:` / `docs:` / `chore:`）。
- 只提交本轮相关文件；`.build/` 是构建产物不提交（已在 `.gitignore`）。
