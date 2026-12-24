///|
test "Unicode operator and UI parsing" {
  inspect(
    ui_parts(
      "点击设置之后弹出窗口 按类型分类对话 顶上有搜索栏可以搜索标题 可以按类型筛选",
    ).length(),
    content="4",
  )
  inspect(object_key("请帮我添加搜索按钮！"), content="搜索按钮")
}

///|
test "structured repairs survive intake and require a fix even if a model accepts diagnosis" {
  let state = advance({
    "role": "user",
    "text": "1. 修改判断规则的界面 2. 修复待办不打勾",
  })
  let partial = advance({
    "role": "assistant",
    "armed": true,
    "rows": prop(state, "rows"),
    "text": "自定义判断规则窗口里的说明文字已更新。查明了自动勾选失败的原因。",
    "hints": [
      { "id": "m2", "proof": "查明了自动勾选失败的原因。" },
    ],
  })
  inspect(str(partial, "decision"), content="block")
  inspect(strings(partial, "left").join("/"), content="修复待办不打勾")
  let done = advance({
    "role": "assistant",
    "rows": prop(partial, "rows"),
    "text": "自动打勾的问题已经修好了。",
  })
  inspect(strings(done, "left").length(), content="0")
}

///|
test "a complete multi-sentence smart quote can be verified but plans and invented snippets cannot" {
  let quote = "入口已放到右上角。按键可以用了。"
  fn result(text : String, proof : String) -> String {
    let state = advance({
      "role": "assistant",
      "text": Json::string(text),
      "rows": [{ "id": "a", "title": "调整菜单导航" }],
      "hints": [{ "id": "a", "proof": Json::string(proof) }],
    })
    str(array_field(state, "rows")[0], "status")
  }
  inspect(result(quote, quote), content="done")
  inspect(
    result(
      "入口已放到右上角。等你确认。按键可以用了。", quote,
    ),
    content="open",
  )
  inspect(result("示例：" + quote, quote), content="open")
  inspect(result("我会把入口移过去。", quote), content="open")
  inspect(
    result(
      "入口已放到右上角，等你确认。", "入口已放到右上角",
    ),
    content="open",
  )
}

///|
test "edits preserve held tasks, custom keywords are literal" {
  let rows : Json = [{ "id": "x", "title": "添加红色按钮", "held": true }]
  let state = advance({
    "role": "proposals",
    "rows": rows,
    "text": "不用红色按钮了",
    "changes": [
      { "id": "x", "action": "cancel", "quote": "不用红色按钮了" },
      { "action": "add", "quote": "新建按钮", "title": "新建按钮" },
    ],
  })
  inspect(array_field(state, "rows").length(), content="0")
  let custom = advance({
    "role": "intake",
    "custom": true,
    "words": ["[加]"],
    "text": "添加按钮；[加]：检查布局",
  })
  inspect(str(array_field(custom, "rows")[0], "title"), content="检查布局")
  let update = advance({
    "role": "intake",
    "rows": [{ "id": "a", "title": "添加红色按钮" }],
    "text": "把红色按钮换成蓝色按钮",
  })
  inspect(
    str(array_field(update, "rows")[0], "title"),
    content="添加蓝色按钮",
  )
}

///|
test "reference document without an instruction is not a task" {
  let state = advance({
    "role": "user",
    "text": "项目申报书样本\n- 支持导入\n- 添加按钮\n你看样本",
  })
  inspect(strings(state, "left").length(), content="0")
  let action = advance({
    "role": "user",
    "text": "按这个文档开发\n## 需求\n- [ ] 添加侧栏\n- [x] 添加按钮\n1. 支持导出\n## 示例\n- 删除侧栏",
  })
  inspect(
    strings(action, "left").join("/"),
    content="添加侧栏/支持导出",
  )
}

///|
test "reordering and diagnosis require clear evidence" {
  inspect(
    receipt_names(
      "按选中的对话自动排序", "已实现当前对话自动排到最前面。",
    ),
    content="true",
  )
  inspect(
    receipt_names(
      "按选中的对话自动排序", "当前对话已手动置顶。",
    ),
    content="false",
  )
  inspect(
    receipt_names(
      "排查一项也没划掉", "查明了自动勾选失败的原因。",
    ),
    content="true",
  )
  inspect(
    receipt_names(
      "修复待办不打勾", "查明了自动勾选失败的原因。",
    ),
    content="false",
  )
  inspect(
    receipt_names("修复待办不打勾", "准备修复待办不打勾。"),
    content="false",
  )
}

