<div align="center">

# Kimi Quota Widget Lite

**一个只做一件事的原生 macOS 工具：在菜单栏和系统小组件里显示 Kimi Code 剩余额度**

[![Platform](https://img.shields.io/badge/platform-macOS%2013%2B-black?logo=apple)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5.0-F05138?logo=swift&logoColor=white)](https://swift.org)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![CI](https://github.com/yyswordsman-CN/kimi-quota-widget-lite/actions/workflows/ci.yml/badge.svg)](https://github.com/yyswordsman-CN/kimi-quota-widget-lite/actions/workflows/ci.yml)

[English](README.en.md) · [工作原理](docs/how-it-works.zh-CN.md) · [安全说明](SECURITY.md) · [MIT License](LICENSE)

</div>

---

5 小时窗口还剩多少？每周额度还够吗？重置还要等多久？

不用再打开 [kimi.com/code/console](https://www.kimi.com/code/console) 查了。这个小工具常驻菜单栏，抬头就能看到剩余百分比和重置倒计时；桌面小组件则把额度环和进度条摆在眼前。

与 [codex-quota-widget-lite](https://github.com/yyswordsman-CN/codex-quota-widget-lite) 同源（MIT），独立维护，可与 Codex 版并存。

<!-- 截图：取消注释并替换为实际截图路径
<div align="center">
  <img src="docs/screenshots/widget-medium-light.png" alt="中号小组件" width="360">
  <img src="docs/screenshots/widget-small-dark.png" alt="小号小组件" width="170">
</div>
-->

## 功能一览

- **菜单栏常驻** — 5 小时窗口剩余百分比 + 重置倒计时，每 5 分钟自动刷新
- **下拉详情** — 5 小时窗口与每周额度的剩余百分比、重置时间、套餐等级、更新时间
- **桌面小组件** — 小号 / 中号两种尺寸，额度环 + 各窗口进度条，深浅色自适应
- **凭据自动维护** — 读取 CLI 登录凭据，access token 过期前自动刷新，长期免干预
- **隐私优先** — 无遥测、无第三方请求、不读对话与项目文件，详见下方隐私边界

## 截图

> 占位 — 待补充菜单栏与小组件实际截图（`docs/screenshots/`）。

## 快速开始

### 1. 一次性凭据准备（二选一）

**方式 A（推荐，零配置）：登录 Kimi Code CLI**

```bash
~/.kimi-code/bin/kimi login
```

按提示完成设备码授权即可。本工具直接读取 CLI 写入的 `~/.kimi-code/credentials/kimi-code.json`，并在 access token 过期前自动刷新。

**方式 B：手动粘贴 API Key**

菜单栏图标 →「设置 Kimi API Key…」，粘贴 Kimi Code 控制台生成的 `sk-kimi-` 开头密钥。密钥只存入 macOS 钥匙串。

未登录时菜单会显示「未登录 Kimi · 查看登录方法」，凭据文件出现后下一次刷新自动恢复。

### 2. 安装

**要求**：macOS 13+、已订阅 Kimi Code（任意等级）、Xcode 与 Command Line Tools

```bash
git clone https://github.com/yyswordsman-CN/kimi-quota-widget-lite.git
cd kimi-quota-widget-lite
./test.sh        # 编译 + 自测 + 全量检查
./install.sh     # 构建并安装到 ~/Applications
```

安装后：桌面右键「编辑小组件」（macOS 14+）或通知中心底部（macOS 13），搜索 **Kimi Quota Lite** 添加。建议保留「登录时启动」。程序仅驻留菜单栏，不显示 Dock 图标。

### PKG 安装程序（分发用）

```bash
./scripts/build-installer.sh   # 输出 .build/installer/Kimi-Quota-Lite-1.0.0.pkg
```

> 未公证的 PKG 仅供个人/小范围测试。公开免提示分发需 Developer ID Installer 签名 + 公证。

## 卸载

```bash
./uninstall.sh                 # 保留缓存快照
./uninstall.sh --purge-data    # 同时清除缓存的额度快照
```

## 隐私边界

应用只读取你自己 CLI 登录产生的凭据文件（或你手动粘贴到钥匙串的 API Key），只向 `auth.kimi.com` 与 `api.kimi.com` 发起只读额度查询。

- 不读取对话、会话文件、项目文件
- 不请求辅助功能 / 屏幕录制权限
- 无遥测、无更新下载、无第三方请求

完整说明见 [工作原理](docs/how-it-works.zh-CN.md) 与 [安全说明](SECURITY.md)。

## 已知限制

`https://api.kimi.com/coding/v1/usages` 是 Kimi CLI 自用、未公开文档的接口，字段或 User-Agent 门控未来可能变化；解析已做宽容处理，但若官方调整需跟进更新。

## License

[MIT](LICENSE) © 2026 yyswordsman-CN
