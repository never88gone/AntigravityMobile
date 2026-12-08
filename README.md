# 糖葫芦重力 (THL Antigravity)

> 基于 **Antigravity CLI (`agy`)** 打造的跨平台客户端与桌面远程控制台，支持 **macOS、Windows、iOS、Android** 四端协同。
> 支持**多 Gemini Pro 会员账号池无缝切换与实时额度监控**，让您在手机上随时遥控电脑完成 Antigravity 的全部开发与 Agent 操作。

- **应用名称**：`糖葫芦重力`
- **包名 / Bundle ID**：`com.never88gone.antigravitymobile`
- **Apple Team ID**：`876385K952`
- **依赖 CLI**：Antigravity CLI (`agy` `1.5.25+`)

---

## 一、整体架构设计（C/S 协同双模方案）

### 1. 为什么采用「桌面直连 + 手机远程桥接」架构？
1. **平台沙盒与二进制限制**：iOS 严格禁止应用在沙盒内下载并执行第三方 CLI 子进程，Android 普通应用目录也受限无法像桌面端一样运行完整开发环境。
2. **代码与凭据都在电脑端**：用户的代码仓库、本地开发工具链、MCP 服务以及多个 Gemini Pro 会员的 OAuth 钥匙串凭据均运行在 macOS / Windows 桌面端。
3. **双端统一抽象**：本工程在 Dart 层抽象了统一的 `AntigravityClient` 接口，桌面端直连本地 CLI（`DesktopCliEngine`），同时自动拉起内置的 `HostBridgeServer`；移动端（或另一台电脑）通过 `RemoteBridgeClient` 连接宿主机，两套模式共享完全一致的业务模型与交互体验。

```mermaid
flowchart LR
  subgraph Mobile["手机端 / 远程端 (iOS · Android · 跨机桌面)"]
    UI["糖葫芦重力 UI<br/>(对话台 / 会员池 / 工作区 / 主机 / 设置)"]
    DISC["DiscoveryService<br/>(mDNS + UDP 广播 + HTTP 子网扫描)"]
    QR["QrScannerScreen<br/>(扫码 thlagy://pair)"]
    RC["RemoteBridgeClient<br/>(HTTP REST + WebSocket)"]
    UI --> RC
    DISC --> RC
    QR --> RC
  end

  subgraph Desktop["桌面宿主机 (macOS · Windows)"]
    HB["HostBridgeServer<br/>(:18920 HTTP/WS + Bearer Token + mDNS 广播)"]
    ENG["DesktopCliEngine<br/>(流式运行 / 中止 / 状态聚合)"]
    ACC["DesktopAccountService<br/>+ CredentialVault (加密账号池)"]
    ENV["CliEnvironmentService<br/>(路径探测 / 代理透传 / settings.json)"]
    WS["DesktopWorkspaceService<br/>(目录浏览 / 文件预览 / 会话管理)"]

    HB --> ENG
    ENG --> ACC
    ENG --> ENV
    ENG --> WS
  end

  subgraph OS["宿主机系统层"]
    AGY["Antigravity CLI (agy)"]
    KC["macOS Keychain / Windows Credential Manager"]
    FS["本地代码工作区 & ~/.gemini/"]
    ENG --> AGY
    ACC --> KC
    ENV --> FS
    WS --> FS
  end

  RC <-->|"局域网 / 内网穿透<br/>HTTP + WebSocket (/ws)"| HB
```

---

## 二、核心技术方案详解

### 1. Antigravity CLI (`agy`) 调度与实时流式对话
- **本地目录检测与图形化选择**（`CliEnvironmentService` + `CliPathPickerCard`）：
  - 支持「检测本地 agy 目录」自动扫描并合并去重 `~/.local/bin`、`~/.gemini/bin`、`/opt/homebrew/bin`、`/usr/local/bin`、Windows `%USERPROFILE%\.local\bin` / `%LOCALAPPDATA%\Programs\antigravity` / `%APPDATA%\npm` 及系统 `PATH`（`which -a` / `where`）下所有候选版本；
  - 支持桌面端「选择 agy 目录」或「选择可执行文件」（传入目录时自动识别其中的 `agy` / `agy.exe` / `agy.cmd`），在 macOS 下同时通过 `MacosBookmarkService` 生成持久化 Security-Scoped Bookmark，兼顾普通版与 App Store 沙盒版授权。