///|
test "repair receipts require a complete object and a confirmed outcome" {
  let title = "修复报表导出异常"
  for
    text in [
      "报表导出已恢复正常。", "报表导出已经修好了。", "已确认，报表导出正常了。",
      "报表导出恢复正常，测试通过。",
    ] {
    let result = advance({
      "role": "assistant",
      "text": Json::string(text),
      "rows": [{ "id": "a", "title": Json::string(title) }],
    })
    inspect(strings(result, "left").length(), content="0")
  }
  for
    text in [
      "修好了。", "导出已经修好了。", "报表导入已恢复正常。",
      "报表导出应该恢复正常了。", "报表导出恢复正常，但还需确认。",
      "如果报表导出恢复正常就可以了。", "报表导出还没恢复正常。",
      "报表导出已恢复正常了吗？", "报表导出已恢复正常，仍有部分失败。",
    ] {
    let result = advance({
      "role": "assistant",
      "text": Json::string(text),
      "rows": [{ "id": "a", "title": Json::string(title) }],
    })
    inspect(strings(result, "left").length(), content="1")
  }
}

///|
test "later retraction keeps only the failed repair open" {
  let state = advance({
    "role": "assistant",
    "desktop": true,
    "armed": true,
    "text": "报表导出已恢复正常。报表导入已恢复正常。更正，报表导出仍然失败。",
    "rows": [
      { "id": "a", "title": "修复报表导出异常" },
      { "id": "b", "title": "修复报表导入异常" },
    ],
    "hints": [{ "id": "a", "proof": "报表导出已恢复正常" }],
  })
  inspect(strings(state, "left").join("/"), content="修复报表导出异常")
  inspect(str(state, "decision"), content="block")
}

///|
test "multiple named services must all work before closing a single outage" {
  fn status(text : String) -> String {
    let result = advance({
      "role": "assistant",
      "text": Json::string(text),
      "desktop": true,
      "rows": [{ "id": "a", "title": "排查Alpha和Beta都打不开" }],
      "hints": [{ "id": "a", "proof": "已经恢复了" }],
    })
    str(array_field(result, "rows")[0], "status")
  }
  inspect(
    status("Alpha和Beta都能正常打开。更正，Beta仍然打不开。"),
    content="open",
  )
  inspect(
    status("Alpha和Beta都能正常打开。Beta仍然超时。"),
    content="open",
  )
  inspect(
    status("Beta刚才超时。Alpha和Beta现在都能正常打开。"),
    content="done",
  )
  inspect(
    status(
      "已经恢复了。Alpha、Beta、Gamma前后两次测试都能正常打开。",
    ),
    content="done",
  )
  inspect(
    status("复测：Beta和Alpha均可以正常访问。"),
    content="done",
  )
  inspect(
    status("Alpha能正常打开。Beta能正常打开。"),
    content="done",
  )
  inspect(
    status("已经恢复了。Alpha能正常打开。Beta仍然超时。"),
    content="open",
  )
  inspect(
    status("已经恢复了。Alpha、Beta2都能正常打开。"),
    content="open",
  )
  inspect(
    status("单独测试Alpha、Beta都能正常打开。"),
    content="open",
  )
  inspect(status("Alpha和Beta都能正常打开吗？"), content="open")
  inspect(status("已完成：排查Alpha和Beta都打不开"), content="done")
}

///|
test "a fault report keeps an explicit verb and an existing title still matches" {
  for verb in ["排查", "修复"] {
    let title = verb + "Alpha和Beta都打不开"
    let state = advance({ "role": "intake", "text": Json::string(title) })
    inspect(
      str(array_field(state, "rows")[0], "title") == title,
      content="true",
    )
  }
  inspect(
    access_targets("排查排查Alpha和Beta都打不开").join("/"),
    content="alpha/beta",
  )
}

