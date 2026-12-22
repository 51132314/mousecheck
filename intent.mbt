///|
/// Lightweight turn classification shared by the standalone and window hosts.
fn status_report(text : String) -> Bool {
  let mut phrase = text.trim(chars=" ！!。呀啊啦～~").to_owned()
  for
    prefix in [
      "那我", "我", "刚刚", "刚才", "已经", "都", "已", "点了", "点击了",
    ] {
    if phrase.has_prefix(prefix) {
      phrase = phrase.replace(old=prefix, new="")
    }
  }
  if text.contains("点了") && phrase == "保存" {
    return true
  }
  [
    "保存了", "保存好了", "保存成功", "存好了", "提交了", "提交好了",
    "发了", "上传了", "打开了", "关了", "改好了", "好了", "下载了",
    "登录了", "安装好了", "确认了", "完成了",
  ].contains(phrase)
}

///|
fn insist(text : String) -> Bool {
  let mut line = text.trim(chars=" ?？！!。吧呀啦啊哦呢嘛").to_owned()
  for
    word in [
      "那", "你", "倒是", "就", "赶紧", "快", "现在", "直接", "先",
      "帮我", "给我", "继续", "去",
    ] {
    if line.has_prefix(word) {
      line = line.replace(old=word, new="").trim().to_owned()
    }
  }
  for word in ["一下", "一个", "起来", "下"] {
    if line.has_suffix(word) {
      line = line.replace(old=word, new="")
    }
  }
  [
    "做", "弄", "改", "加", "搞", "修", "处理", "优化", "安排", "动手",
    "开工",
  ].contains(line)
}

///|
fn defects(text : String) -> Array[String] {
  let titles : Array[String] = []
  if text.length() > 100 ||
    has(text, [
      "如果", "假如", "举例", "比如", "怎么才能", "会不会", "假设",
      "示例", "不要记", "不用记", "仅供", "排查完", "查明", "原话",
      "能不能", "别记", "已经解决", "已修复", "为什么会", "是否",
      "修好了", "记账", "笔记", "记得", "不记得", "记住", "没记错",
    ]) {
    return titles
  }
  let line = text
    .replace_all(old=" ", new="")
    .trim(chars="？！?！!。")
    .to_owned()
  if has(line, [
      "这一条", "我是说", "那一句", "这句话", "引用", "只是问",
      "漏记率", "仅作参考", "例如", "不要", "不用", "不需要", "不想",
      "为什么不", "假如", "如果", "比如", "先别", "不要记录", "会怎么",
      "允许", "应该", "建议", "支持", "按下面", "举例", "优化一下",
      "这句", "那条", "保存了什么", "取消", "关闭自动跟进", "不跟进这",
      "选择是否",
    ]) ||
    line.has_suffix("吗") ||
    line.has_suffix("么") {
    return titles
  }
  if has(line, [
      "漏记", "没记上", "没记下", "没记录", "没有记录", "没有记下",
      "又没记", "还是没记", "不记录", "没进待办",
    ]) ||
    ["没记", "刚才没记", "刚刚没记"].contains(line) {
    titles.push("排查待办漏记")
  }
  if has(line, [
      "又没催", "没催办", "没自动催", "不催办", "没有催", "不跟进",
      "没自动跟进", "也没催", "漏催",
    ]) ||
    line == "没催" {
    titles.push("排查待办未自动催办")
  }
  if has(line, [
      "一项都不勾", "一项也没勾", "一条都没勾", "不勾已完成",
      "没自动勾", "不自动勾", "没有勾选", "不打勾", "没打勾", "不划掉",
      "没划掉", "漏勾",
    ]) {
    titles.push("排查待办未自动勾选")
  }
  if has(line, [
      "误记", "不该记", "莫名其妙记", "错误记录", "也被记成", "也被记了",
      "也记成待办",
    ]) {
    titles.push(
      if has(line, ["保存了", "提交了", "打开了", "保存好了"]) {
        "排查状态反馈被误记为待办"
      } else {
        "排查待办误记"
      },
    )
  }
  titles
}