- **macOS GUI 代理透传**（`CliEnvironmentService.buildCliEnv`）：
  - macOS 打包后的 `.app` 不会继承终端 Shell 的代理环境变量，因此在执行 `agy` 前自动调用 `scutil --proxy` 读取系统 HTTP/HTTPS 代理并注入 `http_proxy` / `https_proxy`，保证在复杂网络环境下正常访问 Google 服务。
- **NDJSON 流式事件解析**（`DesktopCliEngine.sendPrompt`）：
  - 以工作区目录为 `workingDirectory`，启动 `agy -p <prompt> --output-format stream-json`，按参数透传：
    - `--conversation <id>`（断点续聊）
    - `--model <id>`（通过 `agy models` 动态获取）
    - `--mode`（`default` / `accept-edits` / `auto` / `plan`）
    - `--effort`（`low` / `medium` / `high` / `xhigh` / `max`）
    - `--dangerously-skip-permissions`（免确认执行）与 `--sandbox`（OS 沙盒隔离）
  - 按行解码 `init`、`step_update`（含思考过程、工具调用 `tool_info` 参数/输出/耗时、增量文本 `text_delta`）和 `result`（终态汇总与 `TokenUsage`），实时渲染可折叠工具轨迹卡片，并支持通过 `SIGINT` 随时中止当前运行。

### 2. 多 Gemini Pro 会员账号池与无缝切换方案
- **底层鉴权存储机制**：
  - `agy` CLI 通过系统安全钥匙串读写当前活跃账号的 OAuth 凭据（macOS Keychain 中 `service = "gemini"`, `account = "antigravity"`；Windows Credential Manager 中 `TargetName = "gemini"`）。
- **加密账号保管库（`CredentialVault`）**：
  - 所有账号快照存储在应用私有支持目录下的 `account_vault_v1.enc`（配套独立随机 256-bit 主密钥 `.vault_key`，POSIX 权限 `600`），采用随机 Nonce + SHA-256 密钥流加密落盘，确保磁盘无明文凭据。
  - **远程零泄密设计**：当 `HostBridgeServer` 向手机端返回账号列表时，仅下发脱敏模型 `AccountProfile.toPublicJson()`（仅含 `id`、`email`、`label`、`tier`、`is_active`、`has_credential`、`quota`），**绝对不向网络下发任何 Token 原文**。
- **核心账号操作流程**（`DesktopAccountService`，全部经过 `_serialized` 串行互斥锁防并发冲突）：
  1. **自动纳管本机当前账号**：首次查询账号列表时，若库为空且系统钥匙串已有登录态，自动纳管为主账号并从凭据载荷 / `~/.gemini/antigravity-cli/cli.log` 的 `applyAuthResult` 提取真实邮箱。
  2. **新增会员账号登录（`loginNewAccount`）**：
     - 先备份当前钥匙串凭据，防止未保存账号被覆盖丢失；
     - 清除当前系统钥匙串条目后调用 `agy acp --login` 唤起浏览器完成 Google OAuth 登录；
     - 登录完成后捕获新凭据、调用 `agy usage --json` 校验额度并解析邮箱入库；若用户中途取消或登录失败，自动回滚恢复原账号凭据。
  3. **一键秒级切号（`switchAccount`）**：
     - 运行对话期间禁止切号防止状态错乱；空闲时将目标会员凭据写回系统钥匙串，立即刷新新账号配额与活跃状态。
  4. **批量配额巡检与智能优选（`refreshAllQuotas` / `switchToBestAccount`）**：
     - 依次临时切换凭据执行 `agy usage --json`（拉取 **5 小时动态额度 `5h`** 与 **本周总配额 `weekly`** 及其重置倒计时），检测完成后自动恢复原活跃账号；
     - 「切至最高余量号」按可用度评分 `0.7 * fiveHourRemaining + 0.3 * weeklyRemaining`（任一项耗尽归零）自动选中最优 Gemini Pro 会员并完成切换。

