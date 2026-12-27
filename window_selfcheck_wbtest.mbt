// The window's own self-check (windows/TinyTodo.cs, run by 1-自检) feeds the
// engine these messages through its local reading and expects these results.
// They run here too, so a rule change that would stop the self-check shows up
// on the server before a package is built.

///|
fn titles_of(d : Desk) -> Array[String] {
  d.items.map(fn(i) { str(i, "title") })
}

///|
fn done_count(d : Desk) -> Int32 {
  d.items.filter(fn(i) { flag(i, "done") }).length()
}

///|
fn add_auto(d : Desk, title : String) -> Unit {
  desk_apply(d, {
    "ops": [
      {
        "op": "add",
        "title": Json::string(title),
        "raw": Json::string(title),
        "writer": "本机规则",
      },
    ],
  })
}

///|
test "self-check CheckReports: consultation, a report, intent and done" {
  let d = desk()
  for
    s in [
      "如果改完又想改回上一版 那它会怎么记", "刚刚那个问句应该记入待办吗？",
      "如果它怎么没自动划掉待办", "我是说 它怎么没自动划掉待办 这一条",
      "它怎么自动划掉待办？", "你看你又停了",
    ] {
    desk_local_send(d, true, s)
  }
  inspect(d.items.length(), content="0")
  desk_local_send(d, true, "它怎么没自动划掉待办")
  desk_local_send(d, true, "它怎么没自动划掉待办？")
  inspect(
    titles_of(d).join(" | "),
    content="排查待办未自动划掉的问题",
  )
  desk_local_send(d, false, "准备排查待办未自动划掉的问题")
  inspect(done_count(d), content="0")
  desk_local_send(d, false, "已完成：排查待办未自动划掉的问题")
  inspect(done_count(d), content="1")
}

///|
test "self-check CheckRules rules-local: context, consent, alignment, hypotheticals, one explicit request, fault" {
  let d = desk()
  desk_local_send(
    d, true, "为什么删除的弹窗这么丑 改成和整体ui相匹配的",
  )
  inspect(
    titles_of(d).join(" | "),
    content="删除弹窗与整体界面风格一致",
  )
  assert_true(str(d.items[0], "original").has_prefix("为什么"))
  desk_local_send(d, true, "可以")
  desk_local_send(
    d, true, "已完成：删除弹窗与整体界面风格一致",
  )
  for s in ["可以", "我会改好", "用户已同意"] {
    desk_local_send(d, false, s)
  }
  inspect(done_count(d), content="0")
  desk_local_send(
    d, false, "已完成：删除弹窗与整体界面风格一致",
  )
  inspect(done_count(d), content="1")
  desk_local_send(
    d, true, "为啥底部那些按钮的字不在底色正中间啊",
  )
  inspect(
    titles_of(d)[d.items.length() - 1],
    content="排查底部按钮文字偏移",
  )
  for
    s in [
      "如果窗口打不开怎么办", "按钮会不会没反应", "我觉得这挺好",
      "排查的问题会不会列入待办？",
    ] {
    desk_local_send(d, true, s)
  }
  inspect(d.items.length(), content="2")
  desk_local_send(d, true, "我觉得需要排查的问题也要算进待办")
  desk_local_send(
    d, true, "我觉得需要排查的问题也要算进待办 这条也没进待办",
  )
  inspect(d.items.length(), content="3")
  inspect(titles_of(d)[2], content="把需要排查的问题列入待办")
  desk_local_send(
    d, true, "我觉得需要排查的问题不应该算进待办",
  )
  desk_local_send(d, true, "现在它是怎么判断的？")
  inspect(d.items.length(), content="3")
  desk_local_send(d, true, "设置窗口又打不开了")
  inspect(
    titles_of(d)[d.items.length() - 1],
    content="排查设置窗口打不开",
  )
  desk_local_send(d, false, "已完成：排查底部按钮文字偏移")
  assert_true(
    flag(d.items[1], "done") && !flag(d.items[d.items.length() - 1], "done"),
  )
}

///|
test "self-check CheckCoverage: four actions, partial evidence, negative, exact, bundles, constraints" {
  let request = "点击设置之后弹出窗口 按类型分类对话 顶上有搜索栏可以搜索标题 可以按类型筛选"
  let partial = "两版都已启用。\n点击「设置」会弹出独立窗口：\n- 顶部搜索对话标题\n- 按类型分组"
  let d = desk()
  desk_local_send(d, true, request)
  inspect(d.items.length(), content="4")
  desk_local_send(d, false, partial)
  inspect(done_count(d), content="3")
  desk_local_send(d, false, "尚未完成。\n按类型筛选")
  assert_true(!flag(d.items[3], "done"))
  desk_local_send(d, false, "已完成：可以按类型筛选")
  inspect(done_count(d), content="4")
  let bundle = desk()
  add_auto(bundle, request)
  desk_local_send(bundle, false, partial)
  inspect(done_count(bundle), content="0")
  desk_local_send(bundle, false, partial + "、筛选")
  inspect(done_count(bundle), content="1")
  let limit = "关闭按钮放进顶栏 不要放在外面"
  let c = desk()
  add_auto(c, limit)
  desk_local_send(c, false, "示例：已完成：" + limit)
  desk_local_send(c, false, "已完成：" + limit + "，其实没做好")
  inspect(done_count(c), content="0")
  desk_local_send(c, false, "已完成：" + limit)
  inspect(done_count(c), content="1")
}

