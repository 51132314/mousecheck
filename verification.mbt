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
