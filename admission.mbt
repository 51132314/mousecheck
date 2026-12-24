///|
/// A rich client can submit one proposed title at a time, including candidates
/// from an optional model. It cannot directly resurrect a deleted or locked row.
fn admit(input : Json) -> Json {
  let title = lead_trimmed(str(input, "title").trim().to_owned())
  // Keys are made here, so C# and MoonBit never disagree on what counts as
  // the same task. Precomputed keys are still accepted.
  let key = or_flat(str(input, "key"), title)
  let source = or_flat(str(input, "source"), str(input, "raw"))
  let mut action = "insert"
  let mut id = ""
  if title == "" ||
    key == "" ||
    source == "" ||
    is_bare_action(title) ||
    title.has_prefix("[别漏了·收工核对]") {
    action = "ignore"
  } else {
    for old in array_field(input, "existing") {
      if key != or_flat(str(old, "key"), str(old, "title")) &&
        source != or_flat(str(old, "source"), str(old, "original")) &&
        source != str(old, "signature") {
        continue
      }
      if flag(old, "removed") ||
        flag(old, "manual") ||
        flag(old, "held") ||
        !flag(old, "closed") {
        action = "ignore"
        id = ""
        break
      }
      action = "reopen"
      id = str(old, "id")
    }
  }
  {
    "engine": "mousecheck/moonbit",
    "action": Json::string(action),
    "id": Json::string(id),
    "title": Json::string(title),
    "sign": Json::string(source),
  }
}

///|
/// 「再把导出改成 CSV」「顺便加一个搜索框」 are titled 「把导出改成 CSV」
/// 「加一个搜索框」: a leading 再 / 还 / 另外 … goes when the action follows it,
/// so 「还原设置」 keeps its 还. The original words are kept separately.
fn lead_trimmed(title : String) -> String {
  sub(
    title, "^(?:还有|以及|另外|顺便|然后|接着|同时|再|还|也)+(?=把|将|给|在|加|添|增|改|删|去|做|修|补|写|换|调|让|弄|搞|检查|测试|实现|支持|显示|优化|更新|处理|找|查|核对|验证|整理|上传|发布|导出|导入|生成)",
    "",
  )
}

///|
fn or_flat(key : String, text : String) -> String {
  if key != "" {
    key
  } else {
    flat_key(text)
  }
}
