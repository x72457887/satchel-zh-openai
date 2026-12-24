# Satchel 1.6.0 轻量定制版：实现说明

## 1. 源码基线

| 项目 | 结果 |
| --- | --- |
| 任务给定地址 | `https://github.com/epicenter-so/satchel`（该地址当前返回 404，`epicenter-so` 组织下无公开仓库） |
| 实际源码仓库 | `https://github.com/art-ship-it/satchel`（项目当前公开仓库） |
| 版本标签 | `v1.6.0` |
| 上游 commit | `2b4515172d835c989e609d1af77a4f1ed1f30757`（2026-12-11，Merge PR #6 connectors-1.6） |
| 工作目录 | `satchel-minimal/src` |
| 本地基线 | `main` 分支基线提交 `f2e6121`，标签 `upstream-v1.6.0` |
| 开发分支 | `feature/minimal-zh-openai`（提交 `4bc963e`） |

构建环境（来自 `Package.swift`、`scripts/build_app.sh`、`Resources/Info.plist`）：

- Swift 5.9 tools version，Swift 5 语言模式，无第三方 Swift 包依赖。
- 最低系统：macOS 14.0（`LSMinimumSystemVersion = 14.0`，`platforms: [.macOS(.v14)]`）。
- 官方构建脚本用 `swiftc` 直接编译 `Sources/Satchel/*.swift`，目标 `arm64-apple-macos14.0`，链接 SwiftUI / AppKit，随后 ad hoc 签名并打包。
- `swift build` / `swift test` 亦可使用；`scripts/build_app.sh` 需要 macOS + Xcode 或 Command Line Tools。
- 当前工作机为 Windows，**未执行 Swift 编译与运行验证**；已完成静态校验（见第 6 节），需在 macOS 上做一次 `swift test` 与 `scripts/build_app.sh`。

原有机制确认：

- 本地化机制：**原本没有**任何 `.lproj`、`Localizable.strings`、`NSLocalizedString` 或 `LocalizedStringKey` 封装，全部为硬编码英文。
- Ollama 架构：应用自带私有 Ollama 引擎，固定 `http://127.0.0.1:11435`，`OLLAMA_MODELS`/`OLLAMA_HOST` 由 `AppModel.startEngine()` 注入，模型存于工作区 `Models/`。
- 聊天请求：`AppModel.chatStream()`（`/api/chat`，`stream: true`，逐行 NDJSON）、`chatOnce()`（`/api/chat`，`stream: false`，用于快速提问、网页检索规划、摘要、标题）、`chatMessage()` + `runWithTools()`（`/api/chat` + `tools`，用于电脑控制）。
- 设置存储：`Configuration/settings.json`，类型为 `[String: String]`，由 `loadSettings()` / `saveSettings()` 读写；API 密钥、令牌等敏感项放 `Configuration/connections.json`（权限 0600）经 `Connections.readSecret/writeSecret` 读写。
- 聊天记录：`Conversations/conversations.json`。
- 模型抽象：**没有通用 Provider 抽象**；但所有模型调用都收敛在 `AppModel` 的三个私有方法 `chatStream`、`chatOnce`、`chatMessage` 中，因此可以在不改调用方的前提下按后端分发。

## 2. 源码审查结论（对应八个问题）

