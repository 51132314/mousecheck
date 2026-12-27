///|
/// Match only complete outcomes. A diagnosis does not prove a repair.
fn defect_receipt(title : String, line : String) -> Bool {
  let task = captures(
    result_phrase(title),
    "^(排查|查明|修复|修正|解决)(.+)$",
  )
  if task.length() == 0 || !rx(line, "已经|已|了|查明|查清") {
    return false
  }
  let reply = result_phrase(line)
  let hit = captures(
    reply, "^(?:(修好|修复|修正|解决|查明|查清|找到|定位到)(.+)|(.+?)(修好|修复|修正|解决|查明|查清|找到))$",
  )
  if hit.length() == 0 {
    return false
  }
  let verb = hit[1] + hit[4]
  if rx(verb, "查明|查清|找到|定位") && !rx(task[1], "排查|查明") {
    return false
  }
  fn fault(x : String) -> String {
    let what = sub(x, "(?:问题|原因|故障)+$", "")
    if rx(
        what, "^(?:待办事项|待办|任务|清单)?(?:(?:自动)?(?:勾选|打勾|划掉)(?:失败|失效|异常)?|(?:一直|总是|一项也|一条也)?(?:不|不能|没|没有|未)(?:自动)?(?:打勾|勾选|勾|划掉)|漏勾)$",
      ) {
      "待办漏勾"
    } else {
      bug_phrase(what)
    }
  }
  let problem = fault(task[2])
  problem.length() >= 3 && problem == fault(hit[2] + hit[3])
}

///|
fn order_receipt(title : String, line : String) -> Bool {
  let swap = swap_subject(title)
  if swap != "" &&
    valid_result(line) &&
    !pending_line(line) &&
    rx(
      line, "(?:已经|已)(?:把|将|对调|交换|互换|调换)|(?:对调|交换|互换|调换)了",
    ) &&
    !rx(
      line, "没|未|不|暂|准备|打算|可能|需要|建议|原来|之前|曾经|想|要|[，,]",
    ) &&
    swap == swap_subject(line) {
    return true
  }
  let target = placement_key(title)
  if target != "" &&
    rx(line, "已|了") &&
    valid_result(line) &&
    !pending_line(line) &&
    !rx(
      line, "没|未|不|暂|准备|打算|可能|需要|建议|原来|之前|曾经|想|要|[，,]",
    ) &&
    target == placement_key(line) {
    return true
  }
  let selected = "(?:当前|选中|活跃|正在使用)(?:对话|会话|窗口)"
  rx(
    result_phrase(title),
    "^(?:按|让)?" + selected + "(?:自动排序|自动置顶|优先显示)$",
  ) &&
  rx(line, "已经|已|了") &&
  rx(
    result_phrase(line),
    "^(?:实现|支持|让)?" +
    selected +
    "自动(?:置顶|排到最前面|排在最前面|排在第一位|优先显示|排序)$",
  )
}

///|
/// Match model evidence against the same filtered clauses as local checks.
/// A quotation crossing sentence boundaries must remain contiguous and unique.
fn quoted_proof(reply : String, quote : String) -> Bool {
  let pieces = divide(quote, "[。；\\r\\n]+")
  let lines : Array[String] = []
  for part in pieces {
    let s = part.trim().to_owned()
    if s == "" {
      continue
    }
    if pending_line(s) || !valid_result(s) {
      return false
    }
    lines.push(s)
  }
  if lines.is_empty() {
    return false
  }
  let cleaned = lines.join("\n")
  if !reply.contains(cleaned) {
    return false
  }
  if lines.length() > 1 {
    return ("\n" + reply + "\n").split("\n" + cleaned + "\n").count() == 2 &&
      reply.split(cleaned).count() == 2
  }
  let hits = reply.split("\n").filter(fn(x) { x.contains(cleaned) }).collect()
  hits.length() == 1 &&
  valid_result(hits[0].to_owned()) &&
  !pending_line(hits[0].to_owned())
}

///|
/// A repair often gets reported as a return to a working state. Compare the
/// entire named object after dropping a trailing symptom on the task only.
/// Require an explicit result, never a bare "fixed" or a partial name.
fn restored_receipt(title : String, line : String) -> Bool {
  if line.length() > 160 ||
    !repair_request(title) ||
    !valid_result(line) ||
    pending_line(line) ||
    rx(
      line, "但|仅|部分|一半|还要|仍|又坏|不正常|不稳定|先试|偶尔|只是|似乎|应该|大概|估计|可能|看起来|有时|就能|才能|尚|并未|暂|请|需要|要是|好像|试试|未恢复|没恢复",
    ) {
    return false
  }
  let (name, key) = repair_object(title)
  if key.length() < 2 ||
    rx(
      key, "以及|同时|并且|和另外|还有|再加|顺便|还要|并验证",
    ) {
    return false
  }
  let s = sub(line.trim().to_owned(), "^(?:[-*] |[0-9]+[.、] )", "")
  let outcomes = "(?:已经|现已|已|现在|目前|刚刚)?(?:恢复正常|恢复使用|恢复可用|正常工作了|正常了|可以正常使用了|能正常使用了|修好了|已修好|修复好了|修复完成|已修复|修复了|解决了|已解决)"
  let part = captures(
    s,
    "^(?:(?:我)?(?:已经|已|刚刚)?(?:确认|验证|实测|修好了|修复了)[，,：: ]*)?(.{2,80}?)" +
    outcomes +
    "(?:了)?(?:[，,](?:也|并|已|已经|实测|测试|验证|复测|再次)*(?:通过|确认正常|确认了|能正常使用|可以正常使用|正常))?[！! ]*$",
  )
  if part.length() == 0 {
    return false
  }
  let subject = flat_key(
    sub(part[1], "(?:已经|现已|已|现在|目前|刚刚)$", ""),
  )
  subject == key || subject == name
}