### 3. 桌面端远程桥接（`HostBridgeServer`）与配对发现
- **安全鉴权**：桌面端首次启动生成 28 位高熵随机 `Bearer Token`（持久化于配置，可随时一键轮换重置）。
- **三模局域网自动发现与扫码配对**：
  - **mDNS / Bonjour**（`_thl-agy._tcp`）：原生零配置服务广播与发现；
  - **UDP 广播信标**（`18921` 端口，`LanUdpResponder` / `LanUdpScanner`）：桌面端周期性主动广播上线信标并即时响应移动端全网/子网广播探测包，跨越部分 mDNS 限制；
  - **并发 HTTP 子网快扫**（`LanSubnetScanner`）：针对本机私网 `/24` 网段与本地/模拟器地址并发探测 `/health` 端点，兜底应对 AP 隔离、多网卡或系统 Bonjour 权限受限环境（全程不暴露配对 `Token`）。
  - **扫码与链接配对**：桌面端自动筛选本机非回环 IPv4（优先 `192.168.*` / `10.*` / `172.*`），生成配对 URI：
    `thlagy://pair?host=<ip>&port=18920&token=<token>&name=<hostname>`
    并通过 `qr_flutter` 渲染二维码，手机端使用 `mobile_scanner` 扫码一秒配对。
- **通信接口清单**：
  - **WebSocket**（`/ws`）：接收 `prompt` / `cancel` / `ping` 指令，实时推送 `agent_stream`（逐帧转推 `AgentStreamEvent`）与 `agent_done`。
  - **HTTP REST**：
    - `GET /health`、`/api/v1/status`、`/api/v1/models`、`/api/v1/tools`
    - `GET /api/v1/accounts`、`POST /api/v1/accounts/{save-current|login|switch|switch-best|label|delete|quota}`
    - `GET /api/v1/conversations`、`POST /api/v1/conversations/delete`
    - `GET /api/v1/workspaces`、`POST /api/v1/workspaces/active`、`POST /api/v1/files/{list|read}`
    - `GET|POST /api/v1/settings`、`POST /api/v1/remote-control`、`POST /api/v1/runs/cancel`

### 4. 工作区、会话与高级 CLI 控制
- **工作区文件浏览器与代码预览**：支持切换电脑端工作目录（桌面端可直接从工作台顶部下拉或调用原生目录选择器切换，左右双栏同时支持展开文件树并点击 `@` 一键引用到对话），以及右侧无阻塞等宽代码只读预览（最高 256KB）。
- **CLI 与 IDE 历史会话管理及提示词导出**：聚合 `~/.gemini/antigravity/conversations`、CLI 数据库及本地历史记录，支持桌面三栏左侧双模面板搜索筛选、跨源智能上下文接力续聊、右侧内联提示词时间线与一键复用/导出完整 Markdown 记录，以及清理历史会话。
- **桌面端 Antigravity 原生联动中心**：宽屏三栏工作台右侧集成操控中心，支持一键在 Antigravity IDE 中打开当前工作区、一键在系统终端启动交互式 `agy`、管理 Remote Control 守护进程、启停局域网手机遥控代理与扫码弹窗、实时查看 MCP/插件/Agents，支持 `⌘N`、`⌘B`、`⌘I`、`⌘L` 及 `Enter` 发送 / `Shift+Enter` 换行等桌面快捷键。
- **工具集与官方 Remote Control 守护进程**：集成查看 `agy mcp list`、`agy plugin list`、`agy agents`，并支持远程触发 `agy remote-control start|status|stop`。

---

## 三、工程目录结构与代码规范

本仓库严格遵守四项工程规范：
1. **按功能分目录存放**：`models/`、`services/`、`state/`、`theme/`、`widgets/`、`screens/`；
2. **一文件仅一个类**（含枚举、组件、数据模型与服务类）；
3. **单文件/单类不超过 500 行**（当前所有源码文件均控制在 485 行以内）；
4. **全局颜色唯一集中管理**：所有静态色值只定义在 [`lib/theme/app_colors.dart`](lib/theme/app_colors.dart)，其余文件一律引用 `AppColors` 或 `Theme.of(context).colorScheme`。

