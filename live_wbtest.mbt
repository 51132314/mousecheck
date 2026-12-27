///|
fn seed() -> Json {
  advance({ "role": "user", "text": "1. 添加搜索按钮 2. 导出 CSV" })
}

///|
fn end_turn(state : Json, text : String) -> Json {
  advance({
    "rows": prop(state, "rows"),
    "armed": prop(state, "armed"),
    "sent": prop(state, "sent"),
    "role": "assistant",
    "text": Json::string(text),
  })
}

///|
test "partial answer arms exactly one corrective turn" {
  let s = seed()
  inspect(decode_rows(s).length(), content="2")
  let a = end_turn(s, "已完成：添加搜索按钮。准备导出 CSV。")
  inspect(str(a, "decision"), content="block")
  assert_true(str(a, "reason").contains("导出 CSV"))
  assert_false(str(a, "reason").contains("搜索按钮"))
  let repeat = end_turn(a, "仍有工作")
  inspect(str(repeat, "decision"), content="once")
  let b = end_turn(repeat, "已完成：导出 CSV")
  inspect(str(b, "decision"), content="allow")
  assert_true(
    decode_rows(b).every(fn(r) {
      r.task.state == "完成" && r.task.proof != ""
    }),
  )
}

///|
test "clauses, preferences, approvals and quotes are not blank cheques" {
  let a = end_turn(seed(), "准备导出 CSV。已完成：添加搜索按钮")
  inspect(decode_rows(a)[0].task.state, content="完成")
  for
    msg in [
      "你说已完成导出 CSV", "用户已同意导出 CSV", "导出 CSV 只完成了一部分",
      "示例：已完成导出 CSV", "我会导出 CSV", "导出 CSV 已失败",
      "> 已完成：导出 CSV",
    ] {
    let b = end_turn(seed(), msg)
    assert_true(decode_rows(b).every(fn(r) { r.task.state == "待办" }))
  }
  inspect(
    str(end_turn(seed(), "请先确认权限"), "decision"),
    content="wait",
  )
}

///|
test "per task opt-out still reconciles, held and manual entries stay unchanged" {
  let rows : Json = [
    { "id": "1", "title": "导出 CSV", "follow": false },
    { "id": "2", "title": "添加按钮", "held": true },
    { "id": "3", "title": "测试颜色", "manual": true, "follow": false },
  ]
  let s = end_turn(
    { "rows": rows, "armed": true },
    "已完成：导出 CSV\n已完成：添加按钮\n已完成：测试颜色",
  )
  inspect(str(s, "decision"), content="allow")
  let items = decode_rows(s)
  inspect(items[0].task.state, content="完成")
  inspect(items[1].task.state, content="待办")
  inspect(items[2].task.state, content="待办")
}

///|
test "reject invented model quote and a user turn claiming success" {
  let rows = prop(seed(), "rows")
  let bad : Json = [{ "id": "m1", "proof": "已完成：添加搜索按钮" }]
  for role in ["user", "assistant"] {
    let result = advance({
      "role": Json::string(role),
      "rows": rows,
      "hints": bad,
      "text": "可以",
    })
    assert_true(decode_rows(result).every(fn(r) { r.task.state == "待办" }))
  }
}

///|
test "revise, withdraw and pause" {
  let a = advance({
    "role": "user",
    "text": "第二项改成导出 PDF",
    "rows": prop(seed(), "rows"),
  })
  inspect(decode_rows(a)[1].task.title, content="导出 PDF")
  let b = advance({
    "role": "user",
    "text": "取消第二项",
    "rows": prop(a, "rows"),
  })
  inspect(decode_rows(b)[1].task.state, content="取消")
  let c = advance({
    "role": "user",
    "text": "暂停",
    "armed": true,
    "rows": prop(b, "rows"),
  })
  assert_false(flag(c, "armed"))
  inspect(str(end_turn(c, "工作中"), "decision"), content="allow")
}

///|
test "recognize a missed check and natural confirmation" {
  let bug = advance({ "role": "user", "text": "又不勾已完成了" })
  inspect(decode_rows(bug)[0].task.title, content="排查待办未自动勾选")
  let rows : Json = [
    { "id": "a", "title": "把当前要求写入工作记忆" },
    { "id": "b", "title": "自动识别当前窗口" },
  ]
  let s = end_turn(
    { "rows": rows },
    "这条要求已写进工作记忆。已支持自动定位前台窗口。",
  )
  assert_true(decode_rows(s).every(fn(r) { r.task.state == "完成" }))
}

///|
test "ignore untrusted roles, inactive turns and assistant requests for authority" {
  inspect(hook("invalid", "{}", 0), content="{}")
  inspect(
    hook(
      "{\"session_id\":\"b\",\"hook_event_name\":\"Stop\"}", "{\"session\":\"a\"}",
      0,
    ),
    content="{}",
  )
  let result = advance({
    "role": "assistant",
    "armed": true,
    "rows": prop(seed(), "rows"),
    "text": "正在处理",
    "continued": true,
  })
  inspect(str(result, "decision"), content="once")
  let paused = advance({
    "role": "assistant",
    "rows": prop(seed(), "rows"),
    "text": "已完成：导出 CSV",
    "paused": true,
  })
  assert_true(decode_rows(paused).every(fn(r) { r.task.state == "待办" }))
}

