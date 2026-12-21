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
