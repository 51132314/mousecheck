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
