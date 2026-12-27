///|
/// Screen a complete sentence before matching clauses. A qualification such as
/// “waiting for confirmation” can invalidate the preceding affirmative clause.
fn pending_line(s : String) -> Bool {
  rx(
    s, "尚未|还未|还没|没能|没有|没做|没改|没完成|待确认|待你确认|等你|等待|待批准|待授权|待验证|待测试|尚需|还需|未(?:能|做|好|完|改|验证|通过|生效|启用|实现|安装|测试|解决|更新|上线|修复|发布)|暂不|未交付|仅完成|只完成|部分完成|完成了部分|只做|只改|进行中|准备|打算|将会|我会|我将|计划|预计|失败|回滚|撤销|无法|不代表|不算|假如|如果|示例|举例|比如|同意|批准|授权|建议|声称|误以为|不是|并非|不支持|还在|暂时|可能|尚不|没通过|不生效|不成功|待处理|没有通过|下一步|部分成果|[?？]|吗(?=[\\s。！!～~，,]|$)",
  )
}

///|
fn action_name(s : String) -> String {
  for
    (key, pattern) in [
      ("test", "测试|验证|检查|核对"),
      ("remove", "删除|删掉|去掉|移除|去除|删去"),
      ("add", "新增|添加|加上|增加|加入|补上|加了|加好|补齐"),
      ("fix", "修复|修好|解决|修正"),
      (
        "edit", "更改|修改|调整|改好|改了|更新|改动|改为|改成|换成",
      ),
    ] {
    if rx(s, pattern) {
      return key
    }
  }
  ""
}

///|
fn subject_key(s : String) -> String {
  let mut key = flat_key(s)
  for
    (pattern, value) in [
      ("自定义判断规则|判断规则设置|规则编辑", "判断规则"),
      ("对话框|弹窗|窗口|面板|界面|页面", "界面"),
      ("提示文案|说明文字|说明文案|说明文本", "说明"),
      ("按键", "按钮"),
      ("手机端|移动端", "手机"),
      ("搜寻|查找", "搜索"),
      (
        "^我(?:已|把|将)|已完成|已经|已|完成了|好了|了$|的|里面|里的|把|将",
        "",
      ),
      (
        "^(?:请|帮我|我|给|把|将)+|测试|验证|检查|核对|删除|删掉|去掉|移除|去除|删去|新增|添加|加上|增加|加入|补上|加了|加好|补齐|修复|修好|解决|修正|更改|修改|调整|改好|改了|更新|改动|改为|改成|换成|完成|了$",
        "",
      ),
    ] {
    key = sub(key, pattern, value)
  }
  key
}

///|
fn same_operation(title : String, line : String) -> Bool {
  let verb = action_name(line)
  if verb == "" || action_name(title) != verb {
    return false
  }
  let object = subject_key(title)
  let result = subject_key(line)
  if object.length() < 2 {
    return false
  }
  if object == result {
    return true
  }
  verb == "edit" &&
  object.length() >= 5 &&
  object.has_suffix("界面") &&
  result.has_prefix(object) &&
  rx(
    result.replace(old=object, new=""),
    "^(?:里|中|上)?(?:说明|文案|文字|布局|样式)$",
  )
}

///|
fn style_key(s : String) -> String {
  let mut key = flat_key(s)
  for
    (pattern, value) in [
      (
        "右键标题的弹窗|标题右键菜单|右键标题菜单", "标题右键菜单",
      ),
      ("的二级菜单|二级菜单", "菜单"),
      ("已处理的弹窗|待办进度弹窗", "进度弹窗"),
      ("窗口|面板", "窗口"),
      ("管理窗口|管理弹窗", "管理"),
      ("圆角的弹窗|圆角弹窗", "圆角"),
      (
        "^(?:已经|已|我|把|将|完成|美化)+|已(?:经)?|换成|改为|改成|做成|完成了|改好了|美化|也|丑丑的|重新设计|了$",
        "",
      ),
    ] {
    key = sub(key, pattern, value)
  }
  key
}

///|
fn natural_equivalent(title : String, line : String) -> Bool {
  // "把 S 改成 X" is done by "已改用 X", "换成了 X", or "S 已经是 X (的)了".
  let swap = captures(
    title, "^(?:把(.{0,20}?))?(?:改成|换成|改为|换为|改用|换用)(.{2,24})$",
  )
  if swap.length() > 2 {
    let target = regex_escape(swap[2])
    if rx_exact(
        line,
        "(?:改成|换成|改为|换为|改用|换用)了?" + target,
      ) {
      return true
    }
    let subject = swap[1].trim().to_owned()
    if subject.length() >= 2 &&
      line.contains(subject) &&
      rx_exact(
        line,
        "(?:已经是|现在是|已是|变成了?|都是)" + target,
      ) {
      return true
    }
  }
  // "给 P 加一个 O" is done by "O 已经加上了" or "已经加好了 O".
  let add = captures(
    title, "^(?:给|在|为)?(.{0,12}?)(?:加上|添加|增加|加|补上)(?:一个|一些|个|上)?(.{2,20})$",
  )
  if add.length() > 2 {
    let object = regex_escape(add[2].trim().to_owned())
    if rx_exact(
        line,
        object +
        "(?:也|都)?(?:已经|已)?(?:加上了|加好了|添加好了|添加了|加了|补上了|做好了|上线了)|(?:已经|已)(?:加上|加好|添加|补上)(?:了)?" +
        object,
      ) {
      return true
    }
  }
  if title.has_prefix("排查") &&
    !rx(line, "定位|查明|原因|查到|排查") {
    return false
  }
  if rx(title, "美化|丑丑|难看") &&
    !rx(line, "美化|圆角|配色|样式|重新设计|图标|鼠尾草") {
    return false
  }
  if rx(line, "测试|检查|验证") && !rx(title, "测试|检查|验证") {
    return false
  }
  let name = style_key(title)
  name.length() >= 4 && style_key(line).contains(name)
}

///|
fn mark_unique(
  rows : Array[Row],
  proof : String,
  select : (String) -> Bool,
  manual~ : Bool = false,
) -> Bool {
  let hits = rows.filter(fn(r) {
    r.task.state == "待办" &&
    !r.held &&
    (!r.manual || manual) &&
    select(r.task.title)
  })
  if hits.length() != 1 {
    return false
  }
  hits[0].task.state = "完成"
  hits[0].task.proof = proof
  true
}

///|
/// Like mark_unique, for work named explicitly (codes, quoted items): every
/// task the sentence names is finished, however many.
fn mark_named(
  rows : Array[Row],
  proof : String,
  select : (String) -> Bool,
  manual~ : Bool = false,
) -> Unit {
  for r in rows {
    if r.task.state == "待办" &&
      !r.held &&
      (!r.manual || manual) &&
      select(r.task.title) {
      r.task.state = "完成"
      r.task.proof = proof
    }
  }
}

