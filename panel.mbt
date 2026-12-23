///|
/// The desktop shell sends the current snapshot and draws this ordered view.
/// The plan uses opaque session and item IDs, never platform window handles.
priv struct Section {
  pending : Array[Json]
  cancelled : Array[Json]
  finished : Array[Json]
}

///|
fn section() -> Section {
  { pending: [], cancelled: [], finished: [], }
}

///|
fn strings(input : Json, field : String) -> Array[String] {
  let out : Array[String] = []
  for el in array_field(input, field) {
    if el is String(s) {
      out.push(s)
    }
  }
  out
}

///|
fn card(raw : Json) -> Json {
  let done = flag(raw, "done")
  let cancelled = flag(raw, "cancelled")
  let opened = flag(raw, "expanded")
  let name = str(raw, "title")
  let original = str(raw, "original")
  let proof = str(raw, "proof")
  let mut label = name
  if opened {
    if original != "" && original != name {
      label = label + "\n原话 · " + original
    }
    if done && proof != "" {
      label = label + "\n完成依据 · " + proof
    }
  } else if cancelled {
    label = "已取消 · " + name
  }
  let icon = if done { "tick" } else if cancelled { "cross" } else { "circle" }
  {
    "kind": "card",
    "id": prop(raw, "id"),
    "text": Json::string(label),
    "record": Json::string(record_line(raw)),
    "icon": Json::string(icon),
    "expanded": Json::boolean(opened),
    "strike": Json::boolean(done || cancelled),
    "showFollow": Json::boolean(opened && !done && !cancelled),
    "checkLabel": Json::string(
      if done || cancelled {
        "恢复待办"
      } else {
        "标为完成"
      },
    ),
    "expandLabel": Json::string(
      if opened {
        "收起全文"
      } else {
        "展开全文"
      },
    ),
  }
}

///|
fn panel(input : Json) -> Json {
  let by_id : Map[String, Section] = Map([])
  let order : Array[String] = []
  let current = str(input, "current")
  let show = flag(input, "headings", fallback=true)
  let writing = flag(input, "writing")
  let editing = str(input, "editing")
  let pins = strings(input, "pins")
  let folded = strings(input, "folded")
  let done_open = strings(input, "doneOpen")
  let mut left = 0
  let mut total = 0
  let mut has_named = false
  for t in array_field(input, "items") {
    if flag(t, "removed") {
      continue
    }
    let id = str(t, "sid")
    if id != "" {
      has_named = true
    }
    if !by_id.contains(id) {
      order.push(id)
      by_id[id] = section()
    }
    let group = by_id[id]
    total += 1
    if flag(t, "done") {
      group.finished.push(t)
    } else if flag(t, "cancelled") {
      group.cancelled.push(t)
    } else {
      group.pending.push(t)
      left += 1
    }
  }
  if current != "" && show && !by_id.contains(current) {
    by_id[current] = section()
    order.push(current)
    has_named = true
  }
  // Preserve first appearance within each tier. A pin takes precedence over focus.
  let ordered : Array[String] = []
  for id in pins {
    if by_id.contains(id) && !ordered.contains(id) {
      ordered.push(id)
    }
  }
  if current != "" && by_id.contains(current) && !ordered.contains(current) {
    ordered.push(current)
  }
  for active in [true, false] {
    for id in order {
      if (by_id[id].pending.length() > 0) == active && !ordered.contains(id) {
        ordered.push(id)
      }
    }
  }
  let nodes : Array[Json] = []
  let keep : Array[String] = []
  if writing && editing == "" {
    nodes.push({ "kind": "editor" })
  }
  for id in ordered {
    let group = by_id[id]
    let count = group.finished.length()
    let reveal = done_open.contains(id)
    if reveal && count > 0 {
      keep.push(id)
    }
    if show && has_named {
      let active = id != "" && id == current
      let collapsed = folded.contains(id)
      nodes.push({
        "kind": "heading",
        "sid": Json::string(id),
        "pinned": Json::boolean(pins.contains(id)),
        "current": Json::boolean(active),
        "folded": Json::boolean(collapsed),
        "tag": Json::string(if active { "当前" } else { "选中" }),
        "prefix": Json::string(if collapsed { "▸  " } else { "▾  " }),
        "count": Json::string(group.pending.length().to_string()),
      })
      if collapsed {
        continue
      }
    }
    for tier in [group.pending, group.cancelled, group.finished] {
      if tier.length() == 0 {
        continue
      }
      if flag(tier[0], "done") {
        nodes.push({
          "kind": "completed",
          "sid": Json::string(id),
          "text": Json::string("已完成 " + count.to_string() + " 项"),
          "open": Json::boolean(reveal),
        })
        if !reveal {
          continue
        }
      }
      for t in tier {
        if writing && editing != "" && editing == str(t, "id") {
          nodes.push({ "kind": "editor" })
        } else {
          nodes.push(card(t))
        }
      }
    }
  }
  if total == 0 && !writing {
    nodes.push({
      "kind": "empty",
      "connect": Json::boolean(current == "" && flag(input, "connect")),
    })
  }
  let status = if flag(input, "undo") {
    "已删除  ·  点此撤销"
  } else if total == 0 {
    "等待新任务"
  } else if writing {
    ""
  } else if left == 0 {
    "都处理好啦"
  } else {
    "已处理 " + (total - left).to_string() + " / " + total.to_string()
  }
  {
    "engine": "mousecheck/moonbit",
    "nodes": Json::array(nodes),
    "doneOpen": Json::Json(keep),
    "count": Json::string(left.to_string()),
    "status": Json::string(status),
    "mode": Json::string(
      if flag(input, "smart") {
        "智能 ⇄"
      } else {
        "普通 ⇄"
      },
    ),
  }
}