///|
test "self-check CheckReceipts: no speculative receipt, paraphrases, polarity" {
  let d = desk()
  for
    t in [
      "修改判断规则的界面", "添加搜索按钮", "删除导出按钮",
      "添加导出按钮",
    ] {
    add_auto(d, t)
  }
  desk_local_send(
    d, false, "我会修改判断规则的界面。已添加搜索按钮，等待你确认。删除导出按钮只完成了一部分。",
  )
  inspect(done_count(d), content="0")
  desk_local_send(
    d, false, "自定义判断规则窗口里的说明文字已更新。搜索按钮已新增，导出按钮尚未删除。",
  )
  inspect(done_count(d), content="2")
  assert_true(str(d.items[0], "proof").contains("说明文字"))
  desk_local_send(d, false, "导出按钮已移除。")
  assert_true(flag(d.items[2], "done") && !flag(d.items[3], "done"))
  let missed = desk()
  ignore(desk_send(missed, true, "普通模式不记那条 优化一下"))
  ignore(desk_send(missed, true, "普通模式不记那条 优化一下"))
  inspect(
    titles_of(missed).join(" | "),
    content="修复普通模式漏记需求的问题",
  )
}

///|
test "self-check indirect, scope, ordinary and brief requests" {
  let indirect = desk()
  desk_local_send(
    indirect, true, "列表名称不能直接用项目名吗 比如这个叫旅行",
  )
  inspect(titles_of(indirect).join(" | "), content="列表名称用项目名")
  let scope = desk()
  desk_local_send(
    scope, true, "我们的目标是获奖，要多考虑不同情况；每次都要简洁；标题有点生硬",
  )
  inspect(scope.items.length(), content="0")
  desk_local_send(scope, true, "给新手用，添加导出示例")
  inspect(titles_of(scope).join(" | "), content="添加导出示例")
  desk_local_send(scope, true, "把设计方向写进工作记忆")
  assert_true(titles_of(scope).any(fn(t) { t.contains("工作记忆") }))
  let ordinary = desk()
  desk_local_send(
    ordinary, true, "普通模式怎么检查任务是否完成 还有普通没办法提炼待办吗",
  )
  inspect(ordinary.items.length(), content="0")
  desk_local_send(
    ordinary, true, "标题栏最右加上图钉图标 点击置顶/取消置顶",
  )
  inspect(ordinary.items.length(), content="2")
  let brief_ = desk()
  desk_local_send(
    brief_, true, "删除待办增加弹窗二次确认 修改标题；手动置顶>自动置顶",
  )
  inspect(brief_.items.length(), content="3")
  inspect(titles_of(brief_)[0], content="删除待办前二次确认")
}

///|
test "self-check CheckReplyFlow: detail request, choice with context, linked actions, both scopes" {
  for smart in [false, true] {
    let d = desk()
    // In smart mode with no model answer, the window falls back to the local reading.
    let send = fn(text : String) {
      ignore(desk_send(d, true, text, smart~, answer=""))
    }
    send("点击展开待办可以看到谁记的·什么时候记的")
    inspect(
      titles_of(d).join(" | "),
      content="展开待办显示记录人和时间",
    )
    send("增加一键导出和导入规则 一键导入要弹窗确认")
    inspect(d.items.length(), content="3")
    inspect(titles_of(d)[2], content="一键导入规则（弹窗确认）")
    send("增加单条催办和一键催办")
    inspect(d.items.length(), content="5")
    inspect(titles_of(d)[4], content="添加一键催办")
  }
}

///|
test "self-check custom rules: own words, ignore words and completion words" {
  let d = desk()
  let say = fn(
    user : Bool,
    text : String,
    words : Array[String],
    ignore_ : Array[String],
    done_ : Array[String],
  ) {
    let input = desk_input(d, user, text, 1.0)
    input["words"] = Json::array(words.map(Json::string))
    input["ignore"] = Json::array(ignore_.map(Json::string))
    input["completionWords"] = Json::array(done_.map(Json::string))
    input["edited"] = Json::boolean(true)
    input["editedIgnore"] = Json::boolean(true)
    input["editedDone"] = Json::boolean(true)
    desk_apply(d, desk_local(Json::object(input)))
  }
  let words = ["安排一下", "劳驾"]
  let ignore_ = ["随口一说"]
  let done_ = ["已交付"]
  say(
    true,
    "添加测试按钮",
    default_words().filter(fn(w) { w != "添加" }),
    default_ignore(),
    ["已完成"],
  )
  inspect(d.items.length(), content="0")
  for
    text in [
      "添加测试按钮", "我希望工具图标折叠在任务栏右下角", "安排一下：修首页",
    ] {
    say(true, text, words, ignore_, done_)
  }
  say(false, "已完成：修首页", words, ignore_, done_)
  say(true, "添加按钮，随口一说", words, ignore_, done_)
  say(true, "已交付：修首页", words, ignore_, done_)
  inspect(titles_of(d).join(" | "), content="修首页")
  inspect(done_count(d), content="0")
  say(false, "已交付：修首页未完成", words, ignore_, done_)
  inspect(done_count(d), content="0")
  say(false, "已交付：修首页", words, ignore_, done_)
  inspect(done_count(d), content="1")
}