///|
/// A list needs an explicit summary and evidence for each part of a compound
/// task. Evidence cannot be reused for an unrelated task sharing a keyword.
fn grouped_results(rows : Array[Row], text : String) -> Unit {
  let mut summary = ""
  let proof : Map[String, String] = Map([])
  for raw in text.split("\n") {
    let line = raw.trim().to_owned()
    if rx(
        done_words(line),
        "^(?:我|已经|已|功能|两版|两个版本|都|全部|本次|这次|已全部|两版都|已成功|现在|都已)*(?:做好啦|做好了|完成了|改好了|已完成|完成|启用|上线|安装|已启用|已更新|已安装|已上线)(?:[，,].{0,18}已(?:启用|安装|上线|更新))?[！!:： ]*$",
      ) {
      summary = line
      continue
    }
    if summary == "" {
      continue
    }
    let key = ui_key(line)
    if key != "" {
      proof[key] = line
    }
    let m = captures(
      line, "^(?:[-*•]\\s*)?((?:按|根据).{1,8}?)(分组|分类|筛选|排序)[、和](分组|分类|筛选|排序)$",
    )
    if m.length() > 0 {
      for i in [2, 3] {
        proof[ui_key(m[1] + m[i])] = line
      }
    }
  }
  if proof.is_empty() {
    return
  }
  let pending = rows.filter(fn(r) { r.task.state == "待办" })
  let keys = pending.map(fn(r) {
    let parts = ui_parts(r.task.title)
    if parts.is_empty() {
      [ui_key(r.task.title)]
    } else {
      parts.map(ui_key)
    }
  })
  for i, r in pending {
    if r.manual || r.held {
      continue
    }
    let evidence : Array[String] = [summary]
    if keys[i].every(fn(k) {
        k != "" &&
        proof.contains(k) &&
        keys.filter(fn(group) { group.contains(k) }).length() == 1
      }) {
      for k in keys[i] {
        if !evidence.contains(proof[k]) {
          evidence.push(proof[k])
        }
      }
      r.task.state = "完成"
      r.task.proof = evidence.join("\n")
    }
  }
}

///|
/// 「修好了，导出按钮的问题解决了」: after a bare 「修好了，」 the clause that
/// names the task decides, when it makes its own claim.
fn named_clause(s : String) -> String {
  let lead = captures(
    s, "^(?:都|全部)?(?:修好了|做好了|改好了|搞定了|弄好了|好了|完成了)[，,]\\s*(.+)$",
  )
  if lead.length() > 1 && rx(lead[1], "已|了|通过") {
    lead[1]
  } else {
    s
  }
}

///|
/// Everyday ways of saying a task is finished, read as the forms the rules
/// below know: 「做完了」「弄好了」「搞定了」 as 「做好了」, 「改完了」 as
/// 「改好了」, 「加完了」 as 「加好了」, and a 「也」 between the subject and
/// the verb dropped (「标题也改成蓝色了」). 「啦」 reads as 「了」, 「全部做好了」
/// and 「已做好」 as 「做好了」, and 「我把 X 做好了」 as 「X 做好了」. Negations
/// and questions keep the words that rule them out (没, 吗).
fn done_words(s : String) -> String {
  let s = sub(s, "(?<=[\\p{Script=Han}A-Za-z0-9])也(?!许)", "")
  let s = sub(
    s, "(做好|做完|改好|加好|弄好|弄完|搞定|写好|写完|修好|改完|加完|处理好|处理完|换好|删好|装好|调好)啦",
    "$1了",
  )
  let s = sub(
    s, "(^|[，,。；;：:\\s])(?:我们|我)?(已经|已|都)?把(.{1,30}?)(做|改|加|弄|搞|写|修|处理|换|删|补|调|移|放|装|统一|去掉|添加|增加)",
    "$1$3$2$4",
  )
  let s = sub(s, "(?:已经|已)做好(?!了)", "做好了")
  let s = sub(s, "(?:全部|都)(?=做好了)", "")
  let s = named_clause(s)
  // 「标题改成蓝色了」 reports a change made, unless the sentence plans it.
  let s = if rx(s, "要|会|将|准备|打算|想|应该|可以|得|没|未") {
    s
  } else {
    sub(
      s, "(?<!已|已经)(改成|换成|改为|换为|变成)([^，,。；;！!？?]{1,24})了(?=$|[，,。；;！!\\s])",
      "已$1$2",
    )
  }
  let s = sub(
    s, "(?:全部|都)?(?:做完|弄完|弄好|搞定|写完|写好|处理完)了",
    "做好了",
  )
  let s = sub(s, "(?:全部|都)?改完了", "改好了")
  sub(s, "(?:全部|都)?加完了", "加好了")
}

///|
/// An investigation (排查、查明…原因) is finished when the reply states the
/// cause: 「找到原因了：……」, 「原因是……」, or 「找到原因了。」 followed by the
/// explanation. A bare 「找到原因了」, a guess (可能、也许) or a plan does not
/// count, and a repair task is never finished this way. Returns the proof.
fn cause_stated(text : String) -> String {
  let lines = text
    .split("\n")
    .map(fn(l) { l.trim().to_owned().replace_all(old="**", new="") })
    .filter(fn(l) { l != "" })
    .collect()
  let sentences : Array[String] = []
  let mut fenced = false
  for line in lines {
    if line.has_prefix("\u0060\u0060\u0060") || line.has_prefix("~~~") {
      fenced = !fenced
      continue
    }
    if fenced || line.has_prefix(">") {
      continue
    }
    for piece in divide(line, "(?<=[。！!；;？?])") {
      let p = piece.trim().to_owned()
      // Examples and suppositions state no cause.
      if p != "" && !rx(p, "比如|例如|举例|示例|假如|如果|假设") {
        sentences.push(p)
      }
    }
  }
  let unsure = "还没|没有找到|没找到|未找到|不清楚|不确定|可能|也许|大概|似乎|好像|应该是|估计|猜|疑似|怀疑|吗(?=[\\s。！!，,]|$)|[?？]"
  // An explanation that commits to what happened: no guess and no plan.
  let explains = fn(t : String) {
    han_count(t) >= 6 &&
    !rx(t, unsure) &&
    !rx(
      t, "准备|打算|将会|我会|下一步|计划|还在查|没查到|查不到",
    )
  }
  for i, s in sentences {
    // 「为什么又没记」 as a heading or a sentence, answered right after it.
    if rx(s, "为什么|为啥|怎么会") &&
      !rx(
        s, "吗|么(?=[？?]|$)|可能|也许|要不要|要我|需要我|查查|查一下|看看",
      ) &&
      i + 1 < sentences.length() {
      let next = sub(
        sentences[i + 1],
        "^(?:[-*•]\\s*|\\d{1,2}[.、)）]\\s*)",
        "",
      )
      if explains(next) {
        return s + " " + next
      }
    }
    if rx(s, unsure) {
      continue
    }
    // 「没记上是因为单字母代号被漏掉了」: a cause given with 因为 / 由于 that
    // names something going wrong.
    let because = captures(s, "(?:是因为|因为|由于)(.+)$")
    if because.length() > 1 &&
      han_count(because[1]) >= 6 &&
      explains(s) &&
      rx(
        because[1],
        "没|漏|错|不|无法|失败|问题|缺|少|只(?:认|看|有|要)|太",
      ) {
      return s
    }
    let m = captures(
      s, "(?:找到|查明|查清|查到|定位到)(?:了)?(?:原因|根源|问题所在)了?[：:，,。]?\\s*(.*)$|(?:原因|根源)(?:找到|查明|查清)了[：:，,。]?\\s*(.*)$|(?:原因是|原因在于|是因为|问题出在|根源是|根源在于)(.+)$",
    )
    if m.length() == 0 {
      continue
    }
    let rest = (m[1] + m[2] + m[3]).trim(chars=" 。！!").to_owned()
    if han_count(rest) >= 6 {
      return s
    }
    if i + 1 < sentences.length() {
      let next = sentences[i + 1]
      if han_count(next) >= 6 && !pending_line(next) && !rx(next, unsure) {
        return s + " " + next
      }
    }
  }
  ""
}