```text
lib/
├── main.dart                                 # 应用入口 (ThlAntigravityApp)
├── models/                                   # 独立数据模型（一文件一类）
│   ├── account_profile.dart                  # 会员账号档案（含本地加密/远程脱敏序列化）
│   ├── agent_stream_event.dart               # CLI NDJSON 流式事件模型
│   ├── chat_message.dart / chat_step.dart    # 对话消息与工具/思考步骤模型
│   ├── cli_model_info.dart / cli_settings_model.dart / cli_candidate.dart
│   ├── conversation_summary.dart / execution_mode.dart / reasoning_effort.dart
│   ├── host_status.dart / remote_host_config.dart / workspace_entry.dart
│   ├── quota_bucket.dart / quota_summary.dart / token_usage.dart
├── services/                                 # 业务引擎、钥匙串保管库与网络桥接
│   ├── antigravity_client.dart               # 统一客户端抽象接口
│   ├── cli_environment_service.dart          # CLI 探测、代理环境与 settings.json
│   ├── credential_vault.dart                 # 加密多账号池与系统钥匙串/凭据管理器读写
│   ├── desktop_account_service.dart          # 多账号登录、切号、批量配额检测与优选
│   ├── desktop_workspace_service.dart        # 工作区目录浏览、历史会话聚合与消息记录提取
│   ├── conversation_context_builder.dart     # IDE/跨源历史会话前置上下文与提示词接力构建器
│   ├── conversation_history_service.dart     # 多源历史对话索引、CLI/IDE 来源标记与本地快照读写
│   ├── conversation_transcript_reader.dart   # transcript.jsonl 与 SQLite FTS 历史消息解析器
│   ├── desktop_launcher_service.dart         # 桌面端 Antigravity IDE、终端及文件管理器联动服务
│   ├── desktop_cli_engine.dart               # 桌面端 CLI 调度门面与 stream-json 执行器
│   ├── host_bridge_server.dart               # 桌面端内嵌 HTTP + WS + mDNS 桥接服务端
│   ├── lan_udp_responder.dart                # 桌面端 UDP 广播信标应答与心跳广播
│   ├── lan_udp_scanner.dart                  # 客户端 UDP 广播探测扫描器
│   ├── lan_subnet_scanner.dart               # 客户端并发 HTTP /health 子网快扫器
│   ├── macos_bookmark_service.dart           # macOS 原生文件选择与沙盒安全书签持久化
│   ├── remote_bridge_client.dart             # 移动端/跨机端远程客户端实现
│   └── discovery_service.dart                # 三模局域网服务发现协调器 (mDNS + UDP + HTTP)
├── state/                                    # 拆分后的响应式状态层
│   ├── app_controller.dart                   # 顶层状态协调器
│   ├── desktop_workbench_state.dart          # 三栏桌面工作台、文件预览与外部联动状态
│   ├── cli_path_state.dart                   # CLI 目录扫描与路径选取状态
│   ├── host_connection_state.dart            # 主机连接与发现状态
│   ├── account_pool_state.dart               # 多账号池与忙碌态
│   └── chat_session_state.dart               # 流式对话与运行控制状态
├── theme/
│   ├── app_colors.dart                       # 全局唯一颜色定义中心
│   └── app_theme.dart                        # 深空暗色 / 极简浅色双主题
├── widgets/                                  # 可复用 UI 卡片与组件
│   ├── account_card.dart / account_quick_switcher_sheet.dart / quota_progress_bar.dart
│   ├── chat_composer.dart / chat_message_bubble.dart / step_timeline_card.dart
│   ├── workbench_top_bar.dart / workbench_compact_bar.dart / pairing_qr_dialog.dart
│   ├── workbench_left_dock.dart / workbench_right_inspector.dart / workbench_status_bar.dart / workbench_empty_state.dart
│   ├── antigravity_control_panel.dart / prompt_timeline_panel.dart / file_preview_panel.dart / prompt_export_sheet.dart
│   ├── markdown_message_view.dart / code_block_builder.dart
│   └── host_bridge_card.dart / cli_settings_card.dart / cli_path_picker_card.dart / contact_links_card.dart
└── screens/                                  # 主功能页面
    ├── home_shell.dart                       # 自适应 5 Tab 侧边栏 / 底部导航壳层
    ├── chat_screen.dart                      # 对话控制台
    ├── accounts_screen.dart                  # Gemini Pro 多会员切换中心
    ├── workspace_screen.dart                 # 工作区文件、历史会话与工具守护页
    ├── settings_hosts_screen.dart            # 主机连接、三模局域网发现与二维码配对页
    ├── settings_screen.dart                  # 设置一级导航菜单页（跳转至各独立子页面）
    ├── settings/                             # 设置各功能独立子页面
    │   ├── settings_appearance_screen.dart   # 外观与主题模式页
    │   ├── settings_cli_path_screen.dart     # 本机 agy 目录扫描与系统路径选择页
    │   ├── settings_cli_policy_screen.dart   # CLI 全局策略页
    │   ├── settings_contact_screen.dart      # 官方联系方式页（官网/邮箱/Telegram）
    │   └── settings_about_screen.dart        # 应用版本与主机环境详情页
    └── qr_scanner_screen.dart                # 移动端相机扫码配对页
```

---

## 四、多平台证书配置与构建指引

