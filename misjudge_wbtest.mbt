///|
/// Misjudgments seen while the window followed a real Claude Code session.

///|
fn status_after(title : String, reply : String) -> String {
  let r = advance({
    "role": "assistant",
    "text": Json::string(reply),
    "rows": [{ "id": "k", "title": Json::string(title), "follow": true }],
    "desktop": true,
  })
  str(array_field(r, "rows")[0], "status")
}

///|
test "已改用 X completes 改成 X, but a plan or a description does not" {
  inspect(status_after("改成短名字", "已改用短名字。"), content="done")
  inspect(status_after("改成短名字", "分组标题已经改用了短名字。"), content="done")
  inspect(status_after("把导出改成 CSV", "导出已经换成了 CSV。"), content="done")
  inspect(status_after("改成短名字", "下一步改用短名字。"), content="open")
  inspect(
    status_after("改成短名字", "**改了什么**：浮窗分组标题里的来源改用短名字。"),
    content="open",
  )
  inspect(status_after("改成短名字", "已改用长名字。"), content="open")
}

///|
test "a finished action without an object is not a promise" {
  let plans = commitments(
    "小窗自检里关于托盘菜单的那项检查我也改了，现在检查的是菜单里只有「退出」这一项。",
    [],
    "",
  )
  inspect(plans.length(), content="0")
  let real = commitments("标题我也改了。我会修复导出按钮。", [], "")
  inspect(real.map(fn(p) { str(p, "title") }).join(","), content="修复导出按钮")
}

///|
test "asking what something means is not a task, even when it quotes 改成" {
  let ask = desktop_capture({
    "text": "Claude 收工时只交最后一段话 → 改成读完整回复 这是啥？统一顺序又是啥",
    "words": [],
    "ignore": [],
  })
  inspect(array_field(ask, "rows").length(), content="0")
  for q in ["这个开关是干嘛的", "改成短名字是什么意思", "托盘那条指的是什么"] {
    assert_true(plain_request(q, false) == "")
  }
  // A real request is still recorded.
  let keep = desktop_capture({ "text": "把导出改成 CSV", "words": [], "ignore": [] })
  inspect(array_field(keep, "rows").length(), content="1")
}

///|
test "the exact title after 已完成： counts even if the title holds a question mark" {
  let title = "改成读完整回复 这是啥？统一顺序又是啥"
  inspect(status_after(title, "说明完了。\n\n已完成：" + title), content="done")
  // Any other question-like completion stays unproven.
  inspect(status_after("改成鼠尾草绿", "已完成：改成鼠尾草绿？"), content="open")
}

///|
test "a promise quoted as an example is not the assistant's own promise" {
  let quoted = commitments(
    "**没宾语的「改了」不再当成承诺**：「我也改了」不会再记成一条「改了」；「我会修复导出按钮」这种真承诺照样记。",
    [],
    "",
  )
  inspect(quoted.length(), content="0")
  let named = commitments("我会修复「导出」按钮。", [], "")
  inspect(named.length(), content="1")
}
