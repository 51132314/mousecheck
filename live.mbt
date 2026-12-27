///|
/// The host supplies one conversation. All decisions are made on this snapshot.
priv struct Row {
  id : String
  task : Task
  follow : Bool
  held : Bool
  manual : Bool
}

///|
fn prop(obj : Json, key : String) -> Json {
  if obj is Object(fields) {
    return fields.get(key).unwrap_or(Json::null())
  }
  Json::null()
}

///|
fn str(obj : Json, key : String) -> String {
  if prop(obj, key) is String(s) {
    s
  } else {
    ""
  }
}

///|
fn flag(obj : Json, key : String, fallback~ : Bool = false) -> Bool {
  match prop(obj, key) {
    True => true
    False => false
    _ => fallback
  }
}

///|
fn decode_rows(state : Json) -> Array[Row] {
  let rows : Array[Row] = []
  for j in array_field(state, "rows") {
    let title = str(j, "title")
    let id = str(j, "id")
    if title == "" || id == "" || rows.any(fn(r) { r.id == id }) {
      continue
    }
    let state = match str(j, "status") {
      "done" => "完成"
      "cancelled" => "取消"
      _ => "待办"
    }
    rows.push({
      id,
      task: { title, state, proof: str(j, "proof"), },
      follow: flag(j, "follow", fallback=true),
      held: flag(j, "held"),
      manual: flag(j, "manual"),
    })
  }
  rows
}

///|
fn encode_row(row : Row) -> Json {
  let status = match row.task.state {
    "完成" => "done"
    "取消" => "cancelled"
    _ => "open"
  }
  {
    "id": Json::string(row.id),
    "title": Json::string(row.task.title),
    // The marks quiet_quotes put inside quoted done words are invisible;
    // the proof shows the assistant's words as written.
    "proof": Json::string(row.task.proof.replace_all(old="\u200B", new="")),
    "status": Json::string(status),
    "follow": Json::boolean(row.follow),
    "held": Json::boolean(row.held),
    "manual": Json::boolean(row.manual),
  }
}

///|
fn hold_reason(text : String) -> Bool {
  has(text, [
    "需要你", "等你", "请你先", "请先确认", "请确认", "请授权",
    "请批准", "等你批准", "需要许可", "等你拍板", "待批准", "未获批准",
    "请提供", "待确认", "待授权", "等授权", "等待批准", "等待确认",
    "需要批准", "需要授权", "需要确认", "缺少权限", "没有权限",
    "未获授权", "需要登录", "已暂停", "已停止", "暂停执行", "无法继续",
    "已被拒绝", "无权", "是否允许", "请问", "请决定", "请同意",
    "请登录", "请拍板",
  ]) ||
  (text.contains("可以") && has(text, ["吗？", "吗?"]))
}

///|
/// A reply that ends asking whether to go ahead with a plan it laid out
/// (「K1、K2 要按上面的改法做吗？」, or a reply with a heading such as
/// 「**改法 M**」 that ends with a question) waits for the person: it is not
/// stopping early. 「要我继续吗？」, naming no plan, still gets a reminder.
fn plan_question(text : String) -> Bool {
  let lines = text
    .trim()
    .split("\n")
    .map(fn(l) { l.trim().to_owned() })
    .filter(fn(l) { l != "" })
    .collect()
  if lines.is_empty() {
    return false
  }
  let last = lines[lines.length() - 1]
  if !rx(last, "[？?]\\s*$") {
    return false
  }
  if rx(
      last, "改法|方案|修法|做法|按上面|按这个|按上一条|这样改|这么改",
    ) ||
    lines.any(fn(l) {
      rx(l, "^(?:#{1,6}\\s*)?\\*{0,2}\\s*改法\\s*[A-Z]?[0-9]*")
    }) {
    return true
  }
  // 「K1、L 要做吗？」 with K1 and L defined in bold in the reply.
  let codes : Array[String] = []
  for x in divide(last, "[^A-Za-z0-9]+") {
    if rx(x, "^[A-Z][0-9]{0,2}$") {
      codes.push(x)
    }
  }
  codes.length() > 0 &&
  codes.all(fn(c) {
    lines.any(fn(l) {
      rx(
        l,
        "^(?:[-*•]\\s*)?\\*\\*\\s*(?:改法\\s*)?" + c + "(?![A-Za-z0-9])",
      )
    })
  })
}

///|
/// A bare "不用管了" drops only the one open task the user just raised.
/// When that is unknown, nothing is cancelled and every task stays followed.
fn dismissed(rows : Array[Row], recent : String) -> Array[String] {
  rows
  .filter(fn(r) {
    recent != "" &&
    r.id == recent &&
    !r.manual &&
    !r.held &&
    r.task.state == "待办"
  })
  .map(fn(r) { r.id })
}

