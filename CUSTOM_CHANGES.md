# 定制改动说明（相对上游 Satchel 1.6.0）

## r1 · 简体中文 + 第三方模型（OpenAI 兼容）

- 新增简体中文界面（`Resources/zh-Hans.lproj`、`Localizable.strings`、`InfoPlist.strings`），随系统语言切换。
- 新增 OpenAI Chat Completions 兼容的第三方模型配置（服务名、Base URL、API Key、模型 ID），保留原 Ollama 本地模型。
- API Key 存放于 `Configuration/connections.json`（0600 权限、原子写入）。

## r2 · 第三方模型的受限工具调用

在 r1 基础上，为第三方模型（如 DeepSeek、gpt-4o-mini）接通 OpenAI 风格的 function calling，复用原有工具循环、审批弹窗与安全检查，不新增工具实现。

- `ThirdPartyProvider.swift`
  - `completeWithTools`：非流式请求，仅携带 `tools`（不显式传 `tool_choice`，由服务按 OpenAI 默认的 auto 处理），返回 `choices[0].message`（`content` 可为 null，`tool_calls` 为 OpenAI 结构）。
  - `openAIMessages(from:)`：把内部工具对话转换为 OpenAI 格式——assistant 的 `tool_calls` 转为 `{id, type, function:{name, arguments:<JSON 字符串>}}`，随后的 `role: "tool"` 结果按调用顺序配回对应的 `tool_call_id`。
  - `allowedToolNames` / `allowedTools(from:)`：第三方模型可用的工具白名单，仅限提醒事项、备忘录与笔记文件夹。
- `AppModel.swift`
  - `usingTools` 不再排除第三方模型（仍需：电脑控制开启、Talk 模式、本轮无图片）。
  - `chatMessage` 在第三方分支调用 `completeWithTools`；Ollama 分支不变。
  - `runWithTools` 中第三方模型只拿到白名单筛选后的工具；执行层再校验一次 `allowedToolNames`，服务返回白名单外名称时直接拒绝并回传 `REFUSED` 结果（不执行）。
  - 缺少函数体的调用在两侧同时忽略；缺少名称的调用回传错误结果，保证 `tool_calls` 与 `role:/"tool/"` 一一配对。
  - 第三方模型读取任意连接类工具（含提醒事项、备忘录、笔记文件夹）后同样置 `tainted`，本轮写入被拦截；本地 Ollama 路径沿用上游 `ActionSafety.bringsInOutsideText` 规则不变。
  - 第三方模型的 `TOOLS` 系统提示改为只描述提醒事项、备忘录、笔记文件夹三类工具。
- 白名单（10 个，全部为原有连接工具）：
  `reminders_list`、`reminders_add`、`reminders_complete`、
  `notes_search`、`notes_read`、`notes_add`、
  `vault_list`、`vault_search`、`vault_read`、`vault_add`
- 不向第三方模型提供：`run_command`、`applescript`、屏幕控制、邮件、`write_file`、GitHub/Google/Notion/Todoist 等工具。
- 记忆：读取沿用原有系统提示自动注入（第三方模型本就可读）；写入沿用原有"记住……"本地触发与记忆界面；长文本记忆由模型通过笔记文件夹（`vault_*`）读写 `.md` 文件。
- 安全行为：写操作每次弹窗审批；只读操作在"改动前询问"模式下自动执行；读过外部文本后本轮禁止写入（`tainted`，第三方模型范围更严：读取提醒事项/备忘录/笔记文件夹也会触发）；只允许访问所选笔记文件夹内的 `.md/.txt`，不能覆盖已有文件或越出目录。
- 本地化更新：第三方设置页说明文字、错误提示各 1 条。
- 测试：`ThirdPartyProviderTests` 新增白名单筛选、工具消息配对两组用例。

## r3 · 审计修复

- 修复两份 `Localizable.strings` 第 512 行多余的引号（`""key"" = ""value"";` → `"key" = "value";`），`.strings` 语法恢复合法；删除已无引用的旧 key，中英译文对齐（各 817 条）。
- `AppModel.runWithTools`：增加执行层白名单校验（P1）、缺失名称/函数的 tool_call 配对兜底（P2-2）、第三方模型读取连接数据后置 `tainted`（P2-1）。
- `CUSTOM_CHANGES.md`：修正 `tool_choice` 描述（P3-1）。