///|
/// Toggle panels and pins without reordering unrelated conversations.
fn panel_action(input : Json) -> Json {
  let action = str(input, "action")
  let key = str(input, "key")
  let previous = strings(input, "values")
  let result : Array[String] = []
  if action == "toggle" && !previous.contains(key) {
    result.push(key)
  }
  for value in previous {
    if value != key {
      result.push(value)
    }
  }
  { "engine": "mousecheck/moonbit", "values": Json::Json(result) }
}

///|
/// Interactive edits are distinct from automatic model proposals.
fn edit_card(req : Json) -> Json {
  let op = str(req, "action")
  let mut done = flag(req, "done")
  let mut manual = flag(req, "manual")
  let mut held = flag(req, "held")
  let mut follow = flag(req, "follow", fallback=true)
  let mut removed = flag(req, "removed")
  let mut cancelled = flag(req, "cancelled")
  let mut title = str(req, "title")
  let mut proof = str(req, "proof")
  if op == "restore" {
    removed = false
  } else if !removed {
    match op {
      "delete" => removed = true
      "toggle" => {
        done = !cancelled && !done
        cancelled = false
        proof = ""
        held = !done
        manual = true
      }
      "follow" => if !done && !cancelled { follow = !follow }
      "rename" => {
        let name = str(req, "value").trim().to_owned()
        if name != "" && name != title {
          title = name
          proof = ""
          manual = true
        }
      }
      _ => ()
    }
  }
  {
    "engine": "mousecheck/moonbit",
    "done": Json::boolean(done),
    "held": Json::boolean(held),
    "removed": Json::boolean(removed),
    "manual": Json::boolean(manual),
    "cancelled": Json::boolean(cancelled),
    "follow": Json::boolean(follow),
    "title": Json::string(title),
    "proof": Json::string(proof),
  }
}

///|
fn pasted_items(input : Json) -> Json {
  let rows : Array[Json] = []
  for raw in str(input, "text").replace_all(old="\r", new="\n").split("\n") {
    let mut name = raw.trim().to_owned()
    let mut done = false
    for
      marker in [
        "已完成", "已做好", "完成了", "完成：", "完成:", "[x]",
      ] {
      if name.has_prefix(marker) {
        done = true
        name = name.replace(old=marker, new="").trim(chars=":： ").to_owned()
        break
      }
    }
    if !done {
      for marker in ["- ", "* ", "[ ] "] {
        if name.has_prefix(marker) {
          name = name.replace(old=marker, new="").trim().to_owned()
          break
        }
      }
    }
    if name != "" {
      rows.push({ "title": Json::string(name), "done": Json::boolean(done) })
    }
  }
  { "engine": "mousecheck/moonbit", "rows": Json::array(rows) }
}
