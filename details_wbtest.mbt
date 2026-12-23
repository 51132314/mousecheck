///|
test "record information appears only on open cards, including completed cards" {
  let raw : Json = {
    "title": "导出",
    "origin": "Codex",
    "writer": "本机规则",
    "recorded": "2026-01-02 03:04",
  }
  inspect(str(card(raw), "record"), content="")
  inspect(
    str(
      card({
        "title": "测试",
        "done": true,
        "expanded": true,
        "origin": "Codex",
        "writer": "本机规则",
        "recorded": "2026-01-02 03:04",
      }),
      "record",
    ),
    content="Codex · 本机规则 · 2026-01-02 03:04",
  )
  inspect(
    str(card({ "expanded": true, "manual": true }), "record"),
    content="记录方式未知 · 时间未保存",
  )
  inspect(
    str(
      card({
        "expanded": true,
        "origin": "手动添加",
        "writer": "手动添加",
      }),
      "record",
    ),
    content="手动添加 · 时间未保存",
  )
}

///|
test "guided setup offers three reversible steps" {
  inspect(str(first_steps("1"), "button"), content="选择工具")
  inspect(str(first_steps("2"), "button"), content="下一步")
  inspect(str(first_steps("3"), "button"), content="知道了")
}

///|
test "quoted instructions and simple approval are not new work" {
  inspect(
    reply_text("> 添加按钮\n> 更换主题\n添加搜索栏"),
    content="添加搜索栏",
  )
  inspect(reply_text("> 删除文件"), content="")
  inspect(picked_request("可以", "添加按钮吗？"), content="")
  inspect(
    picked_request(
      "一起做，首次显示，可跳过和重看", "这次要把新手指引一起做进统一版吗？",
    ),
    content="添加新手指引（首次显示，可跳过和重看）",
  )
  inspect(
    reply_text(
      "<send_user_message_question_reply>[]</send_user_message_question_reply>",
    ),
    content="",
  )
}

///|
test "paired actions share their object and keep the import confirmation" {
  let state = advance({
    "role": "user",
    "text": "增加一键导出和导入规则 一键导入要弹窗确认",
  })
  inspect(
    strings(state, "left").join("/"),
    content="一键导出规则/一键导入规则（弹窗确认）",
  )
  inspect(
    paired_actions("增加导入和导出菜单吗？") is None,
    content="true",
  )
}

///|
test "detail request is actionable, a question about availability is not" {
  let state = advance({
    "role": "user",
    "text": "点击展开待办可以看到谁记的·什么时候记的",
  })
  inspect(
    strings(state, "left").join("/"),
    content="展开待办显示记录人和时间",
  )
  inspect(
    detail_request("要不要让待办详情显示记录人？"),
    content="",
  )
}
