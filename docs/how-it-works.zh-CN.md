# 工作原理

## 数据流程

1. 菜单栏 App（`KimiQuotaLite`）每 5 分钟或手动触发一次刷新。
2. 刷新时先解析凭据：优先读 macOS 钥匙串里的 API Key；否则查找 `~/.kimi-code/credentials/kimi-code.json`（新版 Kimi Code CLI 写入）与 `~/.kimi/credentials/kimi-code.json`（旧版），取修改时间最新的一个。
3. 用凭据向 `https://api.kimi.com/coding/v1/usages` 发起 `GET` 请求，请求头带 `Authorization: Bearer <token>`、`User-Agent: KimiCLI/1.6`、`Accept: application/json`。
4. 解析响应，把 Kimi 的窗口结构映射到与 Codex 版相同的数据模型，写入快照文件，菜单栏和小组件据此渲染。

## 接口与字段映射

`GET /coding/v1/usages` 是 Kimi CLI 的 `/usage` 命令自用的接口（未公开文档）。实测响应的关键部分：

```json
{
  "user": { "membership": { "level": "LEVEL_ADVANCED" } },
  "usage":   { "limit": "100", "used": "3",  "remaining": "97", "resetTime": "2026-07-26T00:48:10.191705Z" },
  "limits": [
    { "window": { "duration": 300, "timeUnit": "TIME_UNIT_MINUTE" },
      "detail": { "limit": "100", "used": "13", "remaining": "87", "resetTime": "2026-07-19T05:48:10.191705Z" } }
  ]
}
```

映射规则：

- `limits[]` 中 `window.duration == 300` 且 `timeUnit == "TIME_UNIT_MINUTE"` 的 `detail` → **5 小时窗口**（菜单栏主显示、小组件主环）。
- 顶层 `usage` → **每周额度**（secondary 窗口，时长按 10080 分钟显示）。
- `remaining / limit × 100` = 剩余百分比。注意 `limit`/`remaining` 是**字符串**，解析时同时兼容数字（上游字段有过漂移）。
- `resetTime` 是 ISO-8601（带小数秒），解析时兼容无小数秒格式。
- `user.membership.level` → 套餐标签（`LEVEL_ADVANCED` → `Advanced`，未知的 `LEVEL_X_Y` 按词首大写回退）。
- `totalQuota` 恒为 99（上游已知 bug），`parallel` 与额度无关，均忽略。

## User-Agent 门控

接口校验 `User-Agent` 必须是 `KimiCLI/x.y` 形式，否则返回 403。App 固定发送 `KimiCLI/1.6`。如果官方收紧该校验，需要更新该字符串。

## Token 刷新

- access token 有效期约 900 秒。每次刷新前检查 `expires_at`，不足 300 秒时先刷新：
  `POST https://auth.kimi.com/api/oauth/token`（`application/x-www-form-urlencoded`，字段 `client_id`、`grant_type=refresh_token`、`refresh_token`；client_id 用 Kimi Code 官方公开值 `17e5f671-d194-4dfb-9706-5516cb48c098`）。
- refresh token 是**轮换制**：响应里的新 `refresh_token` 会连同新 `access_token`、新 `expires_at`（当前时间 + `expires_in`）一起**原子写回**凭据文件（先写临时文件再 `replaceItemAt`，权限 0600，父目录 0700）。写回前会重读文件，避免覆盖 CLI 并发写入的字段。
-  usages 请求返回 401 且当前用的是 CLI 凭据时，强制刷新一次 token 并重试一次；仍失败则进入「未登录」状态。
- API Key（`sk-kimi-`）不刷新，401/403 直接进入「未登录」状态。

## 未登录与自动恢复

找不到凭据文件且未设置 API Key 时，菜单显示「未登录 Kimi · 查看登录方法」，点击可看到 `~/.kimi-code/bin/kimi login` 的指引。每次刷新都会重新探测凭据文件，因此登录后无需重启 App，下一次刷新自动恢复。

## 小组件数据共享

快照结构与 Codex 版相同：`WidgetQuotaSnapshot { windows: [WidgetQuotaWindow], fetchedAt }`，经三个候选路径读写（App Group 容器、`~/Library/Application Support/KimiQuotaLite/`、显式 Group Containers 路径），以兼容正式签名与 ad-hoc 构建。小组件扩展本身不联网，只读快照文件；主 App 保存快照后调用 `WidgetCenter.reloadTimelines` 触发刷新。

## 与 Codex 版的差异

| 维度 | Codex 版 | Kimi 版 |
|---|---|---|
| 数据来源 | 本地 `codex app-server --stdio`（JSON-RPC） | HTTPS `api.kimi.com`（REST） |
| 鉴权 | 借用 Codex 桌面版登录态，不碰 token | 读取 CLI 凭据文件 / Keychain API Key，自行刷新 |
| 外发请求 | 无 | 仅 `auth.kimi.com`、`api.kimi.com` |
| 沙箱 | 主 App 非沙箱 | 主 App 非沙箱（读取凭据文件所需） |

## 已知限制

- 接口未公开文档，字段或 UA 门控可能变化；解析已做宽容处理（字符串/数字兼容、双 ISO 格式、未知会员等级回退），但官方调整仍需跟进。
- refresh token 轮换下，若 Kimi CLI 与 App 同时刷新，CLI 可能要求重新 `kimi login`（低概率，无数据损失）。