///|
test "placement summaries preserve the requested direction across edits" {
  let quote = "常用工具怎么排那么下 常用工具放上面"
  let result = advance({
    "role": "proposals",
    "text": Json::string(quote),
    "changes": [
      {
        "action": "add",
        "quote": Json::string(quote),
        "title": "把工具排到常用工具下面",
      },
    ],
  })
  let entry = array_field(result, "rows")[0]
  inspect(str(entry, "title"), content="常用工具放上面")
  inspect(str(entry, "source") == quote, content="true")
  let edited = advance({
    "role": "proposals",
    "text": "把搜索框移到左边",
    "rows": [{ "id": "x", "title": "搜索框放右边" }],
    "changes": [
      {
        "id": "x",
        "action": "rename",
        "quote": "把搜索框移到左边",
        "title": "搜索框放右边",
      },
    ],
  })
  inspect(
    str(array_field(edited, "rows")[0], "title"),
    content="把搜索框移到左边",
  )
  inspect(
    placement_title("按钮放右边", "左边放标题，按钮放右边"),
    content="按钮放右边",
  )
  inspect(
    placement_title("保留在右边", "别把按钮移到左边"),
    content="保留在右边",
  )
}

///|
test "swap receipts require the full subject and a completed action" {
  let title = "对调第一步的两个按钮"
  inspect(
    receipt_names(title, "第一步的两个按钮已对调。"),
    content="true",
  )
  inspect(
    receipt_names(title, "已将第一步的两个按钮交换位置。"),
    content="true",
  )
  inspect(
    receipt_names(title, "第二步的两个按钮已对调。"),
    content="false",
  )
  inspect(
    receipt_names(title, "第一步的两个按钮还没对调。"),
    content="false",
  )
  inspect(
    receipt_names(title, "打算对调第一步的两个按钮。"),
    content="false",
  )
}

///|
test "placement receipts need the same subject and destination" {
  let rows : Json = [{ "id": "x", "title": "常用工具放上面" }]
  let confirmed = advance({
    "role": "assistant",
    "rows": rows,
    "text": "已把常用工具移到上方。",
  })
  inspect(str(array_field(confirmed, "rows")[0], "status"), content="done")
  for
    line in [
      "常用工具已放到下面", "其他工具已放到上方", "准备把常用工具放到上面",
      "常用工具还没放到上面",
    ] {
    let result = advance({
      "role": "assistant",
      "rows": rows,
      "text": Json::string(line),
      "hints": if line == "常用工具已放到下面" {
        [{ "id": "x", "proof": Json::string(line) }]
      } else {
        []
      },
    })
    inspect(strings(result, "left").length(), content="1")
  }
}

///|
test "numbered results preserve boundaries, quotes and locks" {
  let rows : Json = [
    { "id": "a", "title": "导出报表" },
    { "id": "b", "title": "添加搜索框" },
    { "id": "c", "title": "修改标题" },
    { "id": "d", "title": "更新按钮", "held": true },
    { "id": "e", "title": "调整主题", "manual": true },
  ]
  let batch = advance({
    "role": "assistant",
    "text": "**已完成**\n1. 导出报表\n2. 添加搜索框\n3. 更新按钮\n4. 调整主题\n**待确认**\n5. 修改标题",
    "rows": rows,
  })
  inspect(
    str(array_field(batch, "rows")[0], "proof"),
    content="**已完成**\n1. 导出报表",
  )
  inspect(strings(batch, "left").join("/"), content="修改标题/调整主题")
  let typed = advance({
    "role": "assistant",
    "text": "1. 报表已导出。\n2. 搜索框已添加。\n3. 标题还没修改。",
    "rows": rows,
  })
  inspect(strings(typed, "left").join("/"), content="修改标题/调整主题")
  for
    t in [
      "已完成：\n- 导出报表\n更正，导出报表还没做完。", "示例：\n已完成：\n- 导出报表",
      "> 已完成：\n> - 导出报表", "~~~\n已完成：\n- 导出报表\n~~~",
      "待处理：\n1. 导出报表", "已完成：\n1. 导出报表（待验证）",
    ] {
    let result = advance({
      "role": "assistant",
      "rows": rows,
      "text": Json::string(t),
    })
    inspect(str(array_field(result, "rows")[0], "status"), content="open")
  }
  let custom = advance({
    "role": "assistant",
    "custom": true,
    "text": "已完成：\n- 导出报表",
    "rows": rows,
  })
  inspect(str(array_field(custom, "rows")[0], "status"), content="open")
}

