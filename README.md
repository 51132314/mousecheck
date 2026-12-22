# mousecheck · 别漏了

给中文编程对话用的 MoonBit 自动跟进工具。你让助手加搜索、导出 CSV，随后把 CSV 改成 PDF。助手只说搜索做好了，mousecheck 会在它收工时只提醒它核对 PDF。等它明确回复已导出 PDF，这一项也会打勾。

## 先跑一次完整跟进

[下载 MoonBit 实时跟进包](https://github.com/51132314/mousecheck/releases/download/v0.6.0/mousecheck-moonbit.zip)，解压后进入 mousecheck 目录。需要 Node.js 20 或更新版本。无需 Windows 客户端、模型密钥或聊天账号。

~~~sh
node hook-test.cjs
~~~

这条命令逐次启动真正的接入程序，模拟两段对话的通知，在临时目录核对每次写出的状态。四步结果应该依次显示两条要求、导出格式变更、只对 PDF 返回 block、两项都有完成依据。还会检查另一段对话没有被改动、旧轮次的回复被忽略、等待授权和用户暂停时不催。测试不会发消息给真实助手。

从源码复现，请在仓库根目录运行以下命令。

~~~sh
moon check --target js
moon test --target js
moon build --target js --release
node hook-test.cjs
~~~

## 谁在决定记录、打勾和催办

| 环节 | 运行的代码 |
| --- | --- |
| 接收本轮通知 | [hook.mbt](hook.mbt) 识别用户提问和收工事件，核对会话与轮次，生成宿主可用的返回值 |
| 记录和修改 | [audit.mbt](audit.mbt) 与 [live.mbt](live.mbt) 拆分要求、识别改口和取消，更新同一张清单。[admission.mbt](admission.mbt) 处理客户端候选的去重、重新打开和手工保护 |
| 核对和催办 | [live.mbt](live.mbt) 逐项检查助手回复的依据，筛选尚需跟进的条目，决定放行、等待还是请求补做，并生成提醒内容。每轮至多提醒一次 |
| 本地读写 | [hook.cjs](hook.cjs) 从标准输入接收单条事件，按会话加锁并保存清单，将 MoonBit 返回的结果写到标准输出 |

从 v0.6.0 起，实时接入可独立完成上述流程。Windows 悬浮窗也在[构建时](windows/build.ps1)嵌入同一份 MoonBit 编译产物。[窗口程序](windows/TinyTodo.cs)负责界面、工具适配、补记、扩展中文规则和可选模型调用，部分复杂表达和自定义规则先由客户端提出候选。[窗口与引擎的连接](windows/MoonEngine.cs)把自动新增、完成证据和收工判断交给 MoonBit。引擎不可用时不发补做请求。手动编辑由用户决定。

## 接入 Codex

独立包和 Windows 小窗任选一个接入同一项目。独立包可在支持命令钩子的 Codex 中使用。把下例的绝对路径换成解压位置，在可信项目的 `.codex/hooks.json` 中合并这两组配置，保留已有设置。确保 Codex 可以找到 node 命令，并按宿主要求确认启用。若从仓库运行，请先完成上面的 release 构建。

~~~json
{
  "hooks": {
    "UserPromptSubmit": [
      {"hooks": [{"type": "command", "command": "node \"C:/tools/mousecheck/hook.cjs\""}]}
    ],
    "Stop": [
      {"hooks": [{"type": "command", "command": "node \"C:/tools/mousecheck/hook.cjs\""}]}
    ]
  }
}
~~~

要求宿主提供会话标识、用户输入和最终回复正文，并支持按 Stop 的 block 和 reason 继续。补做可能多用一轮模型额度。是否实际继续由宿主决定。发送“暂停”停止本轮跟进。要断开，移除上面两条命令。独立包只处理收到的事件，不扫描聊天目录。会话标识、任务标题和回复依据以明文保存在用户目录下的 .mousecheck/sessions，可通过 MOUSECHECK_STATE 指定私有目录。不要把清单提交到仓库。

## Windows 悬浮窗

[下载 Windows 悬浮窗](https://github.com/51132314/mousecheck/releases/download/v0.6.0/mousecheck-windows.zip)。Windows 10 / 11 需要安装在默认位置的 Node.js 20 或更新版本。解压后打开「别漏了.exe」，点「接入编程工具」，选中实际使用的工具和项目。普通模式无需另配模型。展开待办可单独关闭「自动跟进」，关闭后仍核对和勾选。Codex 指定工作目录的补记默认关闭，依赖本机会话记录格式。详见 [Windows 使用说明](windows/先读我.txt)。

验证下载包可在解压目录运行第一条命令。它通过程序的实际通知入口发送模拟消息并检查保存结果，独立运行约 14 秒。下面另两条命令供源码构建使用，需 64 位 Windows、.NET Framework 4.8 和 MoonBit 工具链。

~~~powershell
node smoke.cjs 别漏了.exe
~~~

~~~powershell
powershell -NoProfile -File windows\build.ps1
node windows/smoke.cjs windows/TinyTodo.exe
~~~

### 接入范围

| 工具 | 能力和条件 |
| --- | --- |
| Codex、Antigravity 的 Gemini 对话、Gemini CLI | 记录要求，按最终回复核对，在支持的结束通知下请求再检查一轮 |
| Cursor、OpenCode | 依赖正常结束通知、回复正文和对应的续写能力 |
| VS Code Copilot | 缺少回复正文时只记录要求，正文和补做机制都可用时才尝试催办 |
| Windsurf | 记录和核对 |
| Claude Code | 只提供手动复制配置的入口。需自行合并并确保停止通知带有回复正文 |
| 通用入口 | 由接入方提供要求、回复并处理补做请求 |

窗口跟随依赖应用暴露的标题或选中标志。Codex、Antigravity、Cursor、Windsurf、VS Code Copilot、OpenCode 和可识别的 Windows Terminal 标题支持尝试匹配，重名时不猜。手动置顶优先。ChatGPT 的普通 Chat 和 Work 暂未接入。第三方能力按模拟事件验证，实际行为取决于工具版本。

## MoonBit 网页回放

下载上方 MoonBit 实时跟进包，解压后用浏览器打开 `mousecheck.html`。拖动逐行回放滑块，可以看到中途新增的需求。切换「只看漏项」过滤已处理的任务。把导出结果补上，剩余项会从 1 变成 0。试试把结果改成「助手：准备导出 CSV」，工具会保留这一项。无需安装任何插件。

自行构建时，在下方的 `moon build --target js` 之后执行 `node demo.cjs`，得到 `_build/mousecheck.html`。运行 `node demo-test.cjs` 可检查页面脚本的初始展示、补充、重置和编辑行为。页面只用文本节点展示输入，判断逻辑来自同一个 MoonBit 模块。发行包附带 MoonBit 标准库许可与声明。

## 从源码核对导出的对话

需要 MoonBit 工具链和 Node.js 20 以上版本。无需模型密钥、联网服务或第三方依赖。

```sh
moon test --target js
moon build --target js
node check.cjs demo.txt
```

示例中，助手报告了标题、按钮和来源筛选的结果，但导出仍未做好。因此清单中保留 **导出 CSV**。试着在示例末尾加一行 `助手：已完成导出 CSV` 后重跑，观察剩余项消失。

```text
用户：1. 标题居中 2. 按钮变小 3. 导出 CSV
助手：标题已经居中，按钮已缩小。导出 CSV 还没做好。
用户：再加上来源筛选
助手：已加上来源筛选。接下来准备做导出。
```

### 单次文本检查

每个文件只放一段会话，UTF-8 编码，每行以「用户：」或「助手：」开头。一次调用不保留上次的内容。也可从标准输入读取。程序按行返回状态、标题和对应依据，三列用制表符分隔。

```sh
node check.cjs demo.txt --strict
```

严格模式下有待办退出码为 1，清单无待办为 0。适合收工前提醒，不适合作为自动验收的唯一依据。

## 多对话与结构化报告

用 `node check.cjs sessions.jsonl --jsonl --json --strict` 一次核对多个会话。每行是一条独立消息，须有非空的 session、user 或 assistant 角色以及字符串 text。不会把同名任务跨会话合并。传入 --json 会返回报告数组，包含逐项依据和完成、待办、取消三种计数。输入格式错误时返回 2。运行 `node cli-test.cjs` 验证。

## 为什么单独核对

任务从用户的消息建立，不依赖助手自行拟出的计划。用户同意、助手承诺、否定和模糊的收工汇总都不能单独证明已交付。匹配不唯一时保留待办。支持简单的改口、取消与中途追加。

离线文本核对核心在 `audit.mbt`，由 MoonBit 完成切分、去重、调整、完成证据匹配和清单输出。Node 仅负责读写与退出码。演示数据为虚构样例。MoonBit 演示不读取聊天软件目录，不上传内容。

## 同类项目和边界

2026 年 12 月按 [mooncakes.io 模块目录](https://mooncakes.io/api/v0/modules) 的名称和简介检索任务、会话、Agent、todo、hook、audit 等关键词。相关项目包括任务跟踪工具 [moonbead](https://mooncakes.io/docs/Lampese/moonbead)、上下文审计工具 [mooncontext](https://mooncakes.io/docs/lllg123/mooncontext) 和离线日志分析工具 [runledger](https://mooncakes.io/docs/nawei123/runledger)。本项目关注从用户原话建单、按最终回复逐项核对、在同一会话收工时请求补做。这里只比较目录描述，未逐一验证这些项目的全部功能。

本项目源于作者的 Windows 悬浮待办实验。中文词表和规则有限，复合句、上下文指代、否定和未覆盖的领域词可能漏判或误判。只能核对回复中的说明，无法检查实际文件是否修改。请用脱敏样例报告问题。

采用 MIT 许可。使用 Codex 辅助编写代码、文档和测试。依赖 MoonBit 标准库，未复制第三方项目代码。
