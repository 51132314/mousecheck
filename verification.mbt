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
