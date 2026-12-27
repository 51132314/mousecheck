///|
/// The MoonBit example in README.md, kept here so CI runs it.
test "README: audit a short conversation" {
  let chat =
    #|用户：1. 标题居中 2. 导出 CSV
    #|助手：标题已经居中。导出 CSV 还没做好。
  let result = @mousecheck.checklist(chat)
  // One line per task: status, title, evidence, separated by tabs.
  inspect(
    result,
    content="完成\t标题居中\t标题已经居中\n待办\t导出 CSV\t",
  )
}