1. **Ollama 模型选择**：`modelName`（对话）、`codeModelName`（代码模式）、`visionModelName`（带图片）与 `installedModels`（`/api/tags`）；`chooseModel(hasImages:)` 按模式与图片选择，`modelIsInstalled` 校验。
2. **发送聊天请求**：`URLSession.shared` 向 `endpoint + "/api/chat"` POST JSON（`model`、`messages`、`stream`、`keep_alive`、`options`），流式使用 `bytes(for:)` + `lines`。
3. **流式输出**：逐行解析 JSON，读取 `message.content` 累加到 `full`，节流（约 0.12s）写入 `@Published streamingText`，完成后去除 ` thinking` 块并返回；取消依赖 Task cancellation。
4. **聊天记录存储**：`Conversation` / `ChatMessage` 的 `Codable` 数组，写入 `Conversations/conversations.json`，带备份与原子写入（`StorageSafety.write`）。
5. **应用设置存储**：`Configuration/settings.json`（`[String: String]`），`connections.json` 存密钥；`loadSettings` 逐键读取并做白名单校验。
6. **是否已有 Provider 抽象**：无；仅存在 `chatStream` / `chatOnce` / `chatMessage` 三个统一出口，适合作为最小侵入接入点。
7. **最小修改位置**：`AppModel` 的设置读写、`chooseModel`、三个聊天方法分发、`send()` / `runQuickAsk()` 的就绪判断、`warmUpChatModel`、`readAttachments`；新增 `ThirdPartyProvider.swift` 与 `ThirdPartySettingsView.swift`；`SettingsScreen` 增加一个区块；`Sidebar` 状态显示。
8. **能否用独立 Provider 文件完成大部分工作**：可以。OpenAI 兼容协议相关的 URL 拼装、消息转换、错误解析、SSE 解析、非流式请求全部放在 `ThirdPartyProvider.swift`；`AppModel` 仅保留流式循环与状态管理，便于复用 `streamingText`。

## 3. 最小修改计划

1. 新增 `ThirdPartyProvider.swift`：纯函数式协议适配（URL、请求、消息格式转换、错误体解析、SSE/响应解析、非流式 completion）。
2. 新增 `Localization.swift`：`L(_:)` 与 `LF(_:_:)` 两个薄封装，基于 `Localizable.strings`，英文原文即 key。
3. 修改 `AppModel`：
   - 新增 `chatProvider` / `thirdPartyName` / `thirdPartyBaseURL` / `thirdPartyModelID` / `thirdPartyAPIKey`，后端名、Base URL、模型 ID 存 `settings.json`，API Key 存 `connections.json`（键名 `thirdPartyAPIKey`）。
   - `chatStream` / `chatOnce` 开头按 `usesThirdParty` 分发；`chatMessage` 在第三方模式下直接拒绝（电脑控制工具不路由到第三方）。
   - `send()`、`runQuickAsk()` 在第三方模式下不再要求本地引擎 `isReady`，改为校验 `thirdPartyReady`；`usingTools` 在第三方模式下为 false；图片在第三方模式下按 OpenAI `image_url` data URL 发送。
   - `warmUpChatModel()` 第三方模式下跳过；`refreshInstalledModels()` 仍只管理本地 Ollama。
   - 成功状态行改为显示第三方服务名。
4. 新增 `ThirdPartySettingsView.swift` 并在 `SettingsScreen` 的“AI 模型”页签加入「第三方模型」区块。
5. 侧边栏状态显示第三方模型名称/未配置状态。
6. 本地化：中文资源 `zh-Hans.lproj/Localizable.strings` + `InfoPlist.strings`，英文 `en.lproj/Localizable.strings`；`Info.plist` 声明 `CFBundleLocalizations = [en, zh-Hans]`；`build_app.sh` 复制 `.lproj`；`AppModel` 与各视图中的动态字符串改为 `L()` / `LF()` / `String(localized:)`，静态 SwiftUI 字面量依赖 `Localizable.strings` 自动本地化。

## 4. 第三方模型支持细节

- 协议：仅使用 OpenAI Chat Completions：`POST {Base URL}/chat/completions`，`Authorization: Bearer <API Key>`，`Content-Type: application/json`。
- Base URL 归一化：去掉尾部 `/`；若已包含 `/chat/completions` 则不再重复追加；仅接受 `http` / `https` 且必须有 host。
- 流式：`stream: true`，逐行解析 SSE `data:`，读取 `choices[0].delta.content`，`data: [DONE]` 结束；`reasoning_content` 不显示；兼容服务端在流式请求下直接返回 JSON 错误体的情况。
- 非流式：读取 `choices[0].message.content`，用于网页检索规划、摘要、自动标题、快速提问与重试。
- 错误：优先解析 `error.message` / `error` / `message` / `detail`，统一显示为「第三方服务返回了错误 (HTTP 状态码): 详情」。
- 图片：历史中的 `images`（本地 JPEG base64）转换为 `content: [{"type":"text",...},{"type":"image_url","image_url":{"url":"data:image/jpeg;base64,..."}}]`。
- 配置字段与存储：
  - `chatProvider`: `ollama`（默认）或 `thirdparty`
  - `thirdPartyName`, `thirdPartyBaseURL`, `thirdPartyModelID` → `Configuration/settings.json`
  - `thirdPartyAPIKey` → `Configuration/connections.json`（0600，与 GitHub/Google/邮箱密钥同一机制）