///|
fn repair_object(title : String) -> (String, String) {
  let name = sub(
    flat_key(title),
    "^(?:请你|请|帮我|你|再|先|麻烦|把|给我)*(?:修复|修好|解决|修正)",
    "",
  )
  let key = sub(
    name, "(?:的)?(?:异常|故障|失效|不正常|有问题|出错|报错|失败|不可用|无法使用|不能用|用不了|不通|打不开|无法打开|无法连接|连不上|没反应)(?:的)?(?:问题)?$",
    "",
  )
  (name, key)
}

///|
/// Exclude only the named repair when a later correction retracts success.
/// Keep the original rows intact so the host can still follow up on them.
fn retracted_repair(title : String, text : String) -> Bool {
  if !repair_request(title) ||
    !rx(
      text, "更正|纠正|改口|复测|重测|仍然|依然|还是|仍未|仍不|又失败",
    ) {
    return false
  }
  let (_, key) = repair_object(title)
  if key.length() < 2 {
    return false
  }
  let mut withdrawn = false
  let mut fenced = false
  for part in divide(text, "[。；\n]") {
    let line = part.trim().to_owned()
    if line.has_prefix("\u0060\u0060\u0060") || line.has_prefix("~~~") {
      fenced = !fenced
      continue
    }
    if fenced ||
      line.has_prefix(">") ||
      !flat_key(line).contains(key) ||
      rx(line, "比如|假如|如果|示例|例如|[?？]") {
      continue
    }
    if rx(
        line, "更正|纠正|改口|复测|重测|仍然|依然|还是|仍未|仍不|又失败",
      ) &&
      rx(
        line, "失败|未修复|没修好|还没|未恢复|不通|不行|未通过|仍异常|仍然异常|无法|不可用|不正常|不能用|没好",
      ) {
      withdrawn = true
    } else if withdrawn && restored_receipt(title, line) {
      withdrawn = false
    }
  }
  withdrawn
}

///|
/// "A and B won't open" requires a successful open for every named object.
/// Keep separators and domain punctuation until after comparing complete names.
fn access_targets(title : String) -> Array[String] {
  let m = captures(
    title, "^(?:排查)?(?:排查|修复|解决|检查|处理)(?:一下)?(.{1,120}?)(?:都|均|全都|还是|一直)?(?:打不开|无法打开|不能打开|打开不了|无法访问|不能访问)(?:的问题|问题)?$",
  )
  if m.length() == 0 {
    return []
  }
  access_names(m[1])
}

///|
fn access_names(s : String) -> Array[String] {
  let result : Array[String] = []
  for p in divide(s, "、|和|与|以及|还有|，|,|及") {
    let name = p.trim(chars=" *「」“”《》\"").to_owned().to_lower()
    if name == "" ||
      name.length() > 60 ||
      rx(name, "^(它|这个|那个|两个|两者|全部)$") {
      return []
    }
    if !result.contains(name) {
      result.push(name)
    }
  }
  result
}

///|
fn access_proof(targets : Array[String], usable : String) -> String {
  let verified : Array[String] = []
  let proof : Array[String] = []
  for raw in usable.split("\n") {
    let line = raw.trim().to_owned()
    if line.length() > 200 ||
      pending_line(line) ||
      !valid_result(line) ||
      rx(
        line, "单独|仅|部分|只有|不稳定|偶尔|应该|似乎|可能|如果|假设|代理测试|临时|绕过|预计|会自动|并不|依然|超时|失败|不能|未能|打不开|无法|只是|不通|尚未|仍然|也许|还没",
      ) {
      continue
    }
    let m = captures(
      sub(line, "^(?:[-*] |[0-9]+[.、] )", "").replace_all(old="**", new=""),
      "^(?:(?:我)?(?:已|已经|刚刚|再次|现在)?(?:验证|确认|实测|复测|测试)(?:了|通过)?[，,:： ]*)?(.{1,140}?)(?:前后|连续|先后)?(?:[一二两三四五六七八九十0-9]+次)?(?:测试|实测|复测|验证)?(?:现在|目前|已经|现已|已)?(都|均|全都)?(?:可以|能|能够|可)(?:正常|成功)?(?:打开|访问)(?:了)?[!！ ]*$",
    )
    if m.length() == 0 {
      continue
    }
    let names = access_names(m[1])
    if names.length() > 1 && m[2] == "" {
      continue
    }
    let before = verified.length()
    for name in names {
      if targets.contains(name) && !verified.contains(name) {
        verified.push(name)
      }
    }
    if verified.length() > before {
      proof.push(line)
    }
  }
  if verified.length() == targets.length() {
    proof.join("\n")
  } else {
    ""
  }
}