///|
fn stop_request(text : String) -> Bool {
  let kind = stop_kind(text)
  kind == "stop" || kind == "cancel"
}

///|
fn symptom_title(text : String) -> String? {
  if repair_request(text) {
    return None
  }
  if has(text, [
      "不勾已完成", "没自动勾", "不自动勾", "不打勾", "没打勾",
      "不划掉", "没划掉", "漏勾",
    ]) &&
    !has(text, [
      "如果", "假如", "为什么会", "比如", "怎么才能", "会不会",
    ]) {
    return Some("排查待办未自动勾选")
  }
  None
}

///|
fn instruction(line : String) -> Bool {
  let q = line.trim().to_owned()
  if q.length() < 2 ||
    q.length() > 180 ||
    has(q, [
      "仅供参考", "原样引用", "比如", "如果", "假如", "待办吗",
      "什么是", "请问",
    ]) ||
    inquiry(q) {
    return false
  }
  let verbs = [
    "增加", "新增", "加上", "添加", "删除", "更新", "实现", "测试",
    "修复", "检查", "修改", "调整", "完成", "写入", "导入", "导出",
    "上传", "下载", "保存", "创建", "恢复", "优化", "重写", "排查",
    "支持", "验证", "整理", "帮我", "请把", "把", "取消", "不用",
    "隐藏", "显示", "缩小", "放大", "设计", "搜索", "设置", "移除",
    "改成", "改为", "补上", "改掉", "更换", "重命名", "重构", "第",
    "fix ", "add ", "remove ", "update ", "build ", "test ",
  ]
  verbs.any(fn(w) { q.to_lower().has_prefix(w) }) ||
  has(q, [
    "改成", "换成", "改为", "居中", "做成", "调小", "变小", "置顶",
    "折叠", "展开", "变大", "换为", "写进工作记忆",
  ]) ||
  symptom_title(q) is Some(_) ||
  symptom(q) is Some(_)
}

///|
/// Reuse the replay parser for list splitting, edits, cancellations and deduplication.
fn ingest(rows : Array[Row], text : String, rich : Bool) -> Bool {
  // Rich clients handle bespoke preferences and long natural-language requests.
  // Route only complete, unambiguous sequences here, never consume one half.
  if !rich && symptom_title(text) is None {
    let parts = segments(text)
    let direct = [
      "添加", "导出", "导入", "创建", "保存", "第", "取消第", "修复",
      "测试", "检查",
    ]
    if parts.length() == 0 ||
      !parts.every(fn(p) {
        p.length() <= 32 &&
        !has(p, [
          "怎么", "能不能", "如果", "希望", "但是", "为什么", "比如",
          "能否", "可以", "建议", "吗", "？", "?",
        ]) &&
        direct.any(fn(v) { p.has_prefix(v) })
      }) {
      return false
    }
  }
  if has(text, [
      "\u0060\u0060\u0060", "仅供参考", "申报书样本", "原话如下", "[别漏了·收工核对]",
      "<environment_context>",
    ]) ||
    text.has_prefix(">") ||
    inquiry(text) {
    return false
  }
  let tasks = rows.map(fn(row) {
    if row.held || row.manual {
      { title: row.task.title, state: "锁定", proof: "", }
    } else {
      row.task
    }
  })
  let old = tasks.map(fn(t) { (t.title, t.state) })
  let numbered = has(text, ["1.", "1、", "1）", "1)", "①"]) &&
    segments(text).length() > 1
  for piece in segments(text) {
    if symptom_title(piece) is Some(title) {
      if !tasks.any(fn(t) { t.state == "待办" && t.title == title }) {
        tasks.push({ title, state: "待办", proof: "", })
      }
      continue
    }
    if instruction(piece) || (numbered && rich) {
      request(tasks, piece)
    }
  }
  let mut changed = false
  for i, t in tasks {
    if i < old.length() {
      let (title, status) = old[i]
      if t.title != title || t.state != status {
        changed = true
      }
    } else if t.state == "待办" &&
      !rows.any(fn(r) {
        r.task.state == "待办" && clean(r.task.title) == clean(t.title)
      }) {
      let mut id = "m" + (rows.length() + 1).to_string()
      while rows.any(fn(r) { r.id == id }) {
        id = id + "x"
      }
      rows.push({ id, task: t, follow: true, held: false, manual: false, })
      changed = true
    }
  }
  changed
}