- 界面：设置 → AI 模型 → 第三方模型（模型来源选择、服务名称、API Base URL、API Key（SecureField）、模型 ID、保存按钮与就绪状态提示）；键盘回车或离开页面也会保存。
- 保持不变的本地能力：本地 Ollama 模型列表、下载/删除、视觉模型、绘图（Bonsai / Draw Things / Ollama 图像模型）、语音、电脑控制工具、网页搜索规划（在第三方模式下由第三方模型完成规划，失败时回退到原有规则）、本地标题与摘要（改由第三方模型生成）。

## 5. 简体中文本地化

- 机制：macOS 标准 `.lproj/Localizable.strings`。`CFBundleDevelopmentRegion = en`，同时提供 `en.lproj` 与 `zh-Hans.lproj`，系统按 macOS 语言偏好与 `CFBundleLocalizations` 自动选择；英文环境保持英文，无需手动切换。
- 规模：共 817 条 key（两份文件一致），校验脚本确认：0 条语法错误、0 条重复 key、占位符（`%@` / `%lld` / `%d` / `%%`）完全一致、0 条缺失。
- 覆盖范围：主窗口（聊天、侧边栏、顶栏、记忆、文件、快速提问）、设置全部页签（外观/对话/AI 模型/第三方模型/语音/电脑控制/连接/备份/邮件/更新/存储与隐私/危险区域/快速访问）中的静态与动态文案、首次设置向导、AppModel 的状态/思考提示/错误/弹窗/通知、模型与语音显示名等。
- 不翻译：内部键名、JSON 字段、协议名（Ollama、OpenAI Chat Completions、GitHub 等）、URL、模型 ID、程序标识符、提示词（发送给模型的系统提示与工具 schema 保持英文）。
- 新增文件：`Sources/Satchel/Localization.swift`，`Resources/en.lproj/Localizable.strings`，`Resources/zh-Hans.lproj/Localizable.strings`，`Resources/zh-Hans.lproj/InfoPlist.strings`。
- 构建改动：`scripts/build_app.sh` 增加复制 `Resources/*.lproj` 到 `Satchel.app/Contents/Resources/`；`Resources/Info.plist` 增加 `CFBundleLocalizations`。
- 说明：`swift run` 未经 `build_app.sh` 打包时不会自动带上 `.lproj`，此时 `L()` 回退为英文 key，不影响运行；发布构建请使用 `scripts/build_app.sh`。

## 6. 验证情况

已执行（静态，Windows 环境）：

- 全部新增/修改 Swift 文件括号配对检查（改动行无线程/括号失衡；两处告警经核对为未改动的上游文件与原始 raw string 引起的解析器误报）。
- 本地化 key 采集与生成脚本 `satchel-minimal/tools/`：`keys.py`、`extra_keys.py`、`gen_strings.py`、`check_strings.py`。
  - 代码中可自动采集的 key 739 个，其余为参数、三元表达式及新增文案，合计 817 条全部有中文翻译。
  - `zh-Hans.lproj/Localizable.strings` 与 `en.lproj/Localizable.strings` 各 819 行（817 条），占位符一致性检查 0 处不匹配。
- 新增单元测试 `Tests/SatchelTests/ThirdPartyProviderTests.swift`（URL 归一化、消息与图片转换、错误解析、SSE/非流式内容提取）。

未执行（需 macOS）：

- `swift test`（含 6 个新增第三方 Provider 测试与原有测试）。
- `VERSION=1.6.0 scripts/build_app.sh` 生成 `Satchel.app`。
- 手工联调：DeepSeek（`https://api.deepseek.com/v1` + `deepseek-chat`）、OpenAI（`https://api.openai.com/v1` + 模型 ID）的流式/非流式、图片、网页规划、快速提问、中文/英文系统界面切换。