///|
/// A model may summarize the whole turn as resolved even though one site
/// still fails. For named access failures require complete evidence first.
fn check_access(
  rows : Array[Row],
  usable : String,
  text : String,
) -> Array[Row] {
  rows.filter(fn(r) {
    if r.held || r.manual || r.task.state != "待办" {
      return true
    }
    let targets = access_targets(r.task.title)
    if targets.is_empty() {
      return true
    }
    if access_retracted(targets, text) {
      return false
    }
    let proof = access_proof(targets, usable)
    if proof != "" {
      r.task.state = "完成"
      r.task.proof = proof
      return false
    }
    if targets.length() == 1 {
      return true
    }
    usable
    .split("\n")
    .any(fn(line) { receipt_names(r.task.title, line.to_owned()) })
  })
}

///|
/// Check the unfiltered reply as well. The positive evidence filter deliberately
/// discards failures, which must still veto an earlier, retracted result.
fn access_retracted(targets : Array[String], text : String) -> Bool {
  let mut fenced = false
  let failed : Map[String, Bool] = Map([])
  for part in divide(text, "[。；\\n]") {
    let line = part.trim().to_owned().to_lower()
    if line.has_prefix("\u0060\u0060\u0060") || line.has_prefix("~~~") {
      fenced = !fenced
      continue
    }
    if fenced ||
      line.has_prefix(">") ||
      rx(line, "举例|示例|假如|如果|[?？]") {
      continue
    }
    let bad = rx(
      line, "打不开|无法打开|不能打开|访问失败|未通过|超时|无法访问|不能访问|还是不行|仍然失败|仍然不行|又失败|连不上|未恢复",
    )
    for name in targets {
      if !line.contains(name) {
        continue
      }
      if bad &&
        !line.has_prefix("已完成：") &&
        !line.has_prefix("已完成:") {
        failed[name] = true
      } else if failed.get(name) is Some(true) &&
        access_proof([name], line) != "" {
        failed[name] = false
      }
    }
  }
  targets.any(fn(name) { failed.get(name).unwrap_or(false) })
}

///|
fn swap_subject(text : String) -> String {
  let verb = "(?:对调|交换|互换|调换)"
  let m = captures(
    result_phrase(text),
    "^(?:" + verb + "(.{2,36})|(.{2,36}?)" + verb + ")(?:位置)?$",
  )
  if m.length() == 0 {
    ""
  } else {
    sub(m[1] + m[2], "位置$", "")
  }
}

///|
fn placement_direction(text : String) -> String {
  let m = captures(
    text, "([上下左右前后])(?:面|边|侧|方|端|部)(?:了|吧)?[。！! ]*$",
  )
  if m.length() == 0 {
    ""
  } else {
    m[1]
  }
}

///|
fn opposite_direction(a : String, b : String) -> Bool {
  ["上下", "下上", "左右", "右左", "前后", "后前"].contains(a + b)
}

///|
fn placement_key(text : String) -> String {
  let parts = captures(
    result_phrase(text),
    "^(?:把|将)?(.{2,32}?)(?:放|移|排|挪|调)(?:到|在|至|去)?(最?[上下左右前后])(?:面|边|侧|方|端|部)$",
  )
  if parts.length() == 0 {
    ""
  } else {
    parts[1] + ":" + parts[2]
  }
}

///|
/// For a reported manual step, require both the entire object and the exact
/// step that is now unnecessary. Neither approval nor a plan is a result.
fn manual_step_receipt(title : String, text : String) -> Bool {
  let task = captures(
    title, "^(?:修复|解决|取消)(.{2,30}?)(?:仍|还|总是|必须|每次)*(?:需要|需|要|得)手动(.{2,16}?)(?:的问题|问题)?$",
  )
  if task.length() == 0 ||
    !safe_result(text) ||
    pending_line(text) ||
    !valid_result(text) ||
    rx(
      text, "暂时|可能|只要|以后|计划|需要你|拟|希望|待测|似乎|预计|仅|但|不过|测试中|可以让|应该|还要|仍需|希望|建议|[？?]",
    ) {
    return false
  }
  let report = captures(
    text, "^(?:现在|目前)?(.{2,30}?)(?:现在|已|已经|目前)?(?:可以|能|可|已支持|支持)([^，,。；]{1,35})[，,](?:已经|现在|再也|也)?(?:不用|无需|不再需要|不必)(?:再)?手动(.{2,16}?)(?:了)?$",
  )
  if report.length() == 0 {
    return false
  }
  flat_key(task[1]) == flat_key(report[1]) &&
  flat_key(task[2]) == flat_key(report[3]) &&
  !rx(
    report[2],
    "不能|不用|不支持|不再|不行|手动|先|再试|尚|同时|但是",
  )
}