///|
fn han_count(s : String) -> Int32 {
  s.to_array().filter(fn(c) { c >= '\u4e00' && c <= '\u9fa5' }).length()
}

///|
fn investigation(title : String) -> Bool {
  rx(
    title, "^(?:排查|查明|查清|查一下|查查|查找|找出|分析|调查)|原因|为什么|为啥",
  ) &&
  !rx(title, "^(?:修复|修正|修好|修改|解决|修)")
}

///|
/// The open investigation a stated cause belongs to: the one the reply names,
/// or the only one open. None when that is unclear.
fn diagnosed(rows : Array[Row], proof : String) -> Row? {
  let probes = rows.filter(fn(r) {
    r.task.state == "待办" &&
    !r.held &&
    !r.manual &&
    investigation(r.task.title)
  })
  let named = probes.filter(fn(r) {
    let what = flat_key(
      sub(
        r.task.title,
        "^(?:排查|查明|查清|查一下|查查|查找|找出|分析|调查)",
        "",
      ),
    )
    what.length() >= 2 && flat_key(proof).contains(what)
  })
  if named.length() == 1 {
    Some(named[0])
  } else if probes.length() == 1 {
    Some(probes[0])
  } else {
    None
  }
}

///|
/// A 「别 / 不要」 task (「问话和通过都别记」「不要再自动关闭窗口」) is done when
/// the reply says the thing no longer happens: 「现在问话和通过都不记了」,
/// 「窗口不会自动关闭了」. Plans, questions and 「还会……」 do not count.
fn stops_doing(title : String, line : String) -> Bool {
  if !(prohibition(title) is Some(("change", _, _))) ||
    pending_line(line) ||
    !rx(line, "不会|不再|不|没有|没") ||
    !rx(line, "了|已|现在|已经|不再") {
    return false
  }
  let wanted = sub(title, "[别不要准许再都也了的又\\s]", "")
  let said = sub(
    line, "不会|不再|没有|[不会再都也了现在已经的没有又\\s。！!，,]",
    "",
  )
  let chars = wanted.to_array()
  chars.length() >= 2 &&
  chars.all(fn(c) { said.contains_char(c) }) &&
  said.length() <= wanted.length() + 10
}

///|
/// 「我的网页不要出现任何红色按钮」 is done when the reply names the thing and
/// says it is gone or will not appear: 「现在网页里没有红色按钮了」「以后不会再
/// 出现红色按钮」. A bare 「好的」 or 「还有两个红色按钮」 is not.
fn absence_done(title : String, line : String) -> Bool {
  let m = captures(
    title, "(?:别|不要|不准|不许)(?:再)?(?:出现|显示|弹出|有|看到)(?:任何|所有|一个)?(.{1,20}?)(?:了)?$",
  )
  if m.length() < 2 {
    return false
  }
  let x = flat_key(m[1])
  x.length() >= 2 &&
  flat_key(line).contains(x) &&
  rx(
    line, "没有|不会再|不再|不会出现|都改|都去|都删|都换|已经去掉|已经删|已经改|一个都没|全部(?:去|删|改|换)|全都(?:去|删|改|换)",
  ) &&
  !rx(
    line, "还没|尚未|还未|还有|仍然有|依然有|还剩|还在|等你|待确认|如果|假如|比如|例如|[?？]|吗(?:[。！!]|$)|打算|准备|计划|下一步",
  )
}

///|
/// The words that say what a coded task is about: its description without
/// punctuation, 的 / 了 and the like, and the action words (改成, 加上 …).
/// 「首页的按钮改成蓝色」 → 「首页按钮蓝色」.
fn label_keys(label : String) -> String {
  let t = sub(label, "…$", "")
  let t = sub(
    t, "改成|改为|换成|变成|调成|设成|设置成|修改|加上|添加|增加|删掉|删除|去掉|修复|不当|当成",
    "",
  )
  let t = sub(t, "[^\\p{Script=Han}A-Za-z0-9]", "")
  sub(
    t, "[的了是在把将和与及或也都就还会要个一这那些着过吗呢吧啊被让给]",
    "",
  )
}

///|
/// 「K1：首页的按钮改成蓝色」 is done by a sentence that names no code but has
/// most of what it is about and says it is done: 「首页按钮现在是蓝的了」.
/// Only one open task may fit (mark_unique); 「按钮都改成蓝色了」 fits neither
/// K1 nor K2 well enough and ticks nothing.
fn label_done(title : String, line : String) -> Bool {
  let m = captures(title, "^[A-Z][0-9]{0,2}：(.+)$")
  if m.length() < 2 ||
    rx(line, "(?<![A-Za-z0-9])[A-Z][0-9]{0,2}(?![A-Za-z0-9])") ||
    !rx(
      line, "做好了|改好了|修好了|完成了|弄好了|加好了|搞定了|好了|已经|不再|不会再|现在.{0,24}了|了[。！!～~]*$",
    ) ||
    rx(
      line, "还没|尚未|还未|没做|没改|一半|部分|等你|待确认|如果|假如|比如|例如|打算|准备|计划|下一步|明白|知道|收到|了解|需要|应该|要改|要换|会改|会换|得改|[?？]|吗(?:[。！!]|$)",
    ) {
    return false
  }
  let keys = label_keys(m[1]).to_array()
  if keys.length() < 3 {
    return false
  }
  let said = flat_key(line)
  let hit = keys.filter(fn(c) { said.contains_char(c) }).length()
  hit >= 3 && hit * 4 >= keys.length() * 3
}

///|
/// 「撤回对 a.txt 的修改」 is done when the reply says the file was put back or
/// never changed; 「恢复 a.txt」 when it says the file is back.
fn revert_done(title : String, line : String) -> Bool {
  let undo = captures(title, "^撤回对 (.+) 的修改$")
  let back = captures(title, "^恢复 (.+)$")
  let name = if undo.length() > 1 {
    undo[1]
  } else if back.length() > 1 {
    back[1]
  } else {
    return false
  }
  let low = line.to_lower()
  let base = sub(name.to_lower(), "\\.[a-z][a-z0-9]{0,7}$", "")
  (
    low.contains(name.to_lower()) ||
    (base.length() >= 3 && low.contains(base)) ||
    rx(line, "那个文件|这个文件")
  ) &&
  rx(
    line,
    if undo.length() > 1 {
      "撤回|改回|恢复|还原|回滚|退回|撤销|复原|没改过|没有改过|没动过|没有动过|没碰过|没有修改过|原样"
    } else {
      "恢复|还原|找回|放回|复原|回来了"
    },
  ) &&
  !rx(
    line, "还没|尚未|还未|等你|待确认|如果|假如|比如|例如|[?？]|吗(?:[。！!]|$)|打算|准备|计划|下一步|我会|我将|要不要",
  )
}