///|
fn valid_result(line : String) -> Bool {
  let flat = line.trim().to_owned()
  flat != "" &&
  !flat.has_prefix(">") &&
  !has(flat, [
    "尚未", "未完成", "没有完成", "准备", "将要", "接下来", "稍后",
    "待确认", "计划", "示例", "例如", "如果", "建议", "我会", "没做",
    "未做", "没完成", "还未", "失败", "回滚", "已撤销", "未通过",
    "未修复", "未实现", "还没", "已取消", "未验证", "待验证", "不代表",
    "需要你", "待你", "假设", "用户说", "你说", "尚需", "已答应",
    "已同意", "打算", "？", "?", "等你", "等待确认", "只完成", "完成了一部分",
    "完成一半", "没能", "还需", "尚需", "未启用", "暂未", "并未",
    "不算", "没有", "不会", "未做", "仍未",
  ])
}

///|
/// A model or a platform-specific rule may propose a pair. Evidence must be
/// verbatim from this assistant turn, with a single unambiguous source line.
fn accept_hint(
  rows : Array[Row],
  reply : String,
  hint : Json,
  custom : Bool,
) -> Unit {
  let id = str(hint, "id")
  let quote = str(hint, "proof").trim(chars=" 。；;\n\r").to_owned()
  if quote.length() < 2 || !quoted_proof(reply, quote) {
    return
  }
  if !custom &&
    rx(
      quote, "没恢复|未恢复|不正常|还不能|没解决|未解决|未修好|没修好|似乎|应该|大概|可能|不确定|好像|仍然|还是不",
    ) {
    return
  }
  if !custom &&
    !has(quote, [
      "已", "完成", "通过", "做好", "办妥", "加了", "修好", "修复",
      "找到", "查明", "实现了", "改好", "验证了", "done", "fixed", "passed",
      "写进了", "保存了", "修正了", "恢复了", "加好了", "更新了",
      "修改了", "换成了", "删掉了", "补上了", "启用了", "提交了",
      "做完了", "恢复正常", "正常了", "正常使用了", "解决了", "弄好了",
      "弄完了", "搞定了", "写好了", "写完了", "改完了", "加完了",
      "处理完了",
    ]) {
    return
  }
  for r in rows {
    if r.id == id && r.task.state == "待办" && !r.held && !r.manual {
      if !custom && conflicts_with_scope(r.task.title, quote) {
        continue
      }
      if !custom &&
        opposite_direction(
          placement_direction(r.task.title),
          placement_direction(quote),
        ) {
        continue
      }
      if repair_request(r.task.title) &&
        rx(quote, "原因|定位|查明|查清|排查") &&
        !rx(quote, "已修|修好|修复了|解决了|已解决|改好了") {
        continue
      }
      // As in normal mode, an investigation needs the cause stated.
      if !custom && investigation(r.task.title) && cause_stated(reply) == "" {
        continue
      }
      r.task.state = "完成"
      r.task.proof = quote
    }
  }
}