///|
test "separate results for different objects but keep same-object qualifications" {
  let a = end_turn(
    seed(),
    "添加搜索按钮已完成，导出 CSV 尚未完成。",
  )
  inspect(decode_rows(a)[0].task.state, content="完成")
  inspect(decode_rows(a)[1].task.state, content="待办")
  let b = end_turn(seed(), "导出 CSV 已完成，但还没做完。")
  inspect(decode_rows(b)[1].task.state, content="待办")
}

///|
test "live admission respects deletion, manual edits, holds and duplicates" {
  let propose = fn(existing : Array[Json]) {
    advance({
      "role": "candidate",
      "title": "导出 PDF",
      "key": "pdf",
      "source": "export",
      "existing": Json::array(existing),
    })
  }
  inspect(str(propose([]), "action"), content="insert")
  let closed : Json = { "key": "pdf", "closed": true, "id": "old" }
  let reopened = propose([closed])
  inspect(str(reopened, "action"), content="reopen")
  inspect(str(reopened, "id"), content="old")
  let locked : Array[Json] = [
    { "key": "pdf", "removed": true, "closed": true },
    { "source": "export", "manual": true, "closed": true },
    { "signature": "export", "held": true, "closed": true },
    { "key": "pdf", "closed": false },
  ]
  for row in locked {
    inspect(str(propose([closed, row]), "action"), content="ignore")
  }
}

///|
fn user_turn(state : Json, text : String) -> Json {
  advance({
    "rows": prop(state, "rows"),
    "armed": prop(state, "armed"),
    "sent": prop(state, "sent"),
    "recentId": prop(state, "recentId"),
    "role": "user",
    "text": Json::string(text),
  })
}

///|
test "a question, a progress check or small talk keeps unfinished work followed" {
  for
    ask in [
      "为什么导出会这么慢？", "做好了吗？", "谢谢", "我只是问问，这个按钮放哪里好？",
    ] {
    let a = end_turn(
      seed(),
      "已完成：添加搜索按钮。准备导出 CSV。",
    )
    inspect(str(a, "decision"), content="block")
    let q = user_turn(a, ask)
    assert_true(flag(q, "armed"))
    assert_false(flag(q, "sent"))
    let b = end_turn(q, "这是因为数据量比较大。")
    inspect(str(b, "decision"), content="block")
    assert_true(str(b, "reason").contains("导出 CSV"))
    // Still at most one reminder in the same round.
    inspect(str(end_turn(b, "好的"), "decision"), content="once")
  }
}

///|
test "a bare dismissal drops only the task just discussed" {
  let two = seed()
  let one = user_turn(two, "把标题改成蓝色")
  inspect(decode_rows(one).length(), content="3")
  for
    word in [
      "算了", "不用管了", "好吧，算了", "那个不用管了！",
    ] {
    let d = user_turn(one, word)
    let rows = decode_rows(d)
    let gone = rows.filter(fn(r) { r.task.state == "取消" })
    inspect(gone.length(), content="1")
    assert_true(gone[0].task.title.contains("标题"))
    inspect(
      rows.filter(fn(r) { r.task.state == "待办" }).length(),
      content="2",
    )
    assert_true(flag(d, "armed"))
    assert_false(flag(d, "stopped"))
  }
  // Two tasks came in together: unclear which one, so keep both.
  let d = user_turn(two, "算了")
  assert_true(decode_rows(d).every(fn(r) { r.task.state == "待办" }))
  assert_true(flag(d, "armed"))
  assert_false(flag(d, "stopped"))
}

///|
test "explicit stop words still pause, and cancel-all still cancels" {
  for
    word in [
      "停", "先暂停", "别做了", "先别做", "算了，我自己来", "STOP",
    ] {
    let s = user_turn(seed(), word)
    assert_false(flag(s, "armed"))
    assert_true(flag(s, "stopped"))
    assert_true(decode_rows(s).every(fn(r) { r.task.state == "待办" }))
  }
  let c = user_turn(seed(), "全部取消")
  assert_true(decode_rows(c).every(fn(r) { r.task.state == "取消" }))
  assert_true(flag(c, "stopped"))
  let k = inspect_text({ "text": "不用管了" })
  assert_true(flag(k, "dismiss") && !flag(k, "stop") && !flag(k, "cancelAll"))
  let x = inspect_text({ "text": "全部取消" })
  assert_true(flag(x, "stop") && flag(x, "cancelAll"))
}

///|
test "the reminder asks to finish every authorised task before reporting" {
  let a = end_turn(seed(), "已完成：添加搜索按钮。")
  assert_true(str(a, "reason").contains("全部做完并核对后"))
  assert_true(str(a, "reason").contains("卡在哪里、下一步是什么"))
}

///|
test "the desktop policy keeps follow-up armed through questions and thanks" {
  for ask in ["为什么会这样？", "谢谢", "你好", "我只是问问"] {
    let p = advance({
      "role": "policy",
      "user": true,
      "armed": true,
      "text": Json::string(ask),
    })
    assert_true(flag(p, "armed"))
  }
}