///|
/// 「把字放大」「精简网页解释文字」 are done when a sentence says the thing
/// changed that way: 「字放大了」「网页解释文字精简了」, or with the topic
/// named elsewhere in the reply, 「解释文字去掉了」. Close words count
/// (调大 for 放大, 删减 for 精简).
fn changed_as_asked(title : String, line : String, reply : String) -> Bool {
  let family = [
    ("放大", "放大|调大|变大|加大|改大"),
    ("缩小", "缩小|调小|变小|减小|改小"),
    ("缩短", "缩短|变短|删短"),
    ("精简", "精简|删减|简化|减少|去掉|删掉|删去"),
    ("简化", "简化|精简|删减"),
    ("加粗", "加粗"),
    ("居中", "居中"),
    ("隐藏", "隐藏|藏起来"),
  ]
  let verbs = "放大|缩小|缩短|精简|简化|加粗|居中|隐藏"
  let ba = captures(
    title,
    "^把(.{1,20}?)(" + verbs + ")(?:一点|一些|些)?$",
  )
  let lead = captures(title, "^(" + verbs + ")(.{1,20})$")
  let (obj, verb) = if ba.length() > 2 {
    (ba[1], ba[2])
  } else if lead.length() > 2 {
    (lead[2], lead[1])
  } else {
    return false
  }
  let mut words = verb
  for f in family {
    if f.0 == verb {
      words = f.1
    }
  }
  let head = head_noun(obj)
  let rest = if head != obj && obj.has_prefix(head) {
    obj[head.length():].to_owned()
  } else {
    ""
  }
  let named = line.contains(obj) ||
    (rest.length() >= 2 && line.contains(rest) && reply.contains(head))
  named &&
  rx(
    line,
    "(?:已经|已)(?:" + words + ")|(?:" + words + ")(?:了|好了|完了)",
  )
}

///|
fn apply_evidence(rows : Array[Row], usable : String, input : Json) -> Unit {
  let custom = flag(input, "custom")
  let manual = flag(input, "desktop")
  let words = strings(input, "completionWords")
  if !custom {
    grouped_results(rows, usable)
  }
  let pairs : Array[(String, String)] = []
  for raw in usable.split("\n") {
    let line = raw.trim().to_owned().replace_all(old="**", new="")
    pairs.push((line, line))
    for part in joint_parts(line) {
      pairs.push((part, line))
    }
  }
  for pair in pairs {
    let (s, said) = pair
    if s == "" {
      continue
    }
    if custom {
      for w in words {
        if w != "" && s.to_lower().has_prefix(w.to_lower()) && !pending_line(s) {
          let rest = flat_key(s.to_lower().replace(old=w.to_lower(), new=""))
          if rest != "" {
            ignore(mark_unique(rows, s, fn(t) { flat_key(t) == rest }))
          }
          break
        }
      }
      continue
    }
    let exact = captures(s, "^(?:[-*]\\s+)?已完成[：:]\\s*(.+?)\\s*$")
    if exact.length() > 0 &&
      mark_unique(rows, s, fn(t) { t == exact[1] }, manual~) {
      continue
    }
    // Matching reads everyday wording; the proof keeps the AI's own words.
    let proof = said
    let s = done_words(s)
    if mark_unique(rows, proof, fn(t) {
        stops_doing(t, s) ||
        absence_done(t, proof) ||
        revert_done(t, proof) ||
        label_done(t, proof)
      }) {
      continue
    }
    // 「K1、K2 做好了：……」 names its work before the colon.
    mark_named(rows, proof, fn(t) { reference_head(t, s) }, manual~)
    // Checks and repairs carry their own words (没有问题、没反应), so they
    // are read before the general negation screen.
    ignore(
      mark_unique(rows, proof, fn(t) {
        check_passed(t, s) ||
        repair_settled(t, s) ||
        result_described(t, s) ||
        check_answered(t, s)
      }),
    )
    if s.length() > 220 ||
      pending_line(s) ||
      rx(
        s, "没|未|不能|不要|不算|不再|仅供|示例|建议|拟定|要做|以后|假设|不打算|^(请|需要|先|要|可能|记得|可以|待)",
      ) {
      continue
    }
    if !rx(
        s, "已|了|通过|\\[x\\]|done|查明|查到|原因是|找到|修好|已定位",
      ) {
      continue
    }
    let color = captures(
      s, "^(?:[\\u4e00-\\u9fa5]{1,6}版和[\\u4e00-\\u9fa5]{1,6}版|两版|两个版本|主题色|配色|主题|界面)(?:都)?(?:已经|已)?(?:用上了|换成了|改成了|改为|换为)(?:低饱和(?:度)?的)?([\\u4e00-\\u9fa5]{1,8}[红橙黄绿青蓝紫灰黑白粉棕色])$",
    )
    if color.length() > 0 {
      ignore(
        mark_unique(
          rows,
          proof,
          fn(t) { flat_key(t) == "改成" + color[1] },
          manual~,
        ),
      )
      continue
    }
    if mark_unique(rows, proof, fn(t) { changed_as_asked(t, s, usable) }) {
      continue
    }
    if plain_report(s) {
      for clause in divide(s, "[，,：:；;。！!]") {
        // A part cut from 「A、B 都做好了」 is read strictly.
        ignore(
          mark_unique(rows, proof, fn(t) {
            verb_finished(t, clause, loose=s == said)
          }),
        )
      }
      mark_named(rows, proof, fn(t) { reference_done(t, s) }, manual~)
      ignore(
        mark_unique(rows, proof, fn(t) { beautified(t, s) || added_like(t, s) }),
      )
    }
    let parts = divide(s, "[，,]|并且|同时|以及|、|和")
    for part in parts {
      if !rx(part, "已|了|通过") &&
        !rx(s, "^(?:我)?(?:已完成|已经完成)[：:]") {
        continue
      }
      if rx(
          s, "已|完成|做好了|改好了|调整了|更新了|移除了|删掉了|修好了|添加了|新增了|修复了|测试通过|检查通过|加好了",
        ) {
        ignore(mark_unique(rows, proof, fn(t) { same_operation(t, part) }))
      }
    }
    if rx(
        s, "已经|已(?:完成|改|换|启用|解决|安装|隐藏|修|加|通过|验证|上线|更新|移除|美化|统一)|改好啦|换成了|改成了|改用了|换用了|改为了|加上了|加好了|现在是.{1,24}了|已重新设计|查明|查到|原因是|已定位",
      ) &&
      !s.has_prefix("已完成：") &&
      mark_unique(rows, proof, fn(t) { natural_equivalent(t, s) }) {
      continue
    }
    let m = captures(
      s, "^(?:[-*]\\s*)?(?:我)?(?:已经|已)?(?:完成了?|办妥|做好了?|处理好|已处理|加上了?|添加了?|修复了?|补上了?|检查了|测试了|\\[x\\]|done)[:：\\s]*(.+?)\\s*$|^(.+?)(?:已经|已)?(?:做好了|完成了|已完成|已加上|加好了|已添加|已修复|已补上|已通过|已检查|已处理|测试通过|检查通过|已更新|已实现|修好了|改好了)$",
    )
    if m.length() > 0 {
      let target = m[1] + m[2]
      if mark_unique(rows, proof, fn(t) { flat_key(t) == flat_key(target) }) {
        continue
      }
      let obj = object_key(target)
      if obj.length() >= 2 {
        ignore(
          mark_unique(rows, proof, fn(t) {
            object_key(t) == obj &&
            rx(t, "^(检查|测试|验证)") == rx(s, "检查|测试|验证") &&
            (
              action_name(s) == "" ||
              action_name(t) == "" ||
              action_name(t) == action_name(s)
            )
          }),
        )
      }
    }
  }
  if !custom {
    // The whole reply is read for the cause: a cause often quotes the
    // person (「你说的……」) or says what did not happen.
    let proof = match cause_stated(usable) {
      "" => cause_stated(str(input, "text"))
      p => p
    }
    if proof != "" {
      match diagnosed(rows, proof) {
        Some(r) => {
          r.task.state = "完成"
          r.task.proof = proof
        }
        None => ()
      }
    }
  }
}