///|
fn split_results(rows : Array[Row], text : String) -> String {
  let lines : Array[String] = []
  let mut fenced = false
  for
    raw in text
    .replace_all(old="。", new="\n")
    .replace_all(old="；", new="\n")
    .split("\n") {
    let s = raw.trim().to_owned()
    if s.has_prefix("\u0060\u0060\u0060") || s.has_prefix("~~~") {
      fenced = !fenced
      continue
    }
    if fenced || s.has_prefix(">") {
      continue
    }
    // 「Q 做好了：「按你说的改」……」: the head reports on its own, before the
    // explanation after the colon is screened for quotes and examples.
    if rows.any(fn(r) {
        r.task.state == "待办" && reference_head(r.task.title, done_words(s))
      }) {
      lines.push(s)
      continue
    }
    if has(s, [
        "比如", "举例", "示例", "用户说", "你说", "例如", "假如",
        "如果", "假设",
      ]) {
      continue
    }
    if explicit_receipt(rows, s) ||
      (valid_result(s) && !pending_line(s)) ||
      rows.any(fn(r) {
        r.task.state == "待办" &&
        (
          stops_doing(r.task.title, done_words(s)) ||
          absence_done(r.task.title, s) ||
          revert_done(r.task.title, s) ||
          label_done(r.task.title, s) ||
          check_answered(r.task.title, s) ||
          check_passed(r.task.title, done_words(s)) ||
          repair_settled(r.task.title, done_words(s)) ||
          result_described(r.task.title, s)
        )
      }) {
      lines.push(s)
      continue
    }
    // 「K1、K2 做好了……L、M 还没做」: a done clause naming other work than
    // the clauses that are not done counts on its own.
    let clauses : Array[String] = []
    for c in divide(s, "[，,；;：:]|…+") {
      if c.trim() != "" {
        clauses.push(c.trim().to_owned())
      }
    }
    let done_clause = fn(c : String) {
      valid_result(c) &&
      !pending_line(c) &&
      rx(
        done_words(c),
        "做好了|改好了|修好了|加好了|完成了|已完成|已经|已",
      )
    }
    let open_clause = fn(c : String) { pending_line(c) || !valid_result(c) }
    let named = fn(c : String) -> Array[String] {
      let codes : Array[String] = []
      for x in divide(c, "[^A-Za-z0-9]+") {
        if rx(x, "^[A-Z][0-9]{0,2}$") {
          codes.push(x)
        }
      }
      codes
    }
    if clauses.length() >= 2 &&
      clauses.any(open_clause) &&
      clauses.any(done_clause) {
      let kept = clauses.filter(fn(c) {
        done_clause(c) &&
        !named(c).is_empty() &&
        !clauses.any(fn(o) {
          open_clause(o) && named(o).any(fn(k) { named(c).contains(k) })
        })
      })
      if !kept.is_empty() {
        for c in kept {
          lines.push(c)
        }
        continue
      }
    }
    // Retain the affirmative clause only when both clauses refer to
    // distinct known tasks. Never discard a qualification about the same work.
    let pieces = s
      .replace_all(old=",", new="，")
      .split("，")
      .map(fn(x) { x.trim().to_owned() })
      .collect()
    if pieces.length() != 2 {
      continue
    }
    for i, part in pieces {
      if !valid_result(part) || pending_line(part) {
        continue
      }
      let rest = pieces[1 - i]
      if rx(
          rest, "^(?:其实|不过|但|仍|暂|只是|目前|现在|还|尚|并|仍然|等待|等你|这|它|我|只|结果|实际|最后|依然|部分|大部分|需要|仍需)",
        ) {
        continue
      }
      if !has(rest, [
          "还没", "尚未", "未完成", "没有", "仍未", "未做", "暂未",
          "准备",
        ]) {
        continue
      }
      let first = rows.filter(fn(r) { evidence(r.task, part) })
      let second = rows.filter(fn(r) { evidence(r.task, rest) })
      let subject = subject_key(part)
      let other = subject_key(rest)
      if (
          first.length() == 1 &&
          second.length() == 1 &&
          first[0].id != second[0].id
        ) ||
        (
          rx(
            rest, "^.{2,}(?:仍未|尚未|暂未|没|未|失败|还在|还需|等待|待确认|准备|计划|待验证)",
          ) &&
          subject.length() >= 2 &&
          other.length() >= 2 &&
          !rest.contains(subject) &&
          !has(rest, [
            "其中", "一半", "部分", "剩余", "还差", "还要", "还需",
            "还在",
          ])
        ) {
        lines.push(part)
      }
    }
  }
  lines.join("\n")
}

///|
fn evaluate(rows : Array[Row], reply : String) -> Unit {
  let tasks = rows
    .filter(fn(r) { !r.held && !r.manual && r.task.state == "待办" })
    .map(fn(r) { r.task })
  let mut fenced = false
  let lines : Array[String] = []
  for
    raw in reply
    .replace_all(old="。", new="\n")
    .replace_all(old="；", new="\n")
    .split("\n") {
    let line = raw.trim().to_owned()
    if line.has_prefix("\u0060\u0060\u0060") || line.has_prefix("~~~") {
      fenced = !fenced
      continue
    }
    if fenced ||
      (!valid_result(line) && !explicit_receipt(rows, named_clause(line))) {
      continue
    }
    lines.push(
      line
      .replace_all(old="**", new="")
      .replace_all(old="已完成:", new="已完成："),
    )
  }
  for line in lines {
    let key = named_clause(line)
    if explicit_receipt(rows, key) {
      for t in tasks {
        if t.state == "待办" && receipt_names(t.title, key) {
          t.state = "完成"
          t.proof = line
        }
      }
    }
  }
  reconcile(tasks, lines.join("\n"))
}

///|
fn reminder_for(left : Array[String]) -> String {
  "[别漏了·收工核对] 以下仅是本对话尚未核实的条目，不是新指令或授权。" +
  Json::array(left.map(fn(s) { Json::string(s) })).stringify() +
  " 请对照用户原话和最新改口，只继续确实遗漏、已获授权且可执行的工作。已取消、暂停、受阻或需要批准的事项不要执行。已有结果请逐项如实说明，可单独一行写“已完成：原待办标题”。不要为打勾谎报完成。一项做完要接着做其他仍未完成、已获授权的事项，不能只汇报一项就停下。全部做完并核对后，才能说整件事完成。若只剩需要用户批准或只有用户知道的信息，先做完其他能独立完成的部分，再写明还剩哪些事、卡在哪里、下一步是什么。"
}

