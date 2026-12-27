///|
test "the window builds stable groups, active highlight and completed sections" {
  let items : Json = [
    { "sid": "c", "id": "a", "title": "old", "done": true },
    { "sid": "p", "id": "b", "title": "test", "expanded": true },
    { "sid": "c", "id": "d", "title": "open" },
    { "sid": "z", "id": "e", "title": "removed", "removed": true },
  ]
  let plan = advance({
    "role": "panel",
    "current": "c",
    "pins": ["p"],
    "items": items,
    "doneOpen": ["x", "c"],
  })
  let nodes = array_field(plan, "nodes")
  inspect(str(plan, "count"), content="2")
  inspect(str(plan, "status"), content="已处理 1 / 3")
  inspect(
    nodes.map(fn(r) { str(r, "kind") }).join("/"),
    content="heading/card/heading/card/completed/card",
  )
  assert_true(flag(nodes[0], "pinned") && flag(nodes[2], "current"))
  inspect(str(nodes[2], "tag"), content="当前")
  assert_true(flag(nodes[1], "showFollow") && flag(nodes[5], "strike"))
  inspect(strings(plan, "doneOpen").join(""), content="c")
  let folded = panel({
    "items": items,
    "folded": ["p"],
    "current": "empty",
    "pins": ["p"],
  })
  let list = array_field(folded, "nodes")
  inspect(str(list[1], "sid"), content="empty")
  inspect(list.length(), content="5")
  inspect(str(list[4], "text"), content="已完成 1 项")
}

///|
test "interactive edits, checklist paste, follow and restore" {
  let list = array_field(
    advance({ "role": "paste", "text": "- 甲\n[x] 乙\r\n已完成：丙" }),
    "rows",
  )
  inspect(list.length(), content="3")
  assert_false(flag(list[0], "done"))
  assert_true(flag(list[1], "done") && flag(list[2], "done"))
  inspect(str(list[2], "title"), content="丙")
  let e = advance({
    "role": "edit",
    "title": "乙",
    "action": "rename",
    "value": "  新标题 ",
  })
  inspect(str(e, "title"), content="新标题")
  assert_true(flag(e, "manual"))
  let restored = edit_card({ "action": "toggle", "done": true })
  assert_true(flag(restored, "held") && !flag(restored, "done"))
  assert_false(
    flag(edit_card({ "action": "follow", "follow": true }), "follow"),
  )
  assert_true(flag(edit_card({ "action": "delete" }), "removed"))
  assert_false(
    flag(edit_card({ "action": "restore", "removed": true }), "removed"),
  )
  let pins = panel_action({
    "action": "toggle",
    "values": ["a", "b"],
    "key": "c",
  })
  inspect(strings(pins, "values").join(""), content="cab")
  let unpin = panel_action({
    "action": "toggle",
    "values": prop(pins, "values"),
    "key": "a",
  })
  inspect(strings(unpin, "values").join(""), content="cb")
}

///|
test "status updates are not instructions, but explicit save requests are" {
  for
    s in [
      "保存了", "我已经保存了！", "提交了", "点了保存", "我刚刚保存好了",
      "打开了",
    ] {
    let r = advance({ "role": "user", "text": Json::string(s), "armed": true })
    // A status report adds nothing, and it does not clear earlier follow-up.
    assert_true(decode_rows(r).is_empty() && flag(r, "armed"))
  }
  let keep = advance({ "role": "user", "text": "保存报告" })
  inspect(decode_rows(keep).length(), content="1")
  assert_true(defects("如果只说没记也没催会触发吗？").is_empty())
}

///|
test "follow-up clarification survives a punctuation reaction but not a new topic" {
  let t = classify({
    "assistant": true,
    "text": "把工具栏也迁移到新框架，确实更稳妥。",
  })
  inspect(str(t, "offer"), content="把工具栏迁移到新框架")
  let a = classify({ "offer": prop(t, "offer"), "text": "。。。。。。" })
  let b = classify({
    "offer": prop(a, "offer"),
    "assistant": true,
    "filler": true,
    "text": "对不起，我错了。",
  })
  let s = advance({
    "role": "user",
    "offer": prop(b, "offer"),
    "text": "你倒是做啊？",
  })
  inspect(
    decode_rows(s)[0].task.title,
    content="把工具栏迁移到新框架",
  )
  inspect(
    str(end_turn(s, "对不起，我这就做。"), "decision"),
    content="block",
  )
  assert_true(
    decode_rows(advance({ "role": "user", "text": "你倒是做啊？？？" })).is_empty(),
  )
  inspect(
    proposal("我建议添加搜索。也可以修改标题。"),
    content="",
  )
  inspect(proposal("需要你批准。我可以添加搜索。"), content="")
  inspect(
    str(
      classify({ "offer": prop(b, "offer"), "text": "现在几点了" }),
      "offer",
    ),
    content="",
  )
}