///|
test "scope pairs are tracked and checked independently" {
  for
    text in [
      "做一个点了就催和一键催办按钮", "增加单条催办和一键催办",
    ] {
    let s = advance({
      "role": "user",
      "text": Json::string(text),
      "conservative": true,
    })
    inspect(
      strings(s, "left").join("/"),
      content="添加单条催办/添加一键催办",
    )
    let one = end_turn(s, "已完成：添加单条催办")
    inspect(strings(one, "left").join("/"), content="添加一键催办")
  }
  inspect(
    paired_actions("支持单条和批量删除").unwrap_or([]).join("/"),
    content="添加单条删除/添加批量删除",
  )
  assert_true(paired_actions("不要单条催办和一键催办") is None)
}

///|
test "manual reminders never cross conversations or silently omit the ninth item" {
  let items : Array[Json] = [
    { "id": "x", "sid": "s", "title": "搜索" },
    { "id": "y", "sid": "s", "title": "导出", "follow": false },
    { "id": "t", "sid": "s", "title": "结束", "done": true },
    { "id": "u", "sid": "s", "title": "删除", "removed": true },
    { "id": "p", "sid": "s", "title": "取消", "cancelled": true },
    { "id": "other", "sid": "o", "title": "无关" },
  ]
  let bulk = advance({
    "role": "nudge",
    "sid": "s",
    "items": Json::array(items),
  })
  inspect(strings(bulk, "ids").join("/"), content="x")
  let single = advance({
    "role": "nudge",
    "sid": "s",
    "items": Json::array(items),
    "selected": "y",
  })
  inspect(strings(single, "ids").join("/"), content="y")
  let paused = advance({
    "role": "nudge",
    "sid": "s",
    "items": Json::array(items),
    "paused": true,
  })
  inspect(str(paused, "reason"), content="")
  for i in 1..<=10 {
    items.push({
      "id": Json::string(i.to_string()),
      "sid": "s",
      "title": "其他待办",
    })
  }
  let all_items = advance({
    "role": "nudge",
    "sid": "s",
    "items": Json::array(items),
  })
  inspect(strings(all_items, "ids").length(), content="11")
}

///|
test "imperatives may bind to a single problem in the last assistant answer" {
  let problem = advance({
    "role": "assistant",
    "text": "对照了测试结果。搜索速度确实还不够快。",
  })
  inspect(str(problem, "topic"), content="搜索速度")
  inspect(strings(problem, "left").length(), content="0")
  let request = advance({
    "role": "user",
    "topic": prop(problem, "topic"),
    "text": "那你优化一下",
  })
  inspect(strings(request, "left").join("/"), content="优化搜索速度")
  let result = end_turn(request, "已优化搜索速度。")
  inspect(decode_rows(result)[0].task.proof, content="已优化搜索速度")
  for
    s in [
      "导出速度太慢。搜索结果不够准确。", "举例，页面加载太慢。",
      "需要你批准。页面加载太慢。", "我还没拿到反馈。", "> 页面加载太慢。",
    ] {
    inspect(problem_topic(s), content="")
  }
  let no = advance({ "role": "user", "text": "那你优化一下" })
  inspect(strings(no, "left").length(), content="0")
  let ask = advance({
    "role": "user",
    "text": "整理的时候会参考上一条回复吗？",
    "topic": "搜索速度",
  })
  inspect(strings(ask, "left").length(), content="0")
  inspect(str(ask, "topic"), content="")
  inspect(
    picked_request(
      "整理并保留三项", "你要怎么整理本对话的旧待办？",
    ),
    content="",
  )
}