### 1. Android（已接入统一公共签名）
- `android/app/build.gradle.kts` 自动按优先级加载签名配置：
  1. `android/key.properties` 或项目根 `key.properties`
  2. `/Volumes/MacintoshData/Work/MY/Project/publicinfo/google/key.properties`（Release 使用 `thl.jks`，Debug 使用 `thl_debug.jks`）
  3. 环境变量 `ANDROID_KEYSTORE_PATH`、`ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS`、`ANDROID_KEY_PASSWORD`
- 构建 Release APK：
  ```bash
  flutter build apk --release
  ```

### 2. macOS（DMG 独立分发 + Mac App Store 沙盒双模式适配）
- **独立 DMG 直连版**：默认使用 `macos/Runner/Release.entitlements`（关闭 App Sandbox），支持直接访问本机 `~/.local/bin/agy`、`~/.gemini` 与系统钥匙串，并通过 `ProcessInfo.beginActivity` 禁用 App Nap 保证手机连接不休眠。
- **Mac App Store 上架版**：工程已预置 `macos/Runner/AppStore.entitlements`（启用 `app-sandbox`、`network.client/server`、`files.user-selected.read-write` 与 `files.bookmarks.app-scope`）、`macos/Runner/PrivacyInfo.xcprivacy`、`macos/ExportOptionsAppStore.plist` 及 `LSApplicationCategoryType` 分类配置；通过 `AppDelegate.swift` 的 Security-Scoped Bookmark 持久化授权用户选取的目录。注意提交 Mac App Store 审核时，若需在沙盒内执行用户本地 CLI 需明确声明由用户通过系统文件面板显式授权访问。
- Bundle ID：`com.never88gone.antigravitymobile`，Team ID：`876385K952`。

### 3. iOS（Xcode 15.0+ & App Store 合规）
- 已配置 `IPHONEOS_DEPLOYMENT_TARGET = 15.0`、Bundle ID `com.never88gone.antigravitymobile`、Team ID `876385K952`，在 `Info.plist` 声明相机、相册、本地网络、Bonjour（`_thl-agy._tcp`）、非豁免加密声明（`ITSAppUsesNonExemptEncryption = false`）与外链查询白名单（`https`/`http`/`mailto`/`tg`），并已配置主 App `ios/Runner/PrivacyInfo.xcprivacy`。
- 无签名编译检查：
  ```bash
  flutter build ios --release --no-codesign
  ```
- 正式签名打包 IPA 前，请在 Xcode 打开 `ios/Runner.xcworkspace` 开启自动签名，或通过 App Store Connect API Key 为 `com.never88gone.antigravitymobile` 签发描述文件后由 GitHub Actions 自动上传 TestFlight 公开测试组。

### 4. Windows
- 已配置窗口标题 `糖葫芦重力` 及多分辨率图标 `windows/runner/resources/app_icon.ico`。
- 在 Windows 环境安装 Visual Studio C++ 桌面开发工作负载后运行：
  ```bash
  flutter build windows --release
  ```

### 5. App 图标重新生成
若需替换母版图标（`assets/branding/app_icon_master.jpg`），执行以下命令即可一键重新生成 iOS、macOS、Android、Windows 四端全部尺寸图标：
```bash
python3 tool/generate_app_icons.py
```

---

## 五、快速上手指南

1. **安装 Antigravity CLI**（宿主机电脑）：
   ```bash
   curl -fsSL https://antigravity.google/cli/install.sh | bash
   ```
2. **启动桌面端「糖葫芦重力」**：
   - 应用自动检测本机 `agy` CLI 并启动 `HostBridgeServer`（端口 `18920`）。
   - 进入 **「会员池」** 页面：点击 **「纳管本机当前账号」** 保存当前登录态，再点击 **「新增会员登录」** 依次完成其余 Gemini Pro 会员的 Google OAuth 登录；之后可随时点击 **「批量刷新额度」** 或 **「切至最高余量号」**。
3. **手机端连接电脑遥控**：
   - 确保手机与电脑处于同一局域网（或通过内网穿透暴露宿主机端口并勾选 HTTPS/WSS）；
   - 在手机端 **「主机」** 页面点击 **「扫码连接电脑」**，扫描电脑端 **「主机/设置」** 页面展示的配对二维码，或直接点击局域网自动发现的主机完成配对；
   - 连接后即可在手机端发起对话、查看实时工具步骤与代码高亮、远程切换电脑上的 Gemini Pro 会员账号、浏览项目文件及恢复历史会话。

---

## 六、测试与质量检查

```bash
flutter analyze
flutter test
```