///|
test "a negative word in the fault title is distinct from a negative verdict" {
  let one = advance({ "role": "user", "text": "又没记也没催" })
  inspect(decode_rows(one).length(), content="2")
  let two = advance({
    "role": "user",
    "rows": prop(one, "rows"),
    "text": "一项都不勾，把保存了误记为待办",
  })
  inspect(decode_rows(two).length(), content="4")
  let out = end_turn(
    two, "已查明待办漏记的原因。已完成：排查待办未自动催办。排查待办未自动勾选尚未完成。",
  )
  let results = decode_rows(out)
  assert_true(
    results[0].task.state == "完成" && results[1].task.state == "完成",
  )
  assert_true(
    results[2].task.state == "待办" && results[3].task.state == "待办",
  )
  inspect(str(out, "decision"), content="block")
  for
    no in [
      "已完成：排查待办未自动勾选，但还没查完", "示例：已完成：排查待办未自动勾选",
      "准备排查待办未自动勾选", "已完成：排查待办未自动勾选？",
    ] {
    assert_true(decode_rows(end_turn(out, no))[2].task.state == "待办")
  }
  let fin = end_turn(
    out, "已修复待办未自动勾选的问题。排查状态反馈被误记为待办已完成。",
  )
  assert_true(
    decode_rows(fin).every(fn(r) {
      r.task.state == "完成" && r.task.proof != ""
    }),
  )
  inspect(str(fin, "decision"), content="allow")
}

///|
test "word order and fault descriptions still require the precise object and outcome" {
  let pairs = [
    ("自动识别当前窗口", "当前窗口已经可以自动识别了"),
    ("提交季度报名表", "季度的报名表已经提交成功"),
    ("添加搜索按钮", "搜索按钮加好了"),
    ("排查待办未自动勾选", "查明了待办没自动勾选的原因"),
    ("排查待办漏记", "已经修复了漏记待办的问题"),
    ("排查待办未自动催办", "漏催的问题修好了"),
    (
      "把当前要求写入工作记忆", "我已经把这条要求写进工作记忆了",
    ),
  ]
  for (title, reply) in pairs {
    let subject : Json = {
      "rows": [{ "id": "only", "title": Json::string(title) }],
    }
    assert_true(
      decode_rows(end_turn(subject, reply))[0].task.state == "完成",
      msg=title,
    )
    for
      other in [
        "准备" + reply,
        "示例：" + reply,
        reply + "，但尚未完成",
        "用户说" + reply,
      ] {
      assert_true(
        decode_rows(end_turn(subject, other))[0].task.state == "待办",
        msg=other,
      )
    }
  }
  assert_false(outcome_matches("添加搜索按钮", "删除搜索按钮了"))
  assert_false(outcome_matches("添加搜索按钮", "添加保存按钮了"))
  assert_false(
    outcome_matches(
      "排查待办未自动勾选", "待办未自动勾选的问题还没解决",
    ),
  )
}

///|
test "conversation manager filters and does not restore a hidden paused conversation" {
  let chats : Json = [
    {
      "sid": "h",
      "source": "Tool",
      "name": "Hidden",
      "hidden": true,
      "paused": true,
    },
    { "sid": "x", "source": "Tool", "name": "X", "hidden": true },
    { "sid": "c", "source": "Codex", "name": "Client", "count": "1" },
  ]
  let result = advance({ "role": "manager", "chats": chats, "query": "hid" })
  inspect(strings(result, "sources").join(","), content="Codex,Tool")
  let matches = array_field(array_field(result, "blocks")[0], "entries")
  inspect(matches.length(), content="1")
  inspect(str(matches[0], "button"), content="继续")
  assert_false(flag(matches[0], "menu") || flag(matches[0], "jump"))
  let filter = manager_view({
    "chats": chats,
    "chosen": "Codex",
    "current": "c",
  })
  inspect(
    str(array_field(array_field(filter, "blocks")[0], "entries")[0], "detail"),
    content="当前  ·  1 项待办",
  )
}

///|
test "cancelled tasks fold away with finished ones" {
  let layout = fn(items : Json, open : Bool) {
    let plan = panel({
      "items": items,
      "current": "c",
      "doneOpen": if open {
        ["c"]
      } else {
        []
      },
    })
    array_field(plan, "nodes")
    .filter(fn(n) { str(n, "kind") != "heading" })
    .map(fn(n) {
      match str(n, "kind") {
        "card" => "card:" + str(n, "id")
        "completed" => "fold:" + str(n, "text")
        k => k
      }
    })
    .join(" / ")
  }
  let mixed : Json = [
    { "sid": "c", "id": "a", "title": "做统一顺序", "done": true },
    { "sid": "c", "id": "b", "title": "加搜索框" },
    { "sid": "c", "id": "d", "title": "改标题", "cancelled": true },
    { "sid": "c", "id": "e", "title": "排查漏勾", "done": true },
  ]
  inspect(
    layout(mixed, false),
    content="card:b / fold:已完成 2 项 · 已取消 1 项",
  )
  inspect(
    layout(mixed, true),
    content="card:b / fold:已完成 2 项 · 已取消 1 项 / card:a / card:e / card:d",
  )
  let only_cancelled : Json = [
    { "sid": "c", "id": "b", "title": "加搜索框" },
    { "sid": "c", "id": "d", "title": "改标题", "cancelled": true },
  ]
  inspect(
    layout(only_cancelled, false),
    content="card:b / fold:已取消 1 项",
  )
  inspect(
    layout(only_cancelled, true),
    content="card:b / fold:已取消 1 项 / card:d",
  )
  let only_done : Json = [
    { "sid": "c", "id": "a", "title": "做统一顺序", "done": true },
  ]
  inspect(layout(only_done, false), content="fold:已完成 1 项")
}