///|
/// Only a single concrete suggestion can survive an intervening punctuation-only
/// message. Never infer permission from a proposal or from an acknowledgement.
fn proposal(text : String) -> String {
  if text.length() > 3000 ||
    has(text, [
      "举例", "示例", "假设", "如果", "例如", "待确认", "批准", "权限",
      "授权", "或是", "或者", "二选一", "不要", "不用", "已完成",
      "不能", "不建议", "先别", "<", "~~~", "\u0060\u0060\u0060",
    ]) {
    return ""
  }
  let options : Array[String] = []
  let lines = text
    .replace_all(old="**", new="")
    .replace_all(old="。", new="\n")
    .replace_all(old="！", new="\n")
  for src in lines.split("\n") {
    let s = src.trim().to_owned()
    if s.has_prefix(">") {
      continue
    }
    let pieces = s
      .replace_all(old=",", new="，")
      .split("，")
      .map(fn(x) { x.trim().to_owned() })
      .collect()
    for part in pieces {
      let mut a = part.trim(chars="吗么吧呢呀啊？? ").to_owned()
      let mut offered = false
      for
        prefix in [
          "我建议", "我可以", "建议", "也可以", "还可以", "要不要我",
          "我觉得还应该", "我觉得可以", "最好", "应该",
        ] {
        if a.has_prefix(prefix) {
          offered = true
          a = a.replace(old=prefix, new="")
          break
        }
      }
      if a.has_prefix("把") &&
        has(a, ["迁移到", "改写成", "合并到", "整合到", "移植到"]) &&
        (
          offered ||
          has(s, ["更稳妥", "更合适", "更好", "可以考虑", "建议"])
        ) {
        a = a.replace(old="也迁移到", new="迁移到")
        offered = true
      }
      if !offered {
        continue
      }
      for prefix in ["先", "再", "直接"] {
        if a.has_prefix(prefix) {
          a = a.replace(old=prefix, new="")
        }
      }
      if a.length() < 4 ||
        a.length() > 42 ||
        insist(a) ||
        has(a, [
          "这个", "那个", "一下", "它", "同时", "以及", "并且", "顺便",
          "然后", "还有", "REDACTED",
        ]) {
        continue
      }
      if [
          "添加", "增加", "改成", "开发", "修复", "优化", "做", "接入",
          "实现", "支持", "补上", "修改", "调整", "新增", "适配", "加上",
          "加", "把", "迁移", "合并",
        ].any(fn(v) { a.has_prefix(v) }) &&
        !options.contains(a) {
        options.push(a)
      }
    }
  }
  if options.length() == 1 {
    options[0]
  } else {
    ""
  }
}

///|
fn classify(input : Json) -> Json {
  let text = str(input, "text").trim().to_owned()
  let previous = str(input, "offer")
  let mut offer = ""
  let mut kind = "normal"
  let mut tasks : Array[String] = []
  if flag(input, "assistant") {
    offer = proposal(text)
    if offer == "" &&
      flag(input, "filler") &&
      has(text, ["对不起", "抱歉", "我错了"]) &&
      !has(text, [
        "批准", "授权", "不做", "停止", "暂停", "不建议", "不要",
        "选择",
      ]) {
      offer = previous
    }
  } else if text != "" && text.trim(chars="。….！!?？ ").length() == 0 {
    kind = "filler"
    offer = previous
  } else if status_report(text) {
    kind = "status"
  } else if insist(text) {
    kind = "resume"
    if previous != "" {
      tasks.push(previous)
    }
  } else {
    // An explicit repair is stronger than a report about the same fault.
    if !repair_request(text) &&
      numbered_items(text) is None &&
      document_tasks(text) is None {
      tasks = defects(text)
    }
    if tasks.length() > 0 {
      kind = "defects"
    }
  }
  {
    "engine": "mousecheck/moonbit",
    "kind": Json::string(kind),
    "offer": Json::string(offer),
    "titles": Json::Json(tasks),
  }
}

///|
fn repair_request(text : String) -> Bool {
  rx(
    text, "^(?:请你|请|帮我|你|再|先|麻烦|把|给我)*(?:修复|修好|解决|修正).+",
  )
}