///|
/// Keep section boundaries from the original reply. The affirmative-only
/// view drops headings such as "pending", which must end a completed list.
fn listed_results(rows : Array[Row], text : String) -> Unit {
  if rows.is_empty() || text.length() > 48000 {
    return
  }
  let mut heading = ""
  let mut fenced = false
  let mut example = false
  let mut reserved = false
  let blocked : Array[String] = []
  let entries : Array[(String, String, String)] = []
  for raw in text.split("\n") {
    let original = raw.trim().to_owned()
    if original.has_prefix("\u0060\u0060\u0060") || original.has_prefix("~~~") {
      fenced = !fenced
      heading = ""
      continue
    }
    if fenced || original == "" {
      continue
    }
    let line = sub(original, "^#{1,6}\\s*|\\*\\*", "")
    if rx(
        line, "^(?:例如|示例|比如|举例|回复样例|假设|引用|模板)",
      ) {
      example = true
    }
    if example || line.has_prefix(">") {
      heading = ""
      continue
    }
    if rx(
        line, "^(?:本次|这次|我)?(?:已完成|已经完成|已完成了|已做好|已完成以下|已完成了以下)(?:的|以下)?(?:改动|工作|任务|事项|功能|几项)?[：:！!。 ]*$",
      ) {
      heading = original
      reserved = false
      continue
    }
    let part = captures(line, "^(?:[-*•]|[0-9]{1,3}[.、)）])\\s*(.+)$")
    if part.length() == 0 {
      heading = ""
      reserved = rx(
        line, "^(?:待|剩余|尚未|还没|未完成|下一步|计划|需要|暂缓|取消)",
      )
    }
    let body = if part.length() > 0 { part[1] } else { line }
    let content = body.trim(chars=" 。！!").to_owned()
    let check = sub(
      content, "[「“]([^「」“”\\n]{0,18})下一步[」”]", "按钮",
    )
    if reserved ||
      pending_line(check) ||
      !valid_result(check) ||
      rx(
        check, "回退|更正|撤回|没做|未做|做不到|只做|未完成|还差|暂缓|暂未|没有|还不|已取消|\\[ \\]",
      ) {
      blocked.push(flat_key(content))
      continue
    }
    if content == "" || content.length() > 180 || entries.length() >= 100 {
      continue
    }
    if part.length() > 0 || rx(content, "[，,]") {
      entries.push((heading, content, original))
    }
  }
  for (header, body, line) in entries {
    let clause = divide(body, "[，,]")[0]
    let proof = if header == "" { line } else { header + "\n" + line }
    let hits = rows.filter(fn(r) {
      let title = r.task.title
      if r.manual || r.held || r.task.state != "待办" || title.length() < 2 {
        return false
      }
      let key = flat_key(title)
      if key.length() < 2 || blocked.any(fn(b) { b.contains(key) }) {
        return false
      }
      (header != "" && title == body) ||
      (rx(clause, "已|了") && receipt_names(title, clause))
    })
    if hits.length() == 1 {
      hits[0].task.state = "完成"
      hits[0].task.proof = proof
    }
  }
}

///|
/// A task that asks to check something (「检查一下手机布局」「测试导出」),
/// not an investigation into a cause.
fn check_task(title : String) -> Bool {
  rx(
    title, "^(?:请|帮我|再|顺便|麻烦|也)*(?:检查|测试|测一下|核对|验证|确认|查看)",
  ) &&
  !investigation(title)
}

///|
/// What a check task checks, flattened, without 的: 「检查一下手机布局有没有
/// 错位」 → 「手机布局」.
fn check_object(title : String) -> String {
  let s = sub(
    title, "^(?:请|帮我|再|顺便|麻烦|也)*(?:检查|测试|测|核对|验证|确认|查看)(?:一下|一遍|下)?",
    "",
  )
  let s = sub(
    s, "(?:有没有|是不是|是否|会不会)(?:问题|错位|正常|一致|报错|异常|bug|遗漏|重叠)?$|(?:对不对|正不正常|好不好)$",
    "",
  )
  sub(flat_key(s), "的", "")
}

///|
/// 「手机布局检查过了，没有问题」「导出测过了，一切正常」: a check task is
/// done when a sentence names what it checks, says the check was made and
/// gives the result. A problem found, a check not made, a guess or a plan
/// does not count.
fn check_passed(title : String, line : String) -> Bool {
  if !check_task(title) {
    return false
  }
  let object = check_object(title)
  if object.length() < 2 || !sub(flat_key(line), "的", "").contains(object) {
    return false
  }
  rx(
    line, "(?:检查|测试|测|核对|验证|确认|看|查|试|跑)(?:过了|完了|好了|了一下|了一遍|过|了)",
  ) &&
  rx(
    line, "没(?:有)?(?:什么|任何)?(?:问题|错位|异常|报错|错误|bug|毛病|遗漏|重叠|遮挡|变形)|没毛病|没错|正常|无误|都对|通过|一致",
  ) &&
  !rx(
    line, "还没|尚未|没(?:有)?(?:检查|测试|测|核对|验证|确认|看|查|试|跑)|未(?:检查|测试|核对|验证|确认)|(?<!没)有(?:一|两|几|些|点)?(?:处|个|点)?(?:问题|错位|异常|报错|错误|bug|毛病|遗漏|重叠|遮挡)|不正常|不通过|没通过|未通过|失败|但|不过|只是|吗|[？?]|可能|应该|好像|似乎|大概|估计|准备|打算|我会|将会|稍后|接下来",
  )
}

///|
/// The problem a repair task names, split into the thing and what is wrong
/// with it: 「修复手机上登录按钮被挡住的问题」 → (「登录按钮」, 「挡住」). A place
/// at the start (手机上、页面里) is left out. With no word that marks what is
/// wrong, the whole problem is the thing and nothing more is needed.
fn repair_parts(title : String) -> (String, String)? {
  if !rx(
      title, "^(?:请|帮我|再|先|麻烦)*(?:修复|修好|修一下|修正|解决|修)",
    ) {
    return None
  }
  let p = sub(
    title, "^(?:请|帮我|再|先|麻烦)*(?:修复|修好|修一下|修正|解决|修)(?:一下|好)?",
    "",
  )
  let p = sub(p, "(?:的)?(?:问题|bug|毛病|故障)$", "")
  let p = sub(
    p, "^(?:在)?[\\p{Script=Han}A-Za-z]{1,4}?(?:上|里|端|中)(?=.{3,})", "",
  )
  let p = sub(flat_key(p), "了$", "")
  let m = captures(
    p, "^(.{2,}?)(被|没有|没|不能|不|无法|太|总是|一直|老是|又)(.+)$",
  )
  if m.length() > 3 {
    let thing = sub(m[1], "的$", "")
    let wrong = if m[2] == "被" { m[3] } else { m[2] + m[3] }
    if thing.length() >= 2 && wrong.length() >= 1 {
      return Some((thing, wrong))
    }
    return None
  }
  if p.length() >= 2 {
    Some((p, ""))
  } else {
    None
  }
}