///|
test "only narrow a fault with a known alternative" {
  let before = "修复批量导出需手动确认"
  inspect(
    scope_change({
      "recent": Json::string(before),
      "scopes": ["单条导出"],
      "text": "批量倒是可以",
    }),
    content="修复单条导出需手动确认",
  )
  inspect(
    scope_change({
      "recent": Json::string(before),
      "scopes": ["单条导出", "单个导出"],
      "text": "批量倒是可以",
    }),
    content="",
  )
  inspect(
    scope_change({
      "recent": Json::string(before),
      "scopes": ["单条删除"],
      "text": "批量倒是可以",
    }),
    content="",
  )
  inspect(
    scope_change({
      "recent": Json::string(before),
      "scopes": ["单条导出"],
      "text": "批量也不行",
    }),
    content="",
  )
}

///|
test "an eliminated manual step is evidence only for its matching action" {
  let rows : Json = [
    { "id": "x", "title": "修复单条导出需要手动确认" },
    { "id": "y", "title": "修复批量导出需要手动确认" },
  ]
  let line = "单条导出现在可以直接保存，不用手动确认。"
  let result = advance({
    "role": "assistant",
    "rows": rows,
    "text": Json::string(line),
    "hints": [{ "id": "y", "proof": Json::string(line) }],
  })
  inspect(
    strings(result, "left").join("/"),
    content="修复批量导出需要手动确认",
  )
  for
    s in [
      "单条导出现在可以直接保存，不用手动选择。", "建议单条导出可以直接保存，不用手动确认。",
      "单条导出现在可以直接保存，不用手动确认，但未生效。",
      "单条导出还需要手动确认。",
    ] {
    let keep = advance({
      "role": "assistant",
      "rows": rows,
      "text": Json::string(s),
    })
    inspect(strings(keep, "left").length(), content="2")
  }
}

///|
test "panel owns notification controls, menu availability and progress" {
  let entries : Json = [
    { "sid": "one", "id": "a", "title": "导出", "follow": false },
    { "sid": "one", "id": "b", "done": true },
    { "sid": "one", "id": "c", "cancelled": true },
    { "sid": "one", "id": "d", "removed": true },
  ]
  let nodes = array_field(
    advance({ "role": "panel", "items": entries }),
    "nodes",
  )
  assert_false(flag(nodes[0], "canNudge"))
  assert_true(flag(nodes[1], "showNudge"))
  let paused = array_field(
    advance({ "role": "panel", "paused": ["one"], "items": entries }),
    "nodes",
  )
  assert_false(flag(paused[1], "showNudge"))
  inspect(str(prop(paused[0], "menu"), "toggle"), content="resume")
  let stats = advance({ "role": "progress", "items": entries })
  inspect(strings(stats, "counts").join("/"), content="1/1/1")
  inspect(str(stats, "percent"), content="67%")
  inspect(
    str(advance({ "role": "progress", "items": [] }), "percent"),
    content="0%",
  )
  let pause = group_options("one", false, false, true, "pause")
  inspect(str(pause, "confirm"), content="pause")
  assert_true(flag(pause, "paused"))
  assert_false(
    flag(group_options("one", true, true, false, "delete"), "allowed"),
  )
  inspect(
    str(group_options("one", true, true, false, "resume"), "confirm"),
    content="",
  )
  assert_true(flag(first_steps("1"), "primaryLeft"))
  inspect(str(first_steps("1"), "backStep"), content="2")
  inspect(str(first_steps("2"), "backStep"), content="1")
  inspect(str(first_steps("3"), "nextStep"), content="0")
}

///|
test "specific admission outranks an earlier receipt and a model allow" {
  let rows : Json = [
    { "id": "a", "title": "修改标题颜色" },
    { "id": "b", "title": "调整按钮顺序" },
    { "id": "c", "title": "添加搜索" },
  ]
  let res = advance({
    "role": "assistant",
    "armed": true,
    "text": "已完成：修改标题颜色。已完成：添加搜索。更正，我把标题颜色改错了。",
    "rows": rows,
    "hints": [{ "id": "a", "proof": "已完成：修改标题颜色" }],
  })
  inspect(str(res, "decision"), content="block")
  inspect(
    decode_rows(res).map(fn(r) { r.task.state }).join("/"),
    content="待办/待办/完成",
  )
  let message = str(res, "reason")
  assert_true(message.contains("修改标题颜色"))
  assert_false(message.contains("按钮顺序"))
  let check = advance({
    "role": "policy",
    "armed": true,
    "review": "allow",
    "needsCorrection": prop(res, "needsCorrection"),
  })
  inspect(str(check, "review"), content="continue")
  let missed = advance({
    "role": "assistant",
    "armed": true,
    "text": "我只改了标题颜色，漏了按钮顺序。",
    "rows": rows,
  })
  assert_true(str(missed, "reason").contains("调整按钮顺序"))
  assert_false(str(missed, "reason").contains("标题颜色"))
}

