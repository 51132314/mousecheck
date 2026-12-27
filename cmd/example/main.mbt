///|
/// `moon run cmd/example`: a few conversations, each checked the way the
/// Windows window reads them, with the checklist printed under it.
fn main {
  let examples = [
    (
      "提了四件事，助手只做好三件",
      (
        #|用户：1. 标题居中 2. 按钮变小 3. 导出 CSV
        #|助手：标题已经居中，按钮已缩小。导出 CSV 还没做好。
        #|用户：再加上来源筛选
        #|助手：已加上来源筛选。接下来准备做导出。
      ),
    ),
    (
      "中途说不要了",
      (
        #|用户：1. 标题居中 2. 加一个搜索框
        #|用户：搜索框不要了
        #|助手：标题已经居中。
      ),
    ),
    (
      "一句话说了两件事",
      (
        #|用户：修复登录 再加个搜索框
        #|助手：搜索框加好了。登录的问题还在查。
      ),
    ),
    (
      "先说 CSV，又改成 PDF",
      (
        #|用户：导出 CSV
        #|用户：导出改成 PDF
        #|助手：已经导出成 PDF 了。
      ),
    ),
  ]
  for e in examples {
    println("== " + e.0)
    println(e.1.trim().to_owned())
    println("-- 核对结果（状态、标题、完成依据）")
    println(@mousecheck.checklist(e.1).replace_all(old="\t", new=" | "))
    println("")
  }
}
