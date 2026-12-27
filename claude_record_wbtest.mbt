///|
fn record(lines : Array[Json], partial~ : Bool = false) -> Json {
  let text = lines.map(fn(l) { l.stringify() }).join("\n")
  claude_record({
    "text": Json::string(if partial { "half a line\n" + text } else { text }),
    "partial": Json::boolean(partial),
  })
}

///|
fn said(role : String, content : Json) -> Json {
  {
    "type": Json::string(role),
    "message": { "role": Json::string(role), "content": content },
  }
}

///|
test "the whole reply since the person's message, across tool calls" {
  let r = record([
    said("user", "1. 加搜索框 2. 导出 CSV"),
    said("assistant", [
      { "type": "text", "text": "已完成：加搜索框。" },
    ]),
    said("assistant", [{ "type": "tool_use", "name": "Bash" }]),
    said("user", [{ "type": "tool_result", "content": "ok" }]),
    said("assistant", [{ "type": "text", "text": "导出还在处理。" }]),
    { "type": "ai-title", "aiTitle": "首页搜索与导出" },
  ])
  inspect(
    str(r, "reply"),
    content="已完成：加搜索框。\n\n导出还在处理。",
  )
  inspect(str(r, "title"), content="首页搜索与导出")
}

///|
test "a reminder or a new message starts the reply again, and the person's title wins" {
  let r = record(
    [
      said("user", "改标题"),
      said("assistant", [{ "type": "text", "text": "先看一下。" }]),
      {
        "type": "attachment",
        "attachment": { "type": "hook_blocking_error", "hookName": "Stop" },
      },
      said("assistant", [{ "type": "text", "text": "标题已经改好了。" }]),
      {
        "type": "attachment",
        "attachment": {
          "type": "queued_command",
          "prompt": "顺便看看按钮",
        },
      },
      said("assistant", [{ "type": "text", "text": "按钮也看过了。" }]),
      { "type": "ai-title", "aiTitle": "改标题" },
      { "type": "custom-title", "customTitle": "我的标题" },
    ],
    partial=true,
  )
  inspect(
    str(r, "reply"),
    content="标题已经改好了。\n\n按钮也看过了。",
  )
  inspect(str(r, "title"), content="我的标题")
  let typed = record([
    said("assistant", [{ "type": "text", "text": "旧回复" }]),
    {
      "type": "user",
      "isMeta": true,
      "message": { "content": "<system-reminder>x</system-reminder>" },
    },
    said("user", "<command-name>/model</command-name>"),
    said("user", [{ "type": "text", "text": "新要求" }]),
    said("assistant", [{ "type": "text", "text": "新回复" }]),
  ])
  inspect(str(typed, "reply"), content="新回复")
  inspect(str(record([]), "title"), content="")
}