///|
fn conflicts_with_scope(title : String, proof : String) -> Bool {
  let scope = captures(
    title, "(一键|批量|单条|单个)(催办|提醒|导出|导入|勾选|删除)",
  )
  if scope.length() == 0 {
    return false
  }
  let others = if rx(scope[1], "一键|批量") {
    ["单条", "单个"]
  } else {
    ["一键", "批量"]
  }
  others.any(fn(s) { proof.contains(s + scope[2]) }) &&
  !proof.contains(scope[1] + scope[2])
}

///|
/// Keep the target and the admission in the same clause. A later, explicit
/// correction can supersede an earlier failure, never the other way round.
fn admission_kind(s : String) -> String {
  if rx(
      s, "(?:没|没有|并非|不是|不会|防止|避免|以免|可能|担心|别)(?:再|我)?(?:做错|搞错|错了|弄错|改错|漏掉|漏了|做反|写错)|不算做错",
    ) {
    return ""
  }
  if rx(
      s, "(?:我|刚才|之前|上次)(?:只是|只|仅仅|仅)(?:给了(?:个)?方案|解释了|道了歉|说了|答应了|承诺了|做了说明)(?:原因|问题|一下)?$|^(?:我|这条|这一项)?(?:实际|实际上|还|并)?(?:没有|没)(?:落实|执行|动手|实际做|真正动手|继续做|做完)$",
    ) {
    return "未落实"
  }
  if rx(
      s, "漏做|漏掉|漏改|漏了|落下了|忽略了|忘了|忘记(?:做|改|加|写|更新|给|补)|遗漏了|我不该只|我不应该只|没做完|尚未完成|只(?:做|改|更新|处理|写|完成|解释|道歉|给出)了.{0,24}(?:还没|一半|部分)|只做了.{1,30}(?:部分|一半)|没有按.{0,12}(?:做|改)|我.{0,10}(?:还没做|没完成)|I (?:missed|forgot|skipped)\\b",
    ) {
    return "漏做"
  }
  if rx(
      s, "做反|改反|放反|写反|排反|搞反|弄反|说反|顺序反了|方向反了|理解反",
    ) {
    return "方向弄反"
  }
  if rx(
      s, "(?:做|改|搞|用|写|弄|说|选|看|记|勾|判断|理解|处理|标|算|认|配)错(?:了|的|地方|对象|项|位置|版本|$)|(?:我|是我)(?:确实|刚才|又)?错了|我的(?:错误|疏忽|失误)|是我的问题|我的错|我不该|我不应该|误判了|误勾|误标|I (?:was wrong|made a mistake|got .{1,32} wrong)\\b",
    ) {
    return "处理有误"
  }
  ""
}

///|
fn admission_key(title : String) -> String {
  // 「给首页加一个搜索框」 is about 「搜索框」: 「搜索框刚才忘了加」 names it.
  let add = captures(
    flat_key(title),
    "^(?:给|在|为)(.{1,12}?)(?:加上|添加|增加|加|补上)(?:一个|一些|个|上)?(.{2,20})$",
  )
  if add.length() > 2 {
    return add[2]
  }
  let name = sub(
    object_key(title),
    "^(?:优化|调整|解决|改进|修正|排查|补充|移除|更改|重做|修复)",
    "",
  )
  let key = sub(
    name, "(?:需要手动|需手动|无法|不能|仍然|不生效|有问题|没反应|改为|改成|放在|移动到|调到|放到|待验收).*$",
    "",
  )
  if key.length() >= 2 {
    key
  } else {
    name
  }
}