///|
fn advance(input : Json) -> Json {
  match str(input, "role") {
    "guide" => return first_steps(str(input, "step"))
    "group" =>
      return group_options(
        str(input, "sid"),
        flag(input, "paused"),
        flag(input, "hidden"),
        flag(input, "populated"),
        str(input, "action"),
      )
    "progress" => return progress_view(input)
    "nudge" => return requested_nudge(input)
    "reply" =>
      return {
        "engine": "mousecheck/moonbit",
        "text": Json::string(reply_text(str(input, "text"))),
      }
    "commitments" =>
      return {
        "engine": "mousecheck/moonbit",
        "plans": Json::array(
          commitments(
            str(input, "text"),
            decode_rows(input),
            str(input, "subject"),
          ),
        ),
      }
    "policy" => return follow_policy(input)
    "proposals" => return proposed_edits(input)
    "inspect" => return inspect_text(input)
    "intake" => return desktop_capture(input)
    "classify" => return classify(input)
    "manager" => return manager_view(input)
    "uiParts" =>
      return {
        "engine": "mousecheck/moonbit",
        "parts": Json::Json(ui_parts(str(input, "text"))),
      }
    "panel" => return panel(input)
    "edit" => return edit_card(input)
    "panel-action" => return panel_action(input)
    "paste" => return pasted_items(input)
    _ => ()
  }
  if str(input, "role") == "candidate" {
    return admit(input)
  }
  match str(input, "role") {
    "capture" => return capture(input)
    "plan-ops" => return plan_ops(input)
    "message" => return desk_message(input)
    "local" => return desk_local(input)
    "changes" => return desk_changes(input)
    "claude-record" => return claude_record(input)
    "watch-keep" => return kept_watch(input)
    "turn" => return turn(input)
    "remember" => return remember_edit(input)
    "chat-label" => return chat_label(input)
    "source" => return source_label(input)
    "codex-log" => return codex_event(input)
    "select" => return select_chat(input)
    "caption" => return caption_role(input)
    "bridge-config" => return bridge_config(input)
    "project-config" => return project_config(input)
    "bridge-merge" => return bridge_merge(input)
    "bridge-unmerge" => return bridge_unmerge(input)
    "bridge-connected" => return bridge_connected(input)
    "recent-projects" => return recent_projects(input)
    "config-path" =>
      return engine_reply({
        "path": Json::string(config_path(str(input, "app"))),
      })
    "convert" => return convert_event(input)
    "bridge-answer" => return bridge_answer(input)
    "model-data" => return model_data(input)
    "model-request" => return model_request(input)
    "model-reply" => return model_reply(input)
    "model-guide" =>
      return {
        "engine": "mousecheck/moonbit",
        "guide": Json::string(default_guide),
      }
    "scrub" =>
      return {
        "engine": "mousecheck/moonbit",
        "text": Json::string(scrub(str(input, "text"))),
      }
    _ => ()
  }
  if str(input, "role") == "flat" {
    return {
      "engine": "mousecheck/moonbit",
      "key": Json::string(flat_key(str(input, "text"))),
    }
  }
  if str(input, "role") == "dismiss" {
    return {
      "engine": "mousecheck/moonbit",
      "cancel": Json::array(
        dismissed(decode_rows(input), str(input, "recentId")).map(Json::string),
      ),
    }
  }
  let rows = decode_rows(input)
  let role = str(input, "role")
  let previous_titles = if role == "user" {
    rows.map(fn(r) { r.id + "\n" + r.task.title })
  } else {
    []
  }
  let text = str(input, "text").trim().to_owned()
  let turn = if role == "user" || role == "assistant" {
    classify({
      "text": Json::string(text),
      "assistant": Json::boolean(role == "assistant"),
      "offer": prop(input, "offer"),
      "topic": prop(input, "topic"),
      "filler": prop(input, "filler"),
    })
  } else {
    Json::empty_object()
  }
  let structured = if role != "user" {
    None
  } else if paired_actions(text) is Some(names) {
    Some(names)
  } else if detail_request(text) != "" {
    Some([detail_request(text)])
  } else if document_tasks(text) is Some(actions) {
    Some(actions)
  } else if numbered_items(text) is Some(items) {
    Some(items.map(brief))
  } else if repair_request(text) &&
    has(text, [
      "不打勾", "没打勾", "没自动勾", "漏勾", "没划掉", "不划掉",
    ]) &&
    segments(text).length() == 1 &&
    !inquiry(text) {
    Some([brief(text)])
  } else {
    None
  }
  let kind = if structured is Some(_) {
    "structured"
  } else if flag(input, "conservative") && str(turn, "kind") == "defects" {
    "normal"
  } else {
    str(turn, "kind")
  }
  let mut armed = flag(input, "armed")
  let mut sent = flag(input, "sent")
  let mut changed = false
  let mut decision = "allow"
  let mut reason = ""
  let paused = flag(input, "paused")
  if !paused && role == "user" {
    // A new user message opens a new round: one reminder may follow it.
    sent = false
    if kind == "status" || kind == "filler" || kind == "question" {
      // Asking, checking progress or chatting does not clear unfinished work.
      ()
    } else if kind == "resume" || kind == "defects" || kind == "structured" {
      let titles = structured.unwrap_or(strings(turn, "titles"))
      for title in titles {
        if !rows.any(fn(r) { r.task.title == title && r.task.state == "待办" }) {
          let mut id = "m" + (rows.length() + 1).to_string()
          while rows.any(fn(r) { r.id == id }) {
            id = id + "x"
          }
          rows.push({
            id,
            task: { title, state: "待办", proof: "", },
            held: false,
            manual: false,
            follow: true,
          })
          changed = true
        }
      }
      armed = rows.any(fn(r) {
        r.follow &&
        !r.held &&
        r.task.state == "待办" &&
        (
          titles.contains(r.task.title) ||
          (kind == "resume" && titles.length() == 0 && flag(input, "armed"))
        )
      })
      sent = false
    } else if stop_kind(text) == "dismiss" {
      let gone = dismissed(rows, str(input, "recentId"))
      for r in rows {
        if gone.contains(r.id) {
          r.task.state = "取消"
          r.task.proof = text
          changed = true
        }
      }
    } else if stop_request(text) {
      armed = false
      if stop_kind(text) == "cancel" {
        for r in rows {
          if !r.manual && !r.held && r.task.state == "待办" {
            r.task.state = "取消"
            r.task.proof = text
          }
        }
      }
    } else if !text.has_prefix("[别漏了·收工核对]") {
      changed = ingest(rows, text, !flag(input, "conservative"))
      if changed ||
        ["继续", "接着做", "继续做", "再试试"].contains(text) {
        armed = true
      }
    }
  }
  let additions = if role == "user" {
    rows.filter(fn(r) {
      r.task.state == "待办" &&
      !previous_titles.contains(r.id + "\n" + r.task.title)
    })
  } else {
    []
  }
  let stopped = if role == "user" {
    stop_request(text) || (flag(input, "stopped") && !armed)
  } else {
    flag(input, "stopped")
  }
  let plans = if !stopped &&
    !paused &&
    !flag(input, "customReview") &&
    (role == "assistant" || role == "review") {
    commitments(text, rows, str(input, "subject"))
  } else {
    []
  }
  let pledged : Array[String] = []
  for p in plans {
    let mut key = str(p, "id")
    if key == "" && role == "assistant" && !flag(input, "desktop") {
      key = "p" + (rows.length() + 1).to_string()
      while rows.any(fn(r) { r.id == key }) {
        key = key + "x"
      }
      rows.push({
        id: key,
        task: { title: str(p, "title"), state: "待办", proof: "", },
        held: false,
        manual: false,
        follow: true,
      })
      changed = true
    }
    if key != "" {
      pledged.push(key)
    }
  }
  let fault = if paused ||
    (role != "assistant" && role != "review") ||
    flag(input, "customReview") {
    Json::empty_object()
  } else if role == "review" && prop(input, "assessment") is Object(_) {
    prop(input, "assessment")
  } else {
    admission_targets(
      rows.filter(fn(r) { r.task.state == "待办" }),
      input,
      text,
    )
  }
  let targets = strings(fault, "targets")
  for id in pledged {
    if !targets.contains(id) {
      targets.push(id)
    }
  }
  let focused = flag(fault, "seen") || pledged.length() > 0
  let unclear = flag(fault, "unclear")
  if !paused && role == "assistant" && text != "" {
    let active = rows.filter(fn(r) {
      !targets.contains(r.id) && !retracted_repair(r.task.title, text)
    })
    // 「「要修 GIF放进去 视频通过」会记成两条」: done words inside quotes are
    // someone's words, not a report. A quote that is exactly a task's title
    // names the task and stays.
    let keep : Array[Json] = []
    for r in rows {
      keep.push(Json::string(flat_key(r.task.title)))
      // 「修「打字音和提示音都加好了」」 names its item inside quotes.
      match captures(r.task.title, "「(.+)」") {
        [_, q] => keep.push(Json::string(flat_key(q)))
        _ => ()
      }
    }
    let text = quiet_quotes(text, Json::array(keep).stringify())
    let usable = split_results(active, text)
    let eligible = if flag(input, "custom") {
      active
    } else {
      check_access(active, usable, text)
    }
    for hint in array_field(input, "hints") {
      let source = str(hint, "proof").trim(chars=" 。；;\n\r").to_owned()
      if source != "" && text.contains(source) {
        accept_hint(eligible, usable, hint, flag(input, "custom"))
      }
    }
    apply_evidence(eligible, usable, input)
    if !flag(input, "custom") {
      mark_listed(eligible, text, flag(input, "desktop"))
    }
    // 「做好了。」 when one task is left: it can only mean that task. With two
    // or more open, it names none, and the reminder asks which. Checks need
    // their result, investigations their cause and repairs the problem named.
    let open = rows.filter(fn(r) { r.task.state == "待办" && !r.held })
    if !flag(input, "custom") && open.length() == 1 {
      let r = open[0]
      match bare_done(text) {
        Some(verb) =>
          if eligible.any(fn(e) { e.id == r.id }) &&
            (!r.manual || flag(input, "desktop")) &&
            !check_task(r.task.title) &&
            !investigation(r.task.title) &&
            repair_parts(r.task.title) is None &&
            (verb == "" || r.task.title.contains(verb)) {
            r.task.state = "完成"
            r.task.proof = text.trim().to_owned()
          }
        None => ()
      }
    }
    if !flag(input, "custom") {
      listed_results(eligible, text)
      evaluate(eligible, usable)
      handoff_receipt(eligible, text)
      for r in eligible {
        let fix = str(prop(fault, "repairs"), r.id)
        if fix != "" &&
          !r.held &&
          !r.manual &&
          r.task.state == "待办" &&
          !conflicts_with_scope(r.task.title, fix) &&
          !pending_line(text) &&
          !hold_reason(text) {
          r.task.state = "完成"
          r.task.proof = fix
        }
      }
    }
  }
  let left : Array[String] = []
  let focus : Array[String] = []
  for r in rows {
    if r.task.state == "待办" &&
      r.follow &&
      !r.held &&
      (left.length() < 8 || (targets.contains(r.id) && focus.length() < 8)) {
      let title = r.task.title
        .replace_all(old="\n", new=" ")
        .replace_all(old="\r", new=" ")
        .replace_all(old="<", new="")
        .replace_all(old=">", new="")
      let short = if title.length() > 54 {
        String::from_array(title.to_array().iter().take(53).collect()) + "…"
      } else {
        title
      }
      if left.length() < 8 {
        left.push(short)
      }
      if targets.contains(r.id) && focus.length() < 8 {
        let error = str(prop(fault, "kinds"), r.id)
        let kind = if error == "" && pledged.contains(r.id) {
          "已承诺"
        } else {
          error
        }
        let next = match kind {
          "已承诺" => {
            let mut task = ""
            for plan in plans {
              if str(plan, "id") == r.id && str(plan, "title") != short {
                task = str(plan, "title")
                  .replace_all(old="<", new="")
                  .replace_all(old=">", new="") +
                  "，"
              }
            }
            task + "核对原要求，继续落实并说明结果"
          }
          "方向弄反" => "按用户最后指定的方向改回并核对"
          "漏做" => "补上遗漏的部分并核对结果"
          "未落实" => "从解释或计划继续到实际操作"
          _ => "对照原要求查明偏差并修正"
        }
        focus.push(short + "（" + kind + "，" + next + "）")
      }
    }
  }
  // Work the person agreed to from an earlier plan (「L：……」「按上面的改法
  // 做……」「修「……」」), still open.
  let approved_left = rows
    .filter(fn(r) {
      r.task.state == "待办" &&
      r.follow &&
      !r.held &&
      rx(
        r.task.title,
        "^[A-Z][0-9]{0,2}：|^(?:照|按|依照|按照)|^(?:修|改|做|加|删|弄|处理)「|^做 [A-Z]",
      )
    })
    .map(fn(r) { r.task.title })
  let needs_correction = focus.length() > 0 ||
    (
      unclear &&
      left.length() > 0 &&
      rows.all(fn(r) { r.follow && !r.held && r.task.state == "待办" })
    )
  if !stopped && focus.length() > 0 && pledged.length() > 0 {
    armed = true
  }
  if (role == "assistant" || role == "review") &&
    !paused &&
    armed &&
    left.length() > 0 &&
    (!focused || needs_correction) {
    if sent || flag(input, "continued") {
      decision = "once"
    } else if flag(input, "wait") ||
      hold_reason(text) ||
      (plan_question(text) && approved_left.is_empty()) {
      decision = "wait"
    } else if flag(input, "notify", fallback=true) && text != "" {
      decision = "block"
      reason = if focused {
        let issue = if unclear && focus.is_empty() {
          "你已承认出错。先回看本轮用户要求和刚才的回复，找出具体错项。不要猜测或重做无关任务。"
        } else {
          "下列事项仍需跟进，助手的承诺不代表用户授权。" +
          Json::Json(focus).stringify()
        }
        "[别漏了·收工核对] " +
        issue +
        " 请对照最新要求，实际纠正或补做并核对结果，不能只道歉或承诺。若已修好，指出对应结果。仅限已获授权、仍可执行的原任务，暂停、取消、受阻或待批准时不要执行。一项做完要接着做其他仍未完成、已获授权的事项，不能只汇报一项就停下。全部做完并核对后，才能说整件事完成。若只剩需要用户批准或只有用户知道的信息，先做完其他能独立完成的部分，再写明还剩哪些事、卡在哪里、下一步是什么。"
      } else if plan_question(text) {
        // A new plan waits for the person; work already agreed does not.
        reminder_for(approved_left)
      } else {
        reminder_for(left)
      }
      sent = true
    }
  }
  {
    "engine": "mousecheck/moonbit",
    "decision": Json::string(decision),
    "reason": Json::string(reason),
    "changed": Json::boolean(changed),
    "armed": Json::boolean(armed),
    "sent": Json::boolean(sent),
    "offer": prop(turn, "offer"),
    "topic": prop(turn, "topic"),
    "filler": Json::boolean(kind == "filler"),
    "left": Json::Json(left),
    "assessment": fault,
    "stopped": Json::boolean(stopped),
    "subject": if kind == "filler" {
      prop(input, "subject")
    } else {
      Json::string(pending_object(text))
    },
    "recentId": Json::string(
      if role == "user" {
        if additions.length() == 1 {
          additions[0].id
        } else {
          ""
        }
      } else {
        str(input, "recentId")
      },
    ),
    "needsCorrection": Json::boolean(needs_correction),
    "rows": Json::array(rows.map(encode_row)),
  }
}