///|
test "a repair must follow the admission, not just promise a fix" {
  let rows : Json = [
    { "id": "a", "title": "调整按钮顺序" },
    { "id": "b", "title": "添加搜索" },
  ]
  for
    s in [
      "我把按钮顺序做反了，现在已修正并验证通过。", "我做错了，按钮顺序已修正。",
    ] {
    let res = advance({
      "role": "assistant",
      "armed": true,
      "text": Json::string(s),
      "rows": rows,
    })
    inspect(str(res, "decision"), content="allow")
    inspect(decode_rows(res)[0].task.state, content="完成")
    assert_true(s.contains(decode_rows(res)[0].task.proof))
  }
  for
    s in [
      "我把按钮顺序做反了。稍后修正。", "我做错了，按钮顺序反了。",
      "按钮顺序已调整，后来发现做反了。", "我把按钮顺序做反了。我会修正。",
    ] {
    let res = advance({
      "role": "assistant",
      "armed": true,
      "text": Json::string(s),
      "rows": rows,
    })
    inspect(str(res, "decision"), content="block")
    inspect(decode_rows(res)[0].task.state, content="待办")
    assert_false(str(res, "reason").contains("添加搜索"))
  }
}

///|
test "only the current conversation and eligible work can be retried" {
  let rows : Json = [
    { "id": "a", "title": "调整按钮顺序", "follow": false },
    { "id": "b", "title": "添加搜索" },
  ]
  let res = advance({
    "role": "assistant",
    "armed": true,
    "text": "我把按钮顺序做反了。",
    "rows": rows,
  })
  inspect(str(res, "decision"), content="allow")
  let wait = advance({
    "role": "assistant",
    "armed": true,
    "text": "我漏了搜索，需要你确认。",
    "rows": rows,
  })
  inspect(str(wait, "decision"), content="wait")
  let once = advance({
    "role": "assistant",
    "armed": true,
    "sent": true,
    "text": "我漏了搜索。",
    "rows": rows,
  })
  inspect(str(once, "decision"), content="once")
  for
    s in [
      "比如我漏了搜索。", "我没有做错。", "> 我做错了。", "如果我做反了。",
      "用户说我做错了。", "我做错了吗？", "我说的是「做错了」。",
      "\u0060\u0060\u0060\n我把搜索做错了\n\u0060\u0060\u0060",
    ] {
    let a = advance({
      "role": "assistant",
      "text": Json::string(s),
      "rows": rows,
    })
    assert_false(flag(prop(a, "assessment"), "seen"))
  }
}

///|
test "implicit targets prefer a verified current quote, then one changed row" {
  let rows : Json = [
    { "id": "a", "title": "修改标题颜色" },
    { "id": "b", "title": "添加搜索" },
  ]
  let text = "我做错了。"
  let res = advance({
    "role": "assistant",
    "armed": true,
    "text": Json::string(text),
    "rows": rows,
    "recentId": "b",
    "mistakes": [{ "id": "a", "quote": "不存在" }],
  })
  assert_true(str(res, "reason").contains("添加搜索"))
  assert_false(str(res, "reason").contains("标题颜色"))
  let model = advance({
    "role": "assistant",
    "armed": true,
    "text": "我只给了方案，没落实。",
    "rows": rows,
    "mistakes": [{ "id": "a", "quote": "我只给了方案，没落实。" }],
  })
  assert_true(str(model, "reason").contains("标题颜色"))
  assert_false(str(model, "reason").contains("添加搜索"))
  let vague = advance({
    "role": "assistant",
    "armed": true,
    "text": Json::string(text),
    "rows": rows,
  })
  assert_true(str(vague, "reason").contains("回看"))
  assert_false(str(vague, "reason").contains("标题颜色"))
  let user = advance({
    "role": "user",
    "text": "添加搜索",
    "rows": [{ "id": "a", "title": "修改标题颜色" }],
  })
  assert_true(str(user, "recentId") != "")
}