///|
/// 「登录按钮被挡住的问题解决了」「修好了：登录按钮被挡住，是因为……」: a
/// repair task is done when a sentence says it was fixed (修好了、已修复、解决了)
/// and names the thing and what was wrong with it. The words of the problem
/// itself (没反应、不显示) do not count as a negation; anything else that
/// does, a question or a plan rules the sentence out.
fn repair_settled(title : String, line : String) -> Bool {
  let (thing, wrong) = match repair_parts(title) {
    Some(parts) => parts
    None => return false
  }
  let flat = sub(flat_key(line), "的", "")
  if !flat.contains(thing) || (wrong != "" && !flat.contains(wrong)) {
    return false
  }
  let rest = flat.replace(old=thing, new="")
  let rest = if wrong != "" { rest.replace(old=wrong, new="") } else { rest }
  rx(
    rest, "修好了|修好啦|已修复|修复了|已经修复|已解决|解决了|已经解决|修完了|修正了|已修正",
  ) &&
  !pending_line(rest) &&
  !rx(rest, "没|未|不能|不要|还是|仍然|依然|再次|又出现")
}

///|
/// 「页脚年份改好了」「v0.9.3 发布好了」「部署成功了」: in one clause, the verb
/// of a task followed by 好了 / 完了 / 成功了, with the whole thing the task is
/// about before it, finishes the task. Checks need their result, repairs the
/// problem named and investigations their cause, so they keep their own rules.
fn verb_finished(title : String, clause : String, loose~ : Bool = true) -> Bool {
  if check_task(title) ||
    investigation(title) ||
    repair_parts(title) is Some(_) ||
    prohibition(title) is Some(_) {
    return false
  }
  let m = captures(
    clause.trim().to_owned(),
    "^(.+?)(?:好|完|成功)了(?:啦|呀|哦)?$",
  )
  if m.length() < 2 {
    return false
  }
  let task = sub(
    sub(flat_key(title), "的", ""),
    "^(?:请|帮我|再|顺便|麻烦|也|还)+",
    "",
  )
  let said = sub(flat_key(m[1]), "的", "")
  let chars = said.to_array()
  for n in [1, 2] {
    if chars.length() <= n {
      continue
    }
    let verb = String::from_array(chars[chars.length() - n:].iter().collect())
    let thing = sub(
      sub(
        String::from_array(chars[:chars.length() - n].iter().collect()),
        "(?:也|都|全部|已经|已)+$",
        "",
      ),
      "^(?:我们|我|你|现在|这次|已经|已|把|将)+",
      "",
    )
    if !rx(verb, "^\\p{Script=Han}+$") || thing.length() < 2 {
      continue
    }
    // 「搜索框做好了」「标题弄好了」「说明文档搞定了」: a general verb after the
    // whole thing the task is about.
    if verb == "做" && !task.contains("做") {
      if task_things(title).contains(thing) ||
        (loose && generic_head(thing, task)) ||
        place_objects(
          task, "(?:加|改|删|换|写|补|放|修|调|填|插|挪|移|画)",
        ).any(fn(c) { same_object(thing, c) }) {
        return true
      }
      continue
    }
    // The thing the task is about: 把 X 改成 Y → X, 发布 X → X, X 改成 Y → X.
    let object = match
      captures(task, "^(?:把|将)(.+?)" + regex_escape(verb)) {
      [_, x] => x
      _ =>
        if task.has_prefix(verb) {
          sub(
            task[verb.length():].to_owned(),
            "^(?:一下|一个|个|上|好)+",
            "",
          )
        } else {
          match captures(task, "^(.+?)" + regex_escape(verb)) {
            [_, x] => x
            _ => ""
          }
        }
    }
    if object.length() >= 2 && thing == object {
      return true
    }
    if place_objects(task, regex_escape(verb)).any(fn(c) {
        same_object(thing, c)
      }) {
      return true
    }
    // 「演示视频做好了」 for 「做视频画面」: a general verb after a thing whose
    // last two characters, what it is, appear in the task. Only one open
    // task may name it, which mark_unique checks.
    if loose && verb == "做" && generic_head(thing, task) {
      return true
    }
  }
  false
}

///|
/// What a place-first task is about. 「在首页改一下标题」: 首页, 标题, 首页标题
/// (「首页的标题改好了」). 「参考别人的写法改一下首页」: 首页. [] for other
/// tasks. The verb is a pattern for the task's action.
fn place_objects(task : String, verb : String) -> Array[String] {
  if rx(task, "^(?:参考|按照|照着|仿照|对照|根据)") {
    // 「首页已经参考别人的写法改好了」 keeps the model in the middle.
    match
      captures(
        task,
        "^((?:参考|按照|照着|仿照|对照|根据).+?)" +
        verb +
        "(?:一下|一遍|下)?(.{2,})$",
      ) {
      [_, model, r] => [r, r + model]
      _ => []
    }
  } else if task.has_prefix("在") {
    match
      captures(
        task,
        "^在(.{1,12}?)(?:里面|上面|下面|后面|前面|旁边|底部|顶部|里|上|中|内)?" +
        verb +
        "(?:一下|一个|个|一张|张|一段|段|一行|行|一条|条|一句|句|一些|些|点|一遍|下)?(.*)$",
      ) {
      [_, p, r] => [p, r, p + r].filter(fn(c) { c.length() >= 2 })
      _ => []
    }
  } else {
    []
  }
}

///|
/// 「设置里说明」 names 设置说明.
fn same_object(thing : String, c : String) -> Bool {
  let t = sub(thing, "已经|已", "")
  t == c || sub(t, "里面|上面|里|上|中", "") == c
}

///|
fn generic_head(thing : String, task : String) -> Bool {
  let chars = thing.to_array()
  if chars.length() < 2 {
    return false
  }
  let head = String::from_array(chars[chars.length() - 2:].iter().collect())
  // 「副标题」「主按钮」 name another thing than 「标题」「按钮」.
  let lead = String::from_array(chars[:chars.length() - 2].iter().collect())
  !rx(lead, "^[副主子父大小新旧前后上下左右首尾总分内外]$") &&
  rx(head, "^\\p{Script=Han}{2}$") &&
  !rx(
    head, "这个|那个|东西|部分|全部|一下|所有|几个|事情|工作|任务|问题|内容",
  ) &&
  task.contains(head)
}

///|
/// A sentence that reports work as finished, not planned or guessed:
/// 「改好了就告诉你」「等下改好」「也许改好了」 do not count.
fn plain_report(line : String) -> Bool {
  !pending_line(line) &&
  !rx(
    line, "等下|等会|待会|一会|马上|稍后|回头|之后|以后|了(?:就|再|才|我再|后)|也许|或许|大概|可能|应该|好像|似乎|估计",
  )
}

///|
/// The place and the thing of 「给 P 加一个 O」: (P, O), flattened, without 的.
/// P is "" when the task names no place.
fn add_parts(title : String) -> (String, String)? {
  let m = captures(
    sub(flat_key(title), "的", ""),
    "^(?:.{1,24}?(?:时候|时|以后|之后))?(?:请|帮我|再|顺便|麻烦|也|还)*(?:(?:给|在|为)(.{1,12}?))?(?:加上|添加|增加|新增|加|补上)(?:一个|一些|一点|个|点|上)?(.{2,20})$",
  )
  if m.length() > 2 && m[2].length() >= 2 {
    Some((m[1], m[2]))
  } else {
    None
  }
}

