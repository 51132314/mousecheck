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
      "这个", "它", "帮我", "给我", "继续", "去",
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
    "开工", "改进", "修复",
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
  let mut topic = ""
  let mut correction = ""
  let mut kind = "normal"
  let mut tasks : Array[String] = []
  if flag(input, "assistant") {
    offer = proposal(text)
    if offer == "" {
      topic = problem_topic(text)
    }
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
  } else if context_question(text) {
    kind = "question"
  } else if scope_change(input) != "" {
    correction = scope_change(input)
    kind = "correct"
  } else if status_report(text) {
    kind = "status"
  } else if insist(text) {
    kind = "resume"
    if previous != "" {
      tasks.push(previous)
    } else if str(input, "topic") != "" &&
      rx(text, "优化|改进|改一下|修复|修一下") {
      let action = if rx(text, "修复|修一下") {
        "修复"
      } else {
        "优化"
      }
      tasks.push(action + str(input, "topic"))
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
    "topic": Json::string(topic),
    "correction": Json::string(correction),
    "subject": Json::string(pending_object(text)),
    "titles": Json::Json(tasks),
  }
}

///|
fn repair_request(text : String) -> Bool {
  rx(
    text, "^(?:请你|请|帮我|你|再|先|麻烦|把|给我)*(?:修复|修好|解决|修正).+",
  )
}

///|
/// A problem is a reference, not a request. Carry only one short, unquoted
/// subject to the next turn. Never turn it into work without an imperative.
fn problem_topic(text : String) -> String {
  if text.length() > 4200 ||
    rx(
      text, "需要你|请确认|等你|待确认|授权|审批|禁止|<[a-zA-Z]|~~~|\u0060\u0060\u0060|\\[REDACTED\\]",
    ) {
    return ""
  }
  let topics : Array[String] = []
  for raw in divide(text, "[。！？!；\\n]+") {
    let s = raw.trim().to_owned().replace_all(old="**", new="")
    if rx(
        s, "^(?:>|[-*]|\\d+[.、])|举例|例如|比如|假设|示例|如果|你说|曾经|原来|之前|已经修|已解决|可以吗|[?？]|可能|似乎",
      ) {
      continue
    }
    let m = captures(
      s, "(?:^|[，,：:])\\s*(?:现在的|目前的|目前|现在|问题是|这个|这里的)?([\\p{L}0-9· ]{2,22}?)(?:确实|目前|现在|还是|依然|仍然|仍|还|有点|比较|一直|总是|经常|偶尔)*(?:不够(?:聪明|稳定|准确|好用|清晰|可靠|快|流畅|直观|明显|灵敏)|不太(?:准|稳定|好用|灵敏)|不准|不稳定|不灵敏|不准确|太慢|太小|太大|太长|会漏勾|会漏记|会卡住|有问题|有点慢|需要优化|还有问题)(?:了|的)?[！! ]*$",
    )
    if m.length() == 0 {
      continue
    }
    let topic = m[1].trim().to_owned()
    if topic.length() < 2 ||
      rx(
        topic, "^(?:你|我|它|这里|那个|这个|这样|这种|这条|目前|现在|还是)|或者|并且|以及|和|也要|不想|认为|觉得|建议|说明|其实|虽然|发现|因为|不应该|会不会",
      ) {
      return ""
    }
    if !topics.contains(topic) {
      topics.push(topic)
    }
  }
  if topics.length() == 1 {
    topics[0]
  } else {
    ""
  }
}

///|
fn context_question(t : String) -> Bool {
  let s = t.trim(chars=" ？?！!。").to_owned()
  if rx(
      s, "^(?:那|所以)?(?:它|你|这个工具)(?:不知道|不会|不懂)(?:把)?(?:我这句话|我的要求|我的话|这条消息)(?:和|与)上下文(?:结合起来|结合|一起)(?:整理|记录|理解|分析)(?:吗|么)$",
    ) {
    return true
  }
  rx(
    s, "^(?:那|所以|现在|它|你们|你|这个工具|智能模式|普通模式|自动|在|做|记录待办|整理待办|提取待办|记录|整理|提取|判断|审核|勾选|打勾|的时候|时|会|就|也|都|是|还|难道|真的|完全|没有|没|不|能|不能|知道|怎么|为啥|为什么|只|要|用|把|我这句话|和|结合|结合起来|去|的|[，, ])*(?:看|考虑|结合|参考|读取|联系|理解|用)(?:你说的话|你说的|你的回复|前面的话|之前的回复|上一条回复|上文|上下文|对话内容|聊天记录)(?:来记录|一起记录|结合起来记录|一起看|来判断|吗|呢|呀|啊|么)*$",
  ) &&
  !rx(s, "请|帮我|能不能让|改成|希望|增加|改为|应该")
}

///|
/// Narrow a just-created fault only if the two scopes are known in this chat.
/// A success report from the user never checks a task off.
fn scope_change(input : Json) -> String {
  let last = str(input, "recent")
  let text = str(input, "text").trim(chars=" ！!。啊呀").to_owned()
  let cue = captures(
    text, "^(一键|批量|单条|单个)(催办|提醒|导出|导入|删除|勾选)?(?:的)?(?:倒是|其实|本来|已经|一直|还是)(?:可以|没问题|正常|能用|好用)(?:的|了)?$",
  )
  if cue.length() == 0 || last == "" {
    return ""
  }
  let fault = captures(
    last, "^(修复|解决|排查)(一键|批量|单条|单个)(催办|提醒|导出|导入|删除|勾选)(.{2,44})$",
  )
  if fault.length() == 0 ||
    cue[1] != fault[2] ||
    (cue[2] != "" && cue[2] != fault[3]) ||
    rx(fault[4], "单条|单个|批量|一键|和|以及|同时") {
    return ""
  }
  let scopes = strings(input, "scopes")
  let alternatives = (if rx(cue[1], "一键|批量") {
    ["单条", "单个"]
  } else {
    ["一键", "批量"]
  }).filter(fn(s) { scopes.any(fn(title) { title.contains(s + fault[3]) }) })
  if alternatives.length() != 1 {
    return ""
  }
  let target = alternatives[0] + fault[3]
  let renamed = fault[1] + target + fault[4]
  if scopes.contains(renamed) {
    ""
  } else {
    renamed
  }
}
