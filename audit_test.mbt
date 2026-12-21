///|
test "only an assistant result closes a task" {
  inspect(
    @mousecheck.audit(
      "用户：标题居中\n用户：可以\n助手：准备把标题居中",
    ),
    content="待办\t标题居中\t",
  )
  inspect(
    @mousecheck.audit("用户：标题居中\n助手：标题已居中"),
    content="完成\t标题居中\t标题已居中",
  )
}

///|
test "negative and future claims" {
  for
    reply in [
      "尚未完成导出", "已尝试导出但失败", "准备完成导出", "导出已经完成了吗？",
      "用户已同意导出",
    ] {
    inspect(
      @mousecheck.audit("用户：导出\n助手：" + reply),
      content="待办\t导出\t",
    )
  }
}

///|
test "numbering and partial completion" {
  inspect(
    @mousecheck.audit(
      "用户：1.标题居中2.按钮变小3.导出 CSV\n助手：已缩小按钮",
    ),
    content="待办\t标题居中\t\n完成\t按钮变小\t已缩小按钮\n待办\t导出 CSV\t",
  )
}

///|
test "a request can be revised or withdrawn" {
  inspect(
    @mousecheck.audit(
      "用户：导出 CSV\n用户：CSV改成JSON\n用户：取消导出",
    ),
    content="取消\t导出 JSON\t取消导出",
  )
}

///|
test "a generic summary is not evidence" {
  inspect(
    @mousecheck.audit("用户：标题居中\n助手：五项都已完成"),
    content="待办\t标题居中\t",
  )
}

///|
test "duplicate and progress question" {
  inspect(
    @mousecheck.audit(
      "用户：修复登录\n用户：修复登录\n用户：这个改了吗",
    ),
    content="待办\t修复登录\t",
  )
}

///|
test "wide list markers and nested version numbers" {
  inspect(
    @mousecheck.audit(
      "用户：（9）版本 1.2.3（10）字号 12.5 11、按钮变小",
    ),
    content="待办\t版本 1.2.3\t\n待办\t字号 12.5\t\n待办\t按钮变小\t",
  )
}

///|
test "role aliases, multiline lists, quotes and tool output" {
  inspect(
    @mousecheck.audit(
      "user:\n1. 搜索标题\n2. 保存文件\nassistant:\n已保存文件\n> 已搜索标题\ntool: 已搜索标题",
    ),
    content="待办\t搜索标题\t\n完成\t保存文件\t已保存文件",
  )
  inspect(
    @mousecheck.audit(
      "用户:导出图片\n~~~\n助手:导出图片已完成\n~~~",
    ),
    content="待办\t导出图片\t",
  )
}

///|
test "real fault, hypothetical, status query and repeated symptoms" {
  inspect(
    @mousecheck.audit(
      "用户：为什么搜索框打不开？\n用户：如果页面没反应怎么办？\n用户：之前说通过了离线测试。这个改了吗",
    ),
    content="待办\t排查搜索框打不开\t",
  )
  inspect(
    @mousecheck.audit(
      "用户：怎么又没划掉？\n用户：可是它也没划掉啊",
    ),
    content="待办\t排查待办未自动勾选\t",
  )
}

///|
test "stable ordinal revision preserves the subject and previous evidence" {
  inspect(
    @mousecheck.audit(
      "用户：1. 标题居中 2. 红色按钮\n助手：标题已居中\n用户：第二个改成蓝色\n用户：第1条改为标题左对齐",
    ),
    content="完成\t标题居中\t标题已居中\n待办\t蓝色按钮\t\n待办\t标题左对齐\t",
  )
  inspect(
    @mousecheck.audit("用户：1. 搜索 2. 保存\n用户：取消第2项"),
    content="待办\t搜索\t\n取消\t保存\t取消第2项",
  )
}

///|
test "evidence in free prose, scoped lists and exact constraints" {
  inspect(
    @mousecheck.audit(
      "用户：管理也换成圆角的弹窗\n助手：管理窗口已经改成圆角",
    ),
    content="完成\t管理也换成圆角的弹窗\t管理窗口已经改成圆角",
  )
  inspect(
    @mousecheck.audit(
      "用户：搜索标题\n助手：已完成以下\n- 搜索标题",
    ),
    content="完成\t搜索标题\t- 搜索标题",
  )
  inspect(
    @mousecheck.audit(
      "用户：搜索标题\n助手：准备做以下\n- 搜索标题",
    ),
    content="待办\t搜索标题\t",
  )
  inspect(
    @mousecheck.audit(
      "用户：按钮不要阴影\n助手：已完成：按钮不要阴影",
    ),
    content="完成\t按钮不要阴影\t已完成：按钮不要阴影",
  )
}

///|
test "structured report distinguishes cancelled from completed" {
  let data = @mousecheck.report(
    "用户：1. 保存文件 2. 登录 3. 搜索\n用户：取消登录\n助手：文件已保存",
  )
  assert_true(data.contains("\"cancelled\":1"))
  assert_true(data.contains("\"open\":1"))
  assert_true(data.contains("\"done\":1"))
  assert_true(data.contains("\"evidence\":\"文件已保存\""))
}