///|
/// A model can resolve a pronoun in an admission. It cannot manufacture a
/// quote, override a named subject, or select rows outside this snapshot.
fn admission_targets(rows : Array[Row], input : Json, text : String) -> Json {
  if rows.is_empty() ||
    (
      !rx(
        text, "错|漏|反|忘|没|疏忽|尚未|失误|只|仅|mistake|wrong|missed|forgot|skipped|忽略|不该|不应该|我的问题|误判|误勾|误标|落下|只做",
      ) &&
      array_field(input, "mistakes").is_empty()
    ) {
    return Json::empty_object()
  }
  let issues : Map[String, String] = Map([])
  let repaired : Map[String, String] = Map([])
  let mut seen = false
  let mut fenced = false
  let mut previous = ""
  let mut pending = ""
  let mut fallback = ""
  let mut vague = false
  let keys = rows.map(fn(r) { admission_key(r.task.title) })
  // Q2: while the reply asks whether to go ahead, the lines of the plan it
  // proposes (「- **Q1 改法**：……这里漏了」) tell what is wrong with the
  // program, not what the assistant left undone.
  let asking = closing_questions(text).length() > 0
  let mut in_plan = false
  for raw in text.split("\n") {
    let line = raw.trim().to_owned()
    let plan_head = rx(
        line, "^(?:[-*•]\\s*|\\d{1,2}[.、)）]\\s*)?(?:\\*\\*)?\\s*(?:[A-Z][0-9]{0,2}\\s*)?(?:改法|方案|修法|做法)",
      ) ||
      rx(
        line, "^(?:[-*•]\\s*|\\d{1,2}[.、)）]\\s*)?\\*\\*\\s*[A-Z][0-9]{0,2}(?![A-Za-z0-9])[^*]{0,12}\\*\\*\\s*[：:]",
      )
    in_plan = plan_head ||
      (
        in_plan &&
        (line == "" || rx(line, "^(?:[-*•]\\s+|\\d{1,2}[.、)）]\\s*)"))
      )
    if asking && in_plan && !fenced {
      previous = ""
      pending = ""
      continue
    }
    if line.has_prefix("\u0060\u0060\u0060") || line.has_prefix("~~~") {
      fenced = !fenced
      previous = ""
      pending = ""
      continue
    }
    if fenced ||
      line.has_prefix(">") ||
      rx(
        line, "举例|比如|假如|假设|例如|示例|如果|当我说|用户说|你说我|引用|原话是|[“「\\u0060][^”」\\u0060]*(?:错了|做错|漏了|改反)|[？?]",
      ) {
      previous = ""
      pending = ""
      continue
    }
    let before_line = previous
    previous = ""
    for part in divide(line, "[。；;！!，,]") {
      let s = part.trim().to_owned()
      if s == "" {
        continue
      }
      let direct = admission_kind(s)
      let kind = if direct == "" &&
        rx(
          s, "^我(?:刚刚|刚才|只|仅|只是|仅仅)*(?:改了|做了|给了|更新了|解释了|说了|承诺了|写了|道歉了)|并没有|实际没|还没|没有落实|没有执行",
        ) &&
        array_field(input, "mistakes").any(fn(h) {
          str(h, "quote").contains(s) && text.contains(str(h, "quote"))
        }) {
        "未落实"
      } else {
        direct
      }
      let saved = rx(
          // 「导出刚才漏了，现在已经改成 CSV 了」: the miss is made good.
          s, "已(?:经)?(?:重新)?(?:纠正|改正|改好|修正|修好|修复|完成|补齐|补上|更正|改回|恢复|添加|更新|优化|改成|换成|改为|加上|加好|做好|写好|补好)|修好了|修复了|改好了|补上了|补好了|改成.{1,24}了|换成.{1,24}了|改成了|换成了|加上了|加好了|做好了|写好了",
        ) &&
        !pending_line(s) &&
        !rx(
          s, "未|还没|没能|计划|打算|将|准备|稍后|争取|希望|下一步|看似|以为|误以为|误报|声称|说过|之前|此前|原来|刚才说",
        )
      let flat = flat_key(s)
      let hits : Array[String] = []
      for i, key in keys {
        if key.length() >= 2 &&
          flat.contains(key) &&
          !keys.any(fn(longer) {
            longer != key && longer.contains(key) && flat.contains(longer)
          }) {
          hits.push(rows[i].id)
        }
      }
      let mut id = if hits.length() == 1 { hits[0] } else { "" }
      if kind != "" &&
        hits.length() > 1 &&
        rx(
          s, "都(?:做|改|弄|搞|写|排)?(?:错|反|漏)|(?:漏了|漏掉了).{2,25}(?:和|以及|、)",
        ) {
        for key in hits {
          issues[key] = kind
          repaired.remove(key)
        }
      }
      if kind != "" {
        if hits.length() > 1 {
          vague = true
        }
        seen = true
        if hits.length() > 0 {
          fallback = ""
        }
        if hits.length() == 0 &&
          rx(s, "我|自己|刚才|漏了|之前|做反|做错") {
          vague = true
        }
        let generic = kind == "未落实" ||
          rx(
            s, "^(?:后来发现|后来|发现|再看|复查发现|检查后发现|实际上|其实|但|不过|这里|这次|这条|这一项|是|确实|刚才|之前|刚刚|我|又|还|也|的|把它|这件事|这一步|这个|对不起|抱歉|弄|给|给你|又把|那条|都|还是|真|犯|自己|上次)*(?:错了|[做写改放排说搞弄勾]反了|[做写改放排说搞弄勾]错了|漏做了?|漏了|漏掉了|疏忽|失误|误判了|理解错了|做错了这一步|是我的问题|我的错|I was wrong|I made a mistake)$",
          )
        if hits.length() == 0 {
          if generic && previous != "" && fallback == "" {
            id = previous
          }
          if generic &&
            id == "" &&
            before_line != "" &&
            rx(s, "^这(?:条|项|一项|一步)") {
            id = before_line
          }
          if id == "" {
            let suggestions = array_field(input, "mistakes").filter(fn(h) {
              let proof = str(h, "quote")
              proof != "" &&
              text.contains(proof) &&
              proof.contains(s) &&
              line.contains(proof.trim(chars=" 。！!").to_owned()) &&
              rows.any(fn(r) {
                r.id == str(h, "id") && !conflicts_with_scope(r.task.title, s)
              })
            })
            if suggestions.length() == 1 {
              id = str(suggestions[0], "id")
            }
          }
          if id == "" && (generic || kind == "未落实") {
            let recent = str(input, "recentId")
            vague = true
            if recent != "" && rows.any(fn(r) { r.id == recent }) {
              fallback = recent
            } else if rows.length() == 1 {
              fallback = rows[0].id
            }
          }
        }
        if id != "" {
          issues[id] = kind
          repaired.remove(id)
        }

        pending = if generic && hits.length() == 0 { kind } else { "" }
      } else if saved {
        if hits.length() == 0 &&
          previous != "" &&
          rx(
            s, "^(?:现在|目前|但|不过|这次|我|后来|随后|现|并|也|已|已经|刚|刚刚|重新)*(?:修正|改好|修好|改回|修复|纠正|改正|补齐|补上|更正|改成|换成|改为|加上|加好|做好|写好|补好)",
          ) {
          id = previous
        }
        if id != "" &&
          (issues.contains(id) || pending != "") &&
          valid_result(s) &&
          !rx(
            s, "仅|只|已完成一半|一部分|部分完成|但|待确认|暂时",
          ) {
          issues.remove(id)
          repaired[id] = s
        }
        pending = ""
      } else {
        if pending != "" &&
          id != "" &&
          rx(
            s, "^(?:是|错在|漏掉的是|我把|把|问题出在)|没|还未|应该|才是|做成|而不是",
          ) {
          issues[id] = pending
          repaired.remove(id)
        }
        pending = ""
      }
      previous = if id == "" && pending != "" { fallback } else { id }
    }
  }
  if issues.is_empty() && repaired.is_empty() && fallback != "" {
    issues[fallback] = "处理有误"
  }
  {
    "seen": Json::boolean(seen),
    "unclear": Json::boolean(vague && issues.is_empty() && repaired.is_empty()),
    "targets": Json::Json(
      rows.filter(fn(r) { issues.contains(r.id) }).map(fn(r) { r.id }),
    ),
    "repairs": Json::object(repaired.map(fn(_, v) { Json::string(v) })),
    "kinds": Json::object(issues.map(fn(_, v) { Json::string(v) })),
  }
}