///|
/// 「现在首页上方有一个搜索框」「首页多了一个搜索框」「现在首页有搜索框了」:
/// a sentence describing the result finishes 「给首页加一个搜索框」. The whole
/// thing must be named, and the place too when the task names one. A thing
/// still missing, asked about, expected or possible does not count.
fn result_described(title : String, line : String) -> Bool {
  let (place, thing) = match add_parts(title) {
    Some(parts) => parts
    None => return false
  }
  let flat = sub(flat_key(line), "的", "")
  flat.contains(thing) &&
  (place == "" || flat.contains(place)) &&
  rx(
    flat,
    "(?:有|多了|多出了?|出现了)(?:一个|一些|个)?" +
    regex_escape(thing),
  ) &&
  !pending_line(line) &&
  !rx(line, "没|还|会|将|要|能|可以|是否|应该|如果|吗|[？?]")
}

///|
/// What a task is about, for 「X 做好了」 with a general verb: 「给首页加一个
/// 搜索框」 → 搜索框, 「把标题改成蓝色」 → 标题, 「写说明文档」 → 说明文档
/// (a short verb before the rest), and the whole task.
fn task_things(title : String) -> Array[String] {
  let task = sub(
    sub(flat_key(title), "的", ""),
    "^(?:请|帮我|再|顺便|麻烦|也|还)+",
    "",
  )
  let out = [task]
  match add_parts(title) {
    Some((_, thing)) => out.push(thing)
    None => ()
  }
  match
    captures(
      task, "^(?:把|将)(.{2,20}?)(?:改|换|调|加|删|移|放|写|修|做|设|变|去掉|统一)",
    ) {
    [_, x] => out.push(x)
    _ => ()
  }
  // A verb of one to three characters before the rest: 写 / 导出 / 重新生成.
  let chars = task.to_array()
  for n in 1..<=3 {
    if chars.length() > n + 1 &&
      rx(String::from_array(chars[:n].iter().collect()), "^\\p{Script=Han}+$") {
      let rest = sub(
        String::from_array(chars[n:].iter().collect()),
        "^(?:一个|一份|一些|个)",
        "",
      )
      if rest.length() >= 2 {
        out.push(rest)
      }
    }
  }
  out
}

///|
/// A reply that only says the work is done: 「做好了。」「搞定了，你看看。」
/// 「加好了」. Returns the verb it names ("" for 做好了 / 完成了, which name
/// none), or None when the reply says anything else. 「好了」 alone may just
/// mean "OK" and is not such a reply.
fn bare_done(text : String) -> String? {
  let mut verb : String? = None
  for raw in divide(text, "[。！!；;\\n，,]") {
    let s = done_words(
      raw.trim(chars=" ～~").to_owned().replace_all(old="**", new=""),
    )
    if s == "" {
      continue
    }
    let m = captures(
      s, "^(?:我)?(?:都|全部)?(?:已经|已)?(?:(做好|做完|完成)|(改好|加好|修好|换好|删好|装好|调好))了(?:哦|呀)?$",
    )
    if m.length() > 2 {
      verb = Some(if m[2] != "" { m[2][:1].to_owned() } else { "" })
      continue
    }
    if rx(
        s, "^(?:你|您)?(?:可以)?(?:看看|看一下|试试|试一下|检查一下|确认一下|刷新看看|刷新一下)(?:效果|吧|哦)?$|^请(?:查看|检查|确认|试用|刷新)(?:一下)?(?:效果)?$",
      ) {
      continue
    }
    return None
  }
  verb
}

///|
/// A task recorded from a reference (「做 Y1 这两点」「按上面的改法修这个老问题」)
/// is done when a report names the same reference and says it is done:
/// 「Y1 做好了」「R、S1 都改好了」「老问题修好了」「两点都做好了」. Every code
/// must be named, so 「S1 做好了」 does not finish 「做 R、S1 这两处」.
fn reference_done(title : String, line : String) -> Bool {
  // 「K1：标题写清楚」 is done by 「K1 做好了」; 「修「X」」 by a sentence that
  // names X and says it is fixed. 「S1 到 S4 都做好了」 names S2 and S3 too.
  let line = expand_code_ranges(line)
  let coded = captures(title, "^([A-Z][0-9]{0,2})：")
  if coded.length() > 1 {
    return rx(line, "(?<![A-Za-z0-9])" + coded[1] + "(?![A-Za-z0-9])") &&
      rx(
        line, "做好了|改好了|修好了|加好了|完成了|已完成|已做完|已经(?:做|改|修|加)好",
      ) &&
      !rx(line, "一半|部分|还差|还剩|只(?:做|改|修)")
  }
  let quoted = captures(title, "^(?:修|改|做|加|删|弄|处理)「(.+)」$")
  if quoted.length() > 1 {
    return line.contains(quoted[1]) &&
      rx(
        line.replace(old=quoted[1], new=""),
        "修好了|改好了|做好了|解决了|已修复|已经修好|都好了|加好了",
      ) &&
      !rx(
        line.replace(old=quoted[1], new=""),
        "一半|部分|还差|还剩|没|未",
      )
  }
  let m = captures(
    title, "^(?:(?:照|按|依照|按照)着?.{0,8}?(?:修法|方案|改法|做法|办法|思路|步骤|计划))?(?:做|改|修|加|弄|处理)\\s*(.+)$",
  )
  if m.length() < 2 {
    // 「按 V1 把接入改成选项目就能用」 is done by 「V1 改好了」.
    let codes = referred_keys(title).filter(fn(k) { rx(k, "^[A-Z][0-9]{0,2}$") })
    return !codes.is_empty() &&
      codes.all(fn(k) { rx(line, "(?<![A-Za-z0-9])" + k + "(?![A-Za-z0-9])") }) &&
      rx(
        line, "做好了|改好了|修好了|加好了|完成了|已完成|已做完|已经(?:做|改|修|加)好",
      ) &&
      !rx(line, "一半|部分|还差|还剩|只(?:做|改|修)")
  }
  let keys = referred_keys(m[1])
  // 「这两处」 also names 「R、S1 这两处」 when the report counts them.
  let count = captures(
    m[1],
    "(?:这|那)([一二两三四五六七八九十几]+(?:处|点|项|条|件|个))$",
  )
  let named = (!keys.is_empty() && keys.all(fn(k) { line.contains(k) })) ||
    (count.length() > 1 && line.contains(count[1]))
  named &&
  rx(
    line, "做好了|改好了|修好了|加好了|完成了|已完成|已做完|已经(?:做|改|修|加)好",
  ) &&
  !rx(line, "一半|部分|还差|还剩|只(?:做|改|修)")
}

///|
/// 「都改好了：」 and then 「- **B1**：……」「- **B2**：……」: each code listed
/// under the report is done, with its own line as the proof. Read from the
/// reply as written, since the lines that only explain are screened out of
/// the evidence, and with them a 「还没改的：」 heading that ends the list.
fn mark_listed(rows : Array[Row], text : String, manual : Bool) -> Unit {
  let listed = done_list_codes(text)
  for x in listed {
    mark_named(
      rows,
      x.1,
      fn(t) { reference_done(t, x.0 + " 做好了") },
      manual~,
    )
  }
  if listed.length() > 1 {
    let joined = listed.map(fn(x) { x.0 }).join("、") + " 都做好了"
    mark_named(
      rows,
      listed.map(fn(x) { x.1 }).join("\n"),
      fn(t) { reference_done(t, joined) },
      manual~,
    )
  }
}

