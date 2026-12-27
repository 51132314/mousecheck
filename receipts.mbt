///|
/// Words like “未” can describe the defect in a title. They are not a negative
/// verdict when the entire result names exactly one task.
fn receipt_names(title : String, line : String) -> Bool {
  let s = line.replace_all(old="**", new="").trim(chars=" 。！!").to_owned()
  // The exact title after 已完成： names the task, even if the title is itself
  // a question that was recorded as a task.
  if title.length() >= 2 &&
    ["已完成：", "已完成:"].any(fn(p) {
      s.has_prefix(p) && s[p.length():].trim().to_owned() == title
    }) {
    return true
  }
  if title.length() < 2 ||
    has(s, [
      "?", "？", "\n", "示例", "例如", "假如", "如果", "原文", "引用",
    ]) {
    return false
  }
  for
    prefix in [
      "已完成：", "已完成:", "完成了：", "已完成 ", "已完成了",
    ] {
    if s.has_prefix(prefix) &&
      s.replace(old=prefix, new="").trim().to_owned() == title {
      return true
    }
  }
  for
    suffix in [
      "已完成", "已经完成", "已完成了", "已做好", "已实现", "已启用",
      "已修好", "已修复", "已解决",
    ] {
    if s == title + suffix {
      return true
    }
  }
  if title.has_prefix("排查") {
    let what = title.replace(old="排查", new="")
    for
      prefix in [
        "已查明", "查明了", "已查清", "已修复", "已解决", "已修好",
        "已定位",
      ] {
      if s == prefix + what ||
        s == prefix + what + "的原因" ||
        s == prefix + what + "的问题" {
        return true
      }
    }
  }
  manual_step_receipt(title, s) ||
  restored_receipt(title, s) ||
  defect_receipt(title, s) ||
  order_receipt(title, s) ||
  outcome_matches(title, s)
}

///|
fn explicit_receipt(rows : Array[Row], line : String) -> Bool {
  rows
  .filter(fn(r) {
    !r.held &&
    !r.manual &&
    r.task.state == "待办" &&
    receipt_names(r.task.title, line)
  })
  .length() ==
  1
}