///|
fn promise_key(s : String) -> String {
  sub(
    flat_key(s).replace_all(old="handoff", new="交接"),
    "^(?:继续|编写|写好|写|整理|制作|生成|查找|寻找|找|添加|增加|修复|优化|更新|检查|核对|完善|补上|排查|验证|测试|修改|调整|实现|完成|处理|补充|把)",
    "",
  )
}

///|
/// Extract commitments, never permissions. Ignore quoted, conditional or
/// future offers. Reuse an existing task before proposing an insertion.
fn commitments(text : String, rows : Array[Row], topic : String) -> Array[Json] {
  let plans : Array[Json] = []
  if !rx(
      text, "我(?:接下来|稍后|现在|也|这就|还|马上|接着|再|先|将|会|继续|一定|负责|答应|保证)",
    ) {
    return plans
  }
  // 「演示视频做好了：……我先用程序跑一遍，……再画小窗。」: after a reply
  // opens by saying the work is done, 我先……再…… tells how it was done.
  let first = sub(
    text.trim().to_owned().replace_all(old="**", new=""),
    "[。！!；;：:\n][\\s\\S]*$",
    "",
  )
  let reported = rx(
    first, "做好了|改好了|弄好了|搞定了|完成了|已完成|都好了|做完了|改完了|修好了",
  )
  // 「改完我会先跑测试，再把新 README 发给你看。……要不要我按 M2 改？」:
  // while the reply still asks whether to go ahead, 「X完 / X好（后）我会……」
  // tells what happens after a yes. It is not a promise yet.
  let asking = closing_questions(text).length() > 0
  let mut fenced = false
  for raw in text.split("\n") {
    // A quoted sentence that itself speaks as 我 is an example, not a promise;
    // quoted names such as 「导出」 stay part of the sentence.
    let line = sub(
      raw.trim().to_owned(),
      "「[^」]*我[^」]*」|『[^』]*我[^』]*』",
      "",
    )
    if line.has_prefix("\u0060\u0060\u0060") || line.has_prefix("~~~") {
      fenced = !fenced
      continue
    }
    if fenced ||
      line.has_prefix(">") ||
      rx(
        line, "如果|假如|例如|比如|举例|示例|引用|你说|原话|[“”\u0060]|等你|同意后|批准后|确认后|下次|明天|有空|以后再|届时|到时候|[？?]",
      ) {
      continue
    }
    for sentence in divide(line, "[。！!；;]") {
      let quote = sentence.trim().to_owned()
      if reported && rx(quote, "我先.+再") {
        continue
      }
      let match_parts = captures(
        quote, "^(?:[-* ]*)([^，,]{0,26}?)我(?:现在|也|还|这就|接下来|稍后|马上|一定|保证|将|会|继续|接着|再|先|负责|答应)+(?:想办法|尝试|尽快|帮你|去|把)?(.{1,96})$",
      )
      if match_parts.length() == 0 ||
        rx(
          match_parts[1],
          "说|问|让|教|建议|希望|以为|之前|记得|要求|不是|以为|当时",
        ) {
        continue
      }
      if asking &&
        rx(
          match_parts[1].trim(chars=" ，,：:").to_owned(),
          "\\p{Script=Han}(?:完|好)(?:之后|以后|后)?$",
        ) {
        continue
      }
      // 「我会把标题改成蓝色」: the 把 is part of the promised change.
      let ba = rx(
        quote, "我(?:现在|也|还|这就|接下来|稍后|马上|一定|保证|将|会|继续|接着|再|先|负责|答应)+(?:想办法|尝试|尽快|帮你|去)?把",
      )
      for
        n, chunk in divide(
          match_parts[2],
          "[，,]|然后|并且|再(?=写|检查|测试|验证|修复|补充|更新)",
        ) {
        let s = sub(
          chunk.trim().to_owned(),
          "^(?:并|再|接着|继续|先|会|想办法|帮你|去)+",
          "",
        )
        // 「我先核对了一遍标题的样式」 reports work already done. 「我会把标题改了」
        // and 「……，再改标题」 are still promises.
        if rx(s, "^(?!把|将)[\\p{Script=Han}]{1,4}(?:了|过)") &&
          !rx(
            quote, "我(?:会|将|马上|这就|接下来|稍后|一定|保证|负责|答应|去)",
          ) {
          continue
        }
        let front = match_parts[1].trim(chars=" ，,：:").to_owned()
        let bare = captures(
          s, "^(找|寻找|查找|找回|找回来|处理|修复|检查|验证|测试|排查|核对|补齐|修改|更新|优化|完善|写|整理|补上|解决|跟进|分析|修正|补充|改|做|修|查|下载|导出|安装|完成)(?:一下|这个|这条|它|那个)?$",
        )
        let title = if bare.length() > 0 {
          let given = if rx(
              front, "^(?:但是|所以|接下来|现在|然后|这次|刚才|这件事|这个|不过|另外|接着|这个问题|后面|稍后|抱歉|对不起|没关系|还是|剩下的|这部分|放心|那|好|好的)?$",
            ) {
            ""
          } else {
            front
          }
          let obj = if given == "" {
            topic
          } else if rx(given, "^[0-9]{3,7}$") && topic.has_prefix(given + " ") {
            topic
          } else {
            given
          }
          if obj == "" ||
            !rx(obj, "^[a-z0-9\\p{Script=Han} ._-]{2,36}$") ||
            rx(obj, "没|不|因为|只要|以后|的话|[你我]|其实") {
            continue
          }
          let action = if rx(
              bare[1],
              "^(?:找|找回|找回来|寻找|查找)$",
            ) {
            "查找"
          } else {
            bare[1]
          }
          action + obj
        } else if rx(s, "^(?:找|查找|寻找)\\s*[0-9]{3,7}$") &&
          topic.has_prefix(promise_key(s) + " ") {
          "查找" + topic
        } else if n == 0 &&
          ba &&
          rx(
            s, "^[^，,]{1,24}?(?:改成|换成|改为|换为|调成|设成|变成|加上|添加|删掉|删除|去掉|移到|放到|挪到|修好|统一成|恢复|还原)",
          ) {
          "把" + s
        } else {
          s
        }
        if !rx(
            title, "^(?:把|编写|写好|写|整理|制作|生成|查找|寻找|找回|找|添加|增加|修复|优化|更新|检查|核对|完善|补上|排查|验证|测试|修改|调整|实现|完成|处理|补充|解决|修正|导出|安装|提交|发布|同步|迁移|创建|重做|跟进|分析|对比|复查|下载|替换|做|改|查).+",
          ) ||
          rx(
            title, "^.{1,2}(?:了|过了|完了|好了)$|^(?:做到|做了|做好了|处理好$|改好$|修好$|做完$|改正$|找到$|查一下$)|(?:一下|这件事|这条|那个|这个|它|下来|下去|好的|好了|看看|回来|完成了|而已)$|https?://|待确认|等授权|先不|不会|不能|不做",
          ) ||
          title.length() > 56 {
          continue
        }
        if rx(
            title, "^(?:继续|做|改|修|写|查|检查|处理|排查|解决|验证|修复|调整|修改|测试|跟进|补|下载|处理好|完成|优化|记录|安装|查找|更新|寻找|核对|研究|确定|分析|修正|补充|整理|导出|提交|创建|改进|实现|完善|同步|发布|替换|生成|对比|复查|补齐|补上|添加|增加|迁移|重做)(?:一下|它|这件事|那件事|好|完|起来|这个问题|这部分|这块|这些|那个问题|这个|那个|问题|这项|剩下的|一遍|清楚|到底|工作|任务)?$",
          ) {
          continue
        }
        // 「查完接着改那五处」「接下来我会改这几处」「我会做这几件事：」
        // 「我会处理以下几项：」 point at work listed before or after; they
        // make no new promise of their own.
        if rx(
            title, "(?:那|这|上面的?|前面的?|上述|以上|刚才说的|刚才的)(?:几|[一二两三四五六七八九十0-9]+)?(?:处|点|项|条|件|个|些|步)(?:问题|地方|改动|修改|改法|毛病|事情|事|步骤|内容|工作)?[：:]?$",
          ) ||
          rx(
            title, "(?:下面的?|以下的?|下列的?|如下的?)(?:这|那)?(?:这些|那些|几|[一二两三四五六七八九十0-9]+)?(?:处|点|项|条|件|个|些|步)?(?:问题|地方|改动|修改|改法|毛病|事情|事|步骤|内容|工作)?[：:]?$",
          ) {
          continue
        }
        let key = promise_key(title)
        if key.length() < 2 ||
          plans.any(fn(p) { promise_key(str(p, "title")) == key }) {
          continue
        }
        let version = captures(key, "(?:^|[^0-9])([0-9])([0-9]{3})(?:$|[^0-9])")
        let hits = rows.filter(fn(r) {
          let k = promise_key(r.task.title)
          k == key ||
          (k.length() >= 2 && object_key(r.task.title) == object_key(title)) ||
          (
            version.length() > 0 &&
            (
              k.contains(version[1] + version[2]) ||
              k.contains(version[1] + "xxx")
            ) &&
            rx(
              k, "版本|新版|旧版|正式版|安装包|切换|下载|找回|回退",
            )
          )
        })
        if hits.length() > 1 ||
          (
            hits.length() == 1 &&
            (hits[0].task.state != "待办" || hits[0].held)
          ) {
          continue
        }
        plans.push({
          "id": Json::string(if hits.length() == 1 { hits[0].id } else { "" }),
          "title": Json::string(title),
          "quote": Json::string(quote),
        })
        if plans.length() >= 8 {
          return plans
        }
      }
    }
  }
  plans
}