///|
/// The codes a report lists as done: after a line that says the work is done
/// (「都改好了：」「U2 和 U3 改好了」「**改好的**」), each item that starts with
/// a code (「- **B1**：……」), as (code, line). An item that says it is not done
/// (「还没做，等你确认」「改了一半」) is left out, and the list ends at the next
/// line that is not an item (「**还有一处新发现，还没改**：」).
fn done_list_codes(text : String) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  let mut on = false
  let mut fenced = false
  for l in text.split("\n") {
    let t = l.trim().to_owned().replace_all(old="**", new="")
    if t.has_prefix("\u0060\u0060\u0060") || t.has_prefix("~~~") {
      fenced = !fenced
      on = false
      continue
    }
    if t == "" || fenced {
      continue
    }
    if t.has_prefix(">") {
      on = false
      continue
    }
    if rx(t, "^(?:[-*•]|\\d{1,2}[.、)）])\\s") {
      let item = captures(
        t, "^(?:[-*•]|\\d{1,2}[.、)）])\\s*([A-Z][0-9]{0,2})(?![A-Za-z0-9])\\s*[：:]\\s*(.*)$",
      )
      if on &&
        item.length() > 2 &&
        !rx(
          item[2],
          "还没|尚未|没做|没改|没有改|等你|一半|部分|未|暂不|先不|待批|待确认|下一步|[？?]",
        ) &&
        !out.any(fn(x) { x.0 == item[1] }) {
        out.push((item[1], t))
      }
      continue
    }
    on = plain_report(t) &&
      rx(
        t, "^.{0,30}?(?:都|全部|全都)?(?:改好了|做好了|修好了|完成了|弄好了|搞定了|加好了)(?:[：:，,。！!]|$)|^(?:改好的|做好的|已完成的|完成的|修好的)[：:]?$",
      )
  }
  out
}

///|
/// 「Q 做好了：「按你说的改」现在也算同意。」: the head before the colon
/// reports the referenced work done on its own, whatever the explanation
/// after it says.
fn reference_head(title : String, line : String) -> Bool {
  let head = captures(line, "^([^：:，,。]{1,30})[：:]")
  head.length() > 1 && plain_report(head[1]) && reference_done(title, head[1])
}

///|
/// 「打字音和提示音都加好了」「A、B 和 C 都改好了」 report each thing:
/// 「打字音加好了」「提示音加好了」.
fn joint_parts(line : String) -> Array[String] {
  let m = captures(
    line, "^(?:[-*•]\\s*)?(.{2,60}?)(?:也)?(?:都|全|全都)((?:已经|已)?\\p{Script=Han}{0,3}(?:好了|完了|成功了|上了|过了).*)$",
  )
  if m.length() < 3 {
    return []
  }
  // With 、 in the list, 和 stays inside an item (「右键改来源和标题」).
  let separator = if m[1].contains("、") {
    "、"
  } else {
    "和|与|跟|以及"
  }
  let items : Array[String] = []
  for x in divide(m[1], separator) {
    let item = x.trim(chars=" ，,").to_owned()
    if item.length() >= 2 || rx(item, "^[A-Z][0-9]{0,2}$") {
      items.push(item)
    }
  }
  if items.length() < 2 {
    return []
  }
  items.map(fn(x) { x + m[2] })
}

///|
/// 「美化标题和字幕的字体」 is done when a sentence says the thing changed:
/// 「标题和字幕换成了得意黑」「字体改成了…」「按钮美化了」. The thing may be
/// named without what about it was complained of (的字体、的颜色).
fn beautified(title : String, line : String) -> Bool {
  if !title.has_prefix("美化") {
    return false
  }
  let thing = sub(title[2:].to_owned(), "的", "")
  let names = [
    thing,
    sub(thing, "(?:字体|颜色|样式|配色|图标|外观)$", ""),
    sub(thing, "^.*?(?=(?:字体|颜色|样式|配色|图标|外观)$)", ""),
  ]
  let flat = sub(flat_key(line), "的", "")
  names.any(fn(x) {
    x.length() >= 2 &&
    rx(
      flat,
      regex_escape(x) +
      ".{0,4}?(?:已经|已)?(?:换成了|改成了|换成|改成|换了|改了|美化了|重新设计了|调整了)",
    )
  })
}

///|
/// 「加小配乐」 is done by 「加了配乐」「配乐加好了」: what was added ends with
/// the same two characters as what was asked for. mark_unique keeps it to
/// the one task that fits.
fn added_like(title : String, line : String) -> Bool {
  let (_, wanted) = match add_parts(title) {
    Some(parts) => parts
    None => return false
  }
  let plain = sub(line, "的", "")
  let got = match
    captures(
      plain, "(?:加了|加上了|配上了|添加了)(?:一个|一些|一点|个|点)?([\\p{Script=Han}A-Za-z]{2,12}?)(?=[^\\p{Script=Han}A-Za-z]|$)",
    ) {
    [_, x] => x
    _ =>
      match
        captures(
          plain, "([\\p{Script=Han}A-Za-z]{2,12})(?:也|都)?(?:已经|已)?(?:加好了|加上了|配好了|配上了|加了)",
        ) {
        [_, x] => x
        _ => return false
      }
  }
  let tail = fn(x : String) {
    let c = x.to_array()
    if c.length() < 2 {
      ""
    } else {
      String::from_array(c[c.length() - 2:].iter().collect())
    }
  }
  tail(got) != "" &&
  tail(got) == tail(wanted) &&
  !rx(tail(got), "^(?:一下|一个|东西|部分)$")
}

///|
/// 「核对：有没有把GIF放上去」 is done when a sentence names GIF and says
/// whether it was put up: 「GIF 已经放上去了」 or 「GIF 没放，因为……」.
fn check_answered(title : String, line : String) -> Bool {
  // 「核对：有没有按照比赛规则做」 is done when a sentence names the rules and
  // says whether the work kept to them.
  let rules = captures(
    title, "^核对：有没有按照(.+?)(?:做|改|写|办|来)$",
  )
  if rules.length() > 1 {
    return sub(flat_key(line), "的", "").contains(
        sub(flat_key(rules[1]), "的", ""),
      ) &&
      rx(
        line, "做到了|按照|照着|符合|遵守|没有|没|已经|都|跟上|没跟上",
      ) &&
      !rx(line, "[？?]|吗(?=[，,。！!]|$)|如果|假如")
  }
  let a = captures(
    title, "^核对：有没有把(.+?)(放上去|放进去|放上|放进|传上去|上传|推送|发布|提交|删掉|删了|加上|加进去|改掉|装上|关掉|打开)$",
  )
  let b = captures(
    title, "^核对：(.+?)有没有(上传|推送|发布|提交|加|改|做|修|删|放)(?:好|完)$",
  )
  let (thing, verb) = if a.length() > 2 {
    (a[1], a[2])
  } else if b.length() > 2 {
    (b[1], b[2])
  } else {
    return false
  }
  let core = if rx(verb, "^(?:上传|推送|发布|提交)") {
    verb[:2].to_owned()
  } else {
    verb[:1].to_owned()
  }
  let flat = sub(flat_key(line), "的", "")
  flat.contains(sub(flat_key(thing), "的", "")) &&
  rx(line, core) &&
  rx(line, "已经|已|了|没|没有|还没|未|不") &&
  !rx(line, "[？?]|吗(?=[，,。！!]|$)|如果|假如|可能|也许|应该")
}
