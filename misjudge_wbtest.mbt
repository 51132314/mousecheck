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

///|
test "natural replies complete tasks without a 已完成 template" {
  inspect(status_after("给首页加一个搜索框", "搜索框已经加上了。"), content="done")
  inspect(status_after("给首页加一个搜索框", "已经加好了搜索框，放在右上角。"), content="done")
  inspect(status_after("把标题改成蓝色", "做好了，标题已经是蓝色的了。"), content="done")
  inspect(status_after("把按钮改成圆角", "按钮现在是圆角了。"), content="done")
  // Plans, other objects and other subjects stay open.
  inspect(status_after("给首页加一个搜索框", "准备加上搜索框。"), content="open")
  inspect(status_after("给首页加一个搜索框", "筛选已经加上了。"), content="open")
  inspect(status_after("把标题改成蓝色", "背景已经是蓝色的了。"), content="open")
  inspect(status_after("把标题改成蓝色", "标题还不是蓝色。"), content="open")
}

///|
test "everyday ways of saying done complete a named task" {
  for reply in [
    "统一顺序做完了。", "统一顺序全部做完了。", "「统一顺序」做完了。", "统一顺序弄好了。",
    "统一顺序弄完了。", "统一顺序搞定了。", "统一顺序处理完了。",
  ] {
    inspect(status_after("做统一顺序", reply), content="done")
  }
  for reply in ["搜索框加完了。", "搜索框写好了。", "搜索框写完了。", "搜索框搞定了。"] {
    inspect(status_after("添加搜索框", reply), content="done")
  }
  inspect(status_after("修改说明", "说明改完了。"), content="done")
  // The proof keeps the assistant's own words.
  let r = advance({
    "role": "assistant",
    "text": "统一顺序搞定了。",
    "rows": [{ "id": "k", "title": "做统一顺序", "follow": true }],
    "desktop": true,
  })
  inspect(str(array_field(r, "rows")[0], "proof"), content="统一顺序搞定了")
}

///|
test "not done, unsure, asked, or naming nothing stays open" {
  for reply in [
    "统一顺序还没做完。", "统一顺序做完了吗？", "统一顺序也许做完了。", "统一顺序没做完。",
    "全部做完了。", "都搞定了。",
  ] {
    inspect(status_after("做统一顺序", reply), content="open")
  }
  inspect(status_after("添加搜索框", "搜索框还没加完。"), content="open")
}

///|
test "也 between the subject and the verb does not hide the second task" {
  let r = advance({
    "role": "assistant",
    "text": "搜索框加好了，标题也改成蓝色了。",
    "rows": [
      { "id": "a", "title": "添加搜索框", "follow": true },
      { "id": "b", "title": "标题改成蓝色", "follow": true },
    ],
    "desktop": true,
  })
  inspect(
    array_field(r, "rows").map(fn(x) { str(x, "status") }).join(","),
    content="done,done",
  )
  inspect(status_after("修改说明", "说明也改完了。"), content="done")
  inspect(status_after("标题改成蓝色", "标题也没改。"), content="open")
}