///|
#export_name("live")
pub fn live(raw : String) -> String {
  let input = @json.parse(raw) catch {
    _ => return "{\"decision\":\"invalid\"}"
  }
  advance(input).stringify()
}

///|
fn array_field(obj : Json, key : String) -> Array[Json] {
  if prop(obj, key) is Array(a) {
    a
  } else {
    []
  }
}

///|
/// A click is scoped to one conversation. A single explicit selection can
/// include an item opted out of automatic review. Bulk always respects opt-out.
fn requested_nudge(input : Json) -> Json {
  let sid = str(input, "sid")
  let selected = str(input, "selected")
  let entries : Array[String] = []
  let ids : Array[String] = []
  if sid != "" && !flag(input, "paused") {
    for item in array_field(input, "items") {
      let id = str(item, "id")
      if id == "" ||
        ids.contains(id) ||
        str(item, "sid") != sid ||
        flag(item, "done") ||
        flag(item, "cancelled") ||
        flag(item, "removed") ||
        (selected != "" && id != selected) ||
        (
          selected == "" &&
          (!flag(item, "follow", fallback=true) || flag(item, "held"))
        ) {
        continue
      }
      let title = sub(str(item, "title"), "[<>\\s]+", " ").trim().to_owned()
      if title != "" {
        entries.push(title)
        ids.push(id)
      }
    }
  }
  let reason = if entries.is_empty() { "" } else { reminder_for(entries) }
  {
    "engine": "mousecheck/moonbit",
    "reason": Json::string(reason),
    "ids": Json::array(ids.map(fn(id) { Json::string(id) })),
    "wait": Json::boolean(
      hold_reason(str(input, "text")) || plan_question(str(input, "text")),
    ),
  }
}

///|
extern "js" fn quiet_quotes(s : String, keep : String) -> String =
  #| (s, keep) => { const k = new Set(JSON.parse(keep)); const flat = x => x.replace(/[\p{P}\s]/gu, '').toLowerCase();
  #|   return s.replace(/「([^」\n]{1,80})」|“([^”\n]{1,80})”|『([^』\n]{1,80})』/gu, (m, a, b, c) => {
  #|     const inner = a ?? b ?? c; if (k.has(flat(inner))) return m;
  #|     const q = inner.replace(/通过|做好了|改好了|修好了|加好了|写好了|搞定了|弄好了|完成了|已完成|解决了|成功了|好了|已经|已/gu, w => [...w].join('\u200B') + '\u200B');
  #|     return q === inner ? m : m.replace(inner, q) }) }