///|
test "commitments can start review without an existing checklist" {
  let res = advance({
    "role": "assistant",
    "text": "我会继续排查搜索问题，并更新说明。",
  })
  inspect(
    strings(res, "left").join("/"),
    content="排查搜索问题/更新说明",
  )
  inspect(str(res, "decision"), content="block")
  let again = advance({
    "role": "assistant",
    "rows": prop(res, "rows"),
    "text": "我会继续排查搜索问题。",
    "continued": true,
  })
  inspect(str(again, "decision"), content="once")
  inspect(decode_rows(again).length(), content="2")
  let wait = advance({
    "role": "assistant",
    "text": "我会继续排查搜索问题。需要你确认。",
  })
  inspect(str(wait, "decision"), content="wait")
  for
    text in [
      "如果你同意，我会继续更新说明。", "> 我会继续更新说明。",
      "我可以更新说明。", "我会继续。", "我会改好", "我不会更新说明。",
      "我会等你确认。", "我会明天更新说明。",
    ] {
    inspect(
      decode_rows(advance({ "role": "assistant", "text": Json::string(text) })).length(),
      content="0",
    )
  }
}

///|
test "a concrete version can narrow a wildcard request without duplicating it" {
  let res = advance({
    "role": "assistant",
    "text": "还是没找到。对不起。4256 我会继续想办法找，不拿其他版本代替。",
    "rows": [
      { "id": "one", "title": "切换到 4xxx 旧版" },
      { "id": "two", "title": "写说明" },
    ],
  })
  inspect(decode_rows(res).length(), content="2")
  inspect(str(res, "decision"), content="block")
  assert_true(str(res, "reason").contains("4xxx"))
  assert_false(str(res, "reason").contains("写说明"))
  let cases : Array[Json] = [
    { "id": "1", "title": "更新说明", "follow": false },
    { "id": "1", "title": "更新说明", "status": "cancelled" },
    { "id": "1", "title": "更新说明", "held": true },
  ]
  for row in cases {
    let quiet = advance({
      "role": "assistant",
      "text": "我会继续更新说明。",
      "rows": Json::array([row]),
    })
    inspect(str(quiet, "decision"), content="allow")
    inspect(decode_rows(quiet).length(), content="1")
  }
}

///|
test "bilingual handoff can be completed independently of release" {
  let rows : Json = [
    { "id": "1", "title": "写 handoff 文档" },
    { "id": "2", "title": "发布" },
  ]
  let done = advance({
    "role": "assistant",
    "rows": rows,
    "text": "做好了，交接文档也写好了。还没发布。",
  })
  inspect(strings(done, "left").join("/"), content="发布")
  for
    s in [
      "交接文档还没写好。", "交接文档写好了之后再发布。", "比如交接文档写好了。",
    ] {
    inspect(
      strings(
        advance({ "role": "assistant", "rows": rows, "text": Json::string(s) }),
        "left",
      ).length(),
      content="2",
    )
  }
}

///|
test "a promise needs a concrete object" {
  let before = advance({
    "role": "assistant",
    "text": "之前的是 4256 正式版。尚未找到 4256 安装包。",
  })
  let pause = advance({
    "role": "user",
    "text": "…………",
    "subject": prop(before, "subject"),
  })
  let got = advance({
    "role": "assistant",
    "text": "4256 我会继续想办法找。",
    "subject": prop(pause, "subject"),
  })
  inspect(
    strings(got, "left").join("/"),
    content="查找4256 正式版安装包",
  )
  let other = advance({
    "role": "assistant",
    "text": "我会继续排查。",
    "subject": "搜索异常",
  })
  inspect(strings(other, "left").join("/"), content="排查搜索异常")
  for
    s in [
      "我会继续检查。", "我会继续排查。", "我会继续修复。",
      "我会解决这个问题。", "我会继续找。", "我会继续处理。",
    ] {
    inspect(
      strings(advance({ "role": "assistant", "text": Json::string(s) }), "left").length(),
      content="0",
    )
  }
  inspect(
    pending_object("还没找到安装包。还没找到源代码。"),
    content="",
  )
}
