# mousecheck · 别漏了

[![CI](https://github.com/51132314/mousecheck/actions/workflows/ci.yml/badge.svg)](https://github.com/51132314/mousecheck/actions/workflows/ci.yml)
MoonBit 包：[51132314/mousecheck](https://mooncakes.io/docs/51132314/mousecheck)（mooncakes 暂时只收 0 开头的版本号，那里的 0.1.3 就是 v1.0.4）

> **mousecheck** keeps a checklist of what you asked an AI coding assistant to do, checks each item against the assistant's final reply, and asks it to finish what it skipped before it stops. Every decision is made by one MoonBit engine, used by a Windows floating window, a command-line hook for Codex, Claude Code and other tools, and a browser demo. The rule-based mode reads Chinese; use the model-based mode for English chats.

用 AI 开发时，常会遇到 AI 没完成任务，或者只完成一部分就擅自停工。别漏了会自动记录你在对话中提出的需求，在 AI 没做完却停下时督促它继续，让你在 AI 工作的时候可以放心做别的事，不用一直「监工」。

- **AI 只做了一部分就停工**：别漏了对照它的最终回复逐项核对，发现没做完，就自动发消息请它补做。
- **需求改来改去，搞不清做了什么**：看一眼别漏了的记录，就知道哪些做完了、哪些还没做。
- **同时开着好几个 AI 对话**：待办按对话自动分组，看标题下的记录就知道每个窗口负责什么。

所有判断都由 MoonBit 完成。普通版按预设或自定义的关键词判断，免费、离线，什么都不往外发；智能版接入你自己选的模型来审核。

**[在浏览器里试试](https://51132314.github.io/mousecheck/)**：不用安装，打开就能看别漏了怎么记、怎么拦、怎么打勾。页面里运行的是同一份 MoonBit 引擎，全部在浏览器里计算，不联网。

![演示：你交代了两件事，AI 说「做好了」其实只做了一件，别漏了把漏掉的那件挑出来，提醒它补上](https://raw.githubusercontent.com/51132314/mousecheck/main/docs/demo.gif)

演示里的对话是示例；小窗里的记录、提醒和打勾，都是别漏了程序离线跑出来的实际判断。

## 三分钟验证（不用 Windows）

1. **网页**：打开[在浏览器里试试](https://51132314.github.io/mousecheck/)，点「播放示例」，或自己以你和 AI 的身份各发一句。
2. **命令行**：需要 MoonBit 工具链（moonc 1.0.0-rc3 或更新）和 Node.js 20 以上。

   ```sh
   git clone https://github.com/51132314/mousecheck.git
   cd mousecheck
   moon test                          # 全部 MoonBit 测试
   moon build --target js
   node check.cjs examples/demo.txt   # 核对一段示例对话
   moon run cmd/example               # 不用 Node 脚本，直接用 MoonBit 跑几段示例
   ```

   `examples/demo.txt` 里提了四件事，助手只做好了三件，「导出 CSV」留在待办（每行：状态、标题、完成依据）：

   ```text
   完成	标题居中	标题已经居中，按钮已缩小
   完成	按钮变小	按钮已缩小
   待办	导出 CSV
   完成	加上来源筛选	已加上来源筛选
   ```

   在 `examples/demo.txt` 末尾加一行 `助手：已完成导出 CSV` 再跑一次，「导出 CSV」就变成完成。命令行和小窗用的是同一套读法。中途取消、一句话两件事、改口、多个对话的例子见 [examples](https://github.com/51132314/mousecheck/tree/main/examples)。
3. **模拟接入**：`moon build --target js --release` 后运行 `node hook-test.cjs`，用模拟通知走一遍：中途把 CSV 改成 PDF，第一次收工只催 PDF，补上后全部勾选。不需要账号或模型密钥。

## 下载与使用（Windows）

[下载 mousecheck v1.0.4 完整包](https://github.com/51132314/mousecheck/releases/download/v1.0.4/mousecheck.zip)

1. Windows 10 / 11 上先装 Node.js 20 或更新版本（默认位置）。解压，双击「别漏了.exe」。
2. 点「接入编程工具」，选工具和项目。普通模式直接能用，智能模式要先配置模型。
3. 在接入的对话里照常提要求。小窗按对话列出清单，助手没做完就停下时，每轮最多催它一次。

小窗的详细用法和[普通模式认得的说法](https://github.com/51132314/mousecheck/blob/main/docs/使用说明.md#普通模式认得的说法)见使用说明。

## 从源码构建

需要 MoonBit 工具链（**moonc 1.0.0-rc3 或更新**）和 Node.js 20 以上。不需要模型密钥、联网服务或第三方依赖。

```sh
moon check --target js
moon test --target js
moon build --target js --release
node hook-test.cjs
```

Windows 小窗另需 64 位 Windows 和 .NET Framework 4.8：

```powershell
powershell -NoProfile -File windows\build.ps1
node windows/smoke.cjs windows/TinyTodo.exe
```

打发行包：`powershell -NoProfile -File windows\pack.ps1`。

## 在 MoonBit 里调用

```sh
moon add 51132314/mousecheck
```

在包的 `moon.pkg` 里加上 `import { "51132314/mousecheck" }`，然后：

```mbt
let chat =
  #|用户：1. 标题居中 2. 导出 CSV
  #|助手：标题已经居中。导出 CSV 还没做好。
println(@mousecheck.checklist(chat))
// 完成	标题居中	标题已经居中
// 待办	导出 CSV
```

`checklist` 用和小窗相同的读法核对一段对话；`checklist_report` 返回同样结果的 JSON（含计数）；`hook`、`live` 是接入用的入口，传入一条通知和当前清单，返回新清单和要不要催。只支持 JS 后端。这个例子也写在 `readme_test.mbt` 里，CI 每次都跑。

## 在 Mac / Linux 上使用

没有小窗，但可以用同一份引擎的命令行接入：解压发行包，把 `tools/hook.cjs` 设为「用户提交」和「收工」两个通知的命令。Claude Code 写在 `.claude/settings.json`，Codex 写在 `.codex/hooks.json`：

```json
{
  "hooks": {
    "UserPromptSubmit": [{ "hooks": [{ "type": "command", "command": "node /你的路径/mousecheck/tools/hook.cjs" }] }],
    "Stop": [{ "hooks": [{ "type": "command", "command": "node /你的路径/mousecheck/tools/hook.cjs", "timeout": 30 }] }]
  }
}
```

清单存在 `~/.mousecheck/sessions`。认得的说法比小窗少；Mac 上还没实测。

## MoonBit 和 C# 怎么分工

判断全部由 MoonBit 完成，C# 只做 Windows 上必须由原生代码完成的事。

~~~mermaid
flowchart LR
  T["编程工具<br/>Codex · Claude Code · Cursor 等"] -- 通知 --> R["C# 接收与转发"]
  R -- 事件 --> M["MoonBit 引擎<br/>记录 · 核对 · 催办 · 识别"]
  M -- 决定 --> W["C# 执行<br/>绘制小窗 · 保存清单 · 读取窗口 · 调用模型接口"]
  W -- 补做请求 --> T
~~~

| MoonBit 决定 | C# 执行 |
| --- | --- |
| 每条消息按什么顺序处理；记什么、改什么、取消什么；完成依据是否成立；要不要催、怎么催；短句和选项指代；当前看的是哪个对话；来源和标题；发给模型的内容和回复检查；各工具的配置与通知格式 | WPF 绘制小窗、管理窗口和托盘；读写清单与设置文件；读取前台窗口和界面元素；启动 Node 运行引擎；发出 HTTP 请求并加密保存密钥；把消息交给编程工具 |

MoonBit 约 1.3 万行（另有约 6800 行测试），C# 约 4100 行。主要文件：

| 文件 | 做什么 |
| --- | --- |
| `pipeline.mbt` | 每条消息的处理顺序，三种用法共用 |
| `live.mbt`、`checklist.mbt` | 记录、改口、取消；核对回复，决定催不催；把一整段对话按小窗的读法核对（命令行和 MoonBit 调用） |
| `intake.mbt`、`requests.mbt`、`lists.mbt` | 普通模式读中文要求 |
| `turns.mbt`、`files.mbt` | 听懂「这个」「第二个」「那个文件」 |
| `model.mbt`、`advisor.mbt` | 智能模式的请求和回复检查 |
| `bridge.mbt`、`hook.mbt` | 各工具的接入配置和通知格式 |
| `panel.mbt`、`manager.mbt` | 小窗清单和对话管理 |
| `audit.mbt` | 旧的简化读法（`audit`、`report` 仍可调用） |
| `cmd/example`、`examples/` | 可直接运行的示例 |
| `windows/` | C# 外壳：画窗口、读写文件、调用引擎 |

## 测试和持续集成

- 214 个 MoonBit 测试：记录、改口、取消、核对、催办、指代、接入配置和小窗清单，还有一批用整段对话模拟小窗自检。
- CI 每次推送：打印 MoonBit 版本，`moon check --deny-warn`、`moon fmt --check`、`moon test`，构建 JS，跑 `moon run cmd/example`，再跑 5 个 Node 脚本（模拟接入、命令行核对、examples 里每段对话的结果比对、网页回放）。
- 小窗本身用 `node windows/smoke.cjs` 自检（需要 Windows）。

## 接入范围

| 工具 | 能力和条件 | 实测情况 |
| --- | --- | --- |
| Codex | 记录要求，按最终回复核对，在支持的结束通知下请求再检查一轮 | 已实测：Codex 命令行和 ChatGPT 桌面版中的 Codex |
| Claude Code | 记录要求，按最终回复核对，在支持的结束通知下请求再检查一轮。选项目后写入项目的 `.claude/settings.local.json` | 已实测记录、核对和催办：开发期间由 Claude Code 把通知交给小窗。Windows 上选项目后自动写入配置这一步未实测 |
| Antigravity 的 Gemini 对话 | 记录要求，按最终回复核对，在支持的结束通知下请求再检查一轮 | 已实测 |
| Gemini CLI | 记录要求，按最终回复核对，在支持的结束通知下请求再检查一轮 | 未实测：按官方文档实现，只做过模拟测试 |
| Cursor、OpenCode | 依赖正常结束通知、回复正文和对应的续写能力 | 未实测：按官方文档实现，只做过模拟测试 |
| VS Code Copilot | 缺少回复正文时只记录要求，正文和补做机制都可用时才尝试催办 | 未实测：按官方文档实现，只做过模拟测试 |
| Windsurf | 记录和核对 | 未实测：按官方文档实现，只做过模拟测试 |
| 通用入口 | 由接入方提供要求、回复并处理补做请求 | 只做过模拟测试 |

各工具的通知格式可能随版本变化，未实测的接入如有问题欢迎反馈。接入列表中也标有「未实测」。

## 更多说明

[使用说明](https://github.com/51132314/mousecheck/blob/main/docs/使用说明.md)：手动催办、普通模式认得的说法、日常操作、验证细节、无界面接入、网页回放、多对话检查、同类项目、完整的文件说明和 AI 辅助说明。

## 许可、依赖与 AI 辅助

采用 MIT 许可。

| 第三方与参考 | 用途 | 许可 |
| --- | --- | --- |
| [MoonBit 标准库 moonbitlang/core](https://github.com/moonbitlang/core) | 引擎依赖其 json 包，发行包附带其 LICENSE 和 NOTICE | Apache-2.0 |
| [Node.js](https://nodejs.org/) | 运行 MoonBit 编译出的引擎，由用户自行安装，不随包分发 | MIT |
| .NET Framework 4.8 与 WPF | Windows 自带的运行库，不随包分发 | Windows 系统组件 |
| [Codex 官方命令说明](https://learn.chatgpt.com/docs/cli/reference#codex-queue) | 按文档中的排队命令实现 Codex 催办 | 文档参考，未复制代码 |
| [得意黑 Smiley Sans](https://github.com/atelier-anchor/smiley-sans) | 演示 GIF 的标题和字幕字体，只出现在图片里，不随包分发 | SIL OFL 1.1 |
| [思源黑体 Noto Sans CJK](https://github.com/notofonts/noto-cjk) | 演示 GIF 的界面文字，只出现在图片里，不随包分发 | SIL OFL 1.1 |

未移植或复制其他项目的代码。部分收工核对规则参考了作者此前自用的 Codex 收工审核脚本的思路，该脚本由作者自行编写，未公开，也不在本仓库中。

AI 辅助：0.8.4 及以前主要用 Codex，之后用 Claude（Claude Code），提交带 Co-Authored-By 标注。目标和做法由作者决定，每项改动经作者同意再做，每轮先跑 MoonBit 测试，再由作者在 Windows 上自检验收。详见使用说明。
