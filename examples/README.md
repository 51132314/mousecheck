# 示例对话

每个 `.txt` 是一段对话，每行以「用户：」或「助手：」开头；旁边的 `.out` 是核对结果，每行是状态（完成 / 待办 / 取消）、标题和完成依据，用制表符分开。这里的读法和 Windows 小窗的普通模式相同，不联网，不需要模型密钥。

先在仓库根目录构建一次：

```sh
moon build --target js
```

| 文件 | 演示什么 | 运行 | 结果 |
| --- | --- | --- | --- |
| [demo.txt](demo.txt) | 提了四件事，助手只做好三件 | `node check.cjs examples/demo.txt` | 「导出 CSV」留在待办 |
| [cancel.txt](cancel.txt) | 中途说「搜索框不要了」 | `node check.cjs examples/cancel.txt` | 「加一个搜索框」变成取消，不再催 |
| [two-in-one.txt](two-in-one.txt) | 一句话说了两件事 | `node check.cjs examples/two-in-one.txt` | 分成「修复登录」「加搜索框」两条，只勾做好的那条 |
| [change.txt](change.txt) | 先说导出 CSV，又改成 PDF | `node check.cjs examples/change.txt` | 只剩「导出 PDF」一条，助手说导出成 PDF 后勾上 |
| [sessions.jsonl](sessions.jsonl) | 两个对话混在一个文件里 | `node check.cjs examples/sessions.jsonl --jsonl` | 两个对话分开核对，互不影响 |

加上 `--strict`，还有待办时退出码为 1；加上 `--json` 输出带计数的 JSON。

不用 Node 脚本，也可以直接用 MoonBit 跑几段示例：

```sh
moon run cmd/example
```

`node examples-test.cjs` 会把每段对话重新核对一遍，和 `.out` 比对；CI 每次推送都会跑。