## 7. 已知限制与后续建议

1. **未在 macOS 上编译**：当前环境为 Windows，无法运行 Swift 编译器；首次在 Mac 上请先运行 `swift test` 与 `scripts/build_app.sh`，若编译器提示类型或可用性细节，按提示微调即可（第三方与本地化代码均为标准 Foundation/SwiftUI API，最低 macOS 14 满足 `String(localized:)`、`URLSession.bytes(for:)`）。
2. **第三方模式下不提供电脑控制工具**：`usingTools` 被强制关闭，`chatMessage` 对第三方模式返回明确错误提示；这是为保持“最小侵入”的有意取舍，避免把 Ollama 工具调用格式硬套到 OpenAI 协议。本地 Ollama 模式下的电脑控制完全不受影响。
3. **连接器/邮件/动作描述的动态文案**：`Connections.swift`、`Connectors.swift`、`Mail.swift`、`Actions.swift` 中用于工具 schema、动作摘要与部分状态提示的字符串仍为英文；这些主要在模型侧或次级操作日志中出现。设置面板的静态标题、按钮、说明已本地化。若需要 100% 覆盖，可按 `tools/untranslated.py` 的报告继续逐项处理。
4. **API Key 存储**：沿用项目现有的 `Configuration/connections.json`（0600）机制，而非 Keychain；安全性依赖 Satchel 文件夹自身的磁盘保护措施，与项目原有令牌/邮箱密码策略一致。
5. **第三方模型能力差异**：是否支持图片、`stream`、严格的 `Authorization: Bearer` 取决于所选服务；错误会原样展示在对话中。未实现自动拉取 `/models` 列表或“测试连接”按钮，以保持改动最小。
6. **上游地址**：任务中的 `epicenter-so/satchel` 已不可访问，本次以 `art-ship-it/satchel` 的 `v1.6.0` 标签为源码基线；若你另有 1.6.0 的发布 zip 或内部镜像，可与基线提交比对确认一致。

## 8. 审计复核修复（第二轮）

针对独立审计报告逐项核对后的处理（对应提交 `06d63a6` 之后的修复提交）：

- 编译：`AppModel.swift` 图片进度标签将 `Substring` 传入 `%lld`，改为 `Int(...) ?? 0`（已在 `06d63a6` 修复）。`Localization.swift` 的 `LF` 改为向 `String(format:locale:arguments:)` 传入 `[CVarArg]` 数组，去掉 `getVaList`；审计称原写法必然编译失败，但实际 Mac 编译未在该文件报错，此处仅为消除歧义并按 Apple 推荐写法统一。
- 第三方响应：修正流式路径思考块清理正则的笔误（漏写起始标签）；`ThirdPartyProvider.complete` 增加同类清理，避免推理块进入标题、摘要与快速提问。
- 本地化：补齐第三方设置页 8 条字段标签/提示、模式副标题与输入框占位符、听写按钮提示、记忆空状态等 14 条 key；修正中文「对话内存已使用约 %lld%%」的单 `%`；本地化状态判断不再依赖英文前缀（听写状态改为比较本地化文案，备份成功改用独立布尔量 `backupSucceeded`）。
- 第三方请求：Base URL 归一化改用 `URLComponents` 的 percent-encoded path，兼容带查询参数的地址（如 `?api-version=...`）；非流式与流式均接受任意 2xx；`http://` 地址在设置页显示明文传输警告。
- 图片与 OCR：第三方模式下仍先做本地 OCR 作为兜底；若服务以 400/415/422 拒绝 `image_url`，自动改为仅发送 OCR 文字的请求一次，并在回复末尾说明。
- 密钥文件：`Connections.writeSecret` 改为先在目标目录以 0600 创建临时文件，再原子替换并设置权限，消除先写后 chmod 的短暂可读窗口。
- 其他：备份页补充单条记忆的英文单复数形式；应用退出时补存第三方设置；本地模式下不再显示「未配置」就绪标签。
- 仍未处理（记录为残余风险）：`URLSession` 默认跟随重定向的跨主机行为未禁配；`Connections/Connectors/Mail/Actions` 中模型侧动态文案仍为英文。