///|
fn handoff_receipt(rows : Array[Row], text : String) -> Unit {
  if rx(
      text, "(?:交接|handoff)[^。；]{0,12}(?:未写|没写|未完成|没完成|尚未|还没|撤回|作废|写错|没保存)|示例|举例|假如|比如|如果|\u0060\u0060\u0060|~~~",
    ) {
    return
  }
  let hits = rows.filter(fn(r) {
    r.task.state == "待办" &&
    !r.held &&
    !r.manual &&
    rx(
      flat_key(r.task.title),
      "^(?:写|写好|编写|整理|生成|制作|准备)?(?:handoff|交接)(?:文档|说明|文件)?$",
    )
  })
  if hits.length() != 1 {
    return
  }
  for part in divide(text, "[。；！\\n]") {
    let line = part.trim().to_owned()
    if valid_result(line) &&
      !pending_line(line) &&
      !rx(
        line, "^>|[“「\u0060]|以为|打算|之后|就能|再说|才算|只写|我会|准备|但",
      ) &&
      rx(
        line, "(?:^|[，, ])(?:我)?(?:已经|已)?(?:交接|handoff)(?:文档|说明|文件)?(?:也|都)?(?:已经|已)?(?:写好|写完|整理好|生成好|完成|保存)(?:了)?(?:$|[，,])",
      ) {
      hits[0].task.state = "完成"
      hits[0].task.proof = line
      return
    }
  }
}

///|
/// Carry a single identifiable object, not an entire previous reply.
fn pending_object(text : String) -> String {
  if text.length() > 10000 ||
    rx(
      text, "示例|例如|比如|假如|如果|^>|\\n>|~~~|\u0060\u0060\u0060|取消|暂停|不要再",
    ) {
    return ""
  }
  let found : Array[String] = []
  for part in divide(text, "[，,。；;！!\\n]") {
    let x = sub(part.trim().to_owned(), "\\*\\*", "")
    let v = captures(
      x, "(?:^|[^0-9])([0-9]{3,7})\\s*(正式版|旧版|测试版)?\\s*(安装包|安装文件|安装程序|下载链接)",
    )
    let noun = captures(
      x, "^(?:我|帮我|请|请帮我|你|麻烦你)?(?:还没|尚未|没有|没|还没有|需要|继续|再|要)?(?:找到|查找|找回|找|检查|排查|修复|写好|写完|更新|优化|修改|验证|测试|完成|解决|整理|下载)([a-z0-9\\p{Script=Han} ._-]{2,30})$",
    )
    let value = if v.length() > 0 {
      let variant = if v[2] == "" &&
        sub(text, "\\s|\\*", "").contains(v[1] + "正式版") {
        "正式版"
      } else {
        v[2]
      }
      v[1] + " " + variant + v[3]
    } else if noun.length() > 0 &&
      !rx(
        noun[1],
        "一下|我|你|[了的]|这|那个|它|继续|再|和|以及|或者|还是|不能|没有|并|也|然后|怎么|什么|哪|过|完毕|成功|失败|^问题$|^回来$",
      ) {
      noun[1].trim().to_owned()
    } else {
      ""
    }
    if value != "" && !found.contains(value) {
      found.push(value)
    }
  }
  if found.length() == 1 {
    found[0]
  } else {
    ""
  }
}
