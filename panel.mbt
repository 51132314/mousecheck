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
fn card(raw : Json, allowed~ : Bool = true) -> Json {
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
    "showNudge": Json::boolean(
      allowed &&
      str(raw, "sid") != "" &&
      !done &&
      !cancelled &&
      !flag(raw, "removed"),
    ),
    "followLabel": Json::string(
      if flag(raw, "follow", fallback=true) {
        "关闭自动跟进"
      } else {
        "开启自动跟进"
      },
    ),
    "followHint": Json::string(
      if str(raw, "sid") == "" {
        "关联对话后才可催办"
      } else if flag(raw, "follow", fallback=true) {
        "遗漏时提醒 AI 补做"
      } else {
        "保留待办和完成核对，遗漏时不催办"
      },
    ),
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
  let paused = strings(input, "paused")
  let hidden = strings(input, "hidden")
  let waiting = strings(input, "waiting")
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
    let available = id != "" &&
      !paused.contains(id) &&
      !hidden.contains(id) &&
      !waiting.contains(id)
    let count = group.finished.length()
    // Finished and cancelled tasks fold away together.
    let closed = count + group.cancelled.length()
    let reveal = done_open.contains(id)
    if reveal && closed > 0 {
      keep.push(id)
    }
    if show && has_named {
      let active = id != "" && id == current
      let collapsed = folded.contains(id)
      nodes.push({
        "kind": "heading",
        "canNudge": Json::boolean(
          available &&
          group.pending.any(fn(it) {
            flag(it, "follow", fallback=true) && !flag(it, "held")
          }),
        ),
        "menu": group_options(
          id,
          paused.contains(id),
          hidden.contains(id),
          group.pending.length() + group.cancelled.length() + count > 0,
          "",
        ),
        "stateLabel": Json::string(
          if paused.contains(id) {
            "已暂停 · "
          } else {
            ""
          },
        ),
        "pinLabel": Json::string(
          if pins.contains(id) {
            "取消置顶"
          } else {
            "置顶这组待办"
          },
        ),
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
    let dropped = group.cancelled.length()
    for tier in [group.pending, group.finished, group.cancelled] {
      if tier.length() == 0 {
        continue
      }
      let first_closed = (flag(tier[0], "done") && count > 0) ||
        (flag(tier[0], "cancelled") && count == 0)
      if first_closed {
        let text = if count > 0 && dropped > 0 {
          "已完成 " +
          count.to_string() +
          " 项 · 已取消 " +
          dropped.to_string() +
          " 项"
        } else if count > 0 {
          "已完成 " + count.to_string() + " 项"
        } else {
          "已取消 " + dropped.to_string() + " 项"
        }
        nodes.push({
          "kind": "completed",
          "sid": Json::string(id),
          "text": Json::string(text),
          "open": Json::boolean(reveal),
        })
      }
      if tier.length() > 0 &&
        !flag(tier[0], "done") &&
        !flag(tier[0], "cancelled") {
        ()
      } else if !reveal {
        continue
      }
      for t in tier {
        if writing && editing != "" && editing == str(t, "id") {
          nodes.push({ "kind": "editor" })
        } else {
          nodes.push(card(t, allowed=available))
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

///|
/// Both the floating list and the manager use the same available actions.
/// Request the decision again at click time to handle stale menus safely.
fn group_options(
  sid : String,
  paused : Bool,
  hidden : Bool,
  populated : Bool,
  action : String,
) -> Json {
  let toggle = if sid == "" { "" } else if paused { "resume" } else { "pause" }
  let can_delete = populated && !hidden
  let remove = action == "delete" && can_delete
  let allowed = remove || (action != "" && action == toggle)
  let confirm = if remove {
    "group"
  } else if allowed && action == "pause" {
    "pause"
  } else {
    ""
  }
  let note = match confirm {
    "group" =>
      "将删除全部 {count} 项，无法撤销。" +
      (if paused {
        "记录仍会暂停，可在管理中恢复。"
      } else {
        "有新要求时会重新显示。"
      })
    "pause" =>
      "保留已有待办。暂停期间不记录，恢复后不补读。"
    _ => ""
  }
  {
    "engine": "mousecheck/moonbit",
    "toggle": Json::string(toggle),
    "label": Json::string(
      if paused {
        "继续记录该窗口"
      } else {
        "暂停记录该窗口"
      },
    ),
    "canDelete": Json::boolean(can_delete),
    "canRename": Json::boolean(sid != ""),
    "allowed": Json::boolean(allowed),
    "confirm": Json::string(confirm),
    "note": Json::string(note),
    "remove": Json::boolean(remove),
    "paused": Json::boolean(
      if allowed && !remove {
        action == "pause"
      } else {
        paused
      },
    ),
    "hidden": Json::boolean(
      if remove {
        sid != ""
      } else if allowed && action == "resume" {
        false
      } else {
        hidden
      },
    ),
  }
}

///|
fn progress_view(input : Json) -> Json {
  let mut done = 0
  let mut pending = 0
  let mut cancelled = 0
  for item in array_field(input, "items") {
    if flag(item, "removed") {
      continue
    }
    if flag(item, "cancelled") {
      cancelled += 1
    } else if flag(item, "done") {
      done += 1
    } else {
      pending += 1
    }
  }
  let processed = done + cancelled
  let total = pending + processed
  let percent = if total == 0 {
    0
  } else {
    let q = processed * 100 / total
    let r = processed * 100 % total * 2
    if r > total || (r == total && q % 2 == 1) {
      q + 1
    } else {
      q
    }
  }
  {
    "engine": "mousecheck/moonbit",
    "label": Json::string(
      "已处理  " + processed.to_string() + " / " + total.to_string(),
    ),
    "percent": Json::string(percent.to_string() + "%"),
    "processed": Json::string(processed.to_string()),
    "remaining": Json::string(
      if total == 0 {
        "1"
      } else {
        pending.to_string()
      },
    ),
    "types": ["已完成", "待办", "已取消"],
    "counts": Json::Json([
      done.to_string(),
      pending.to_string(),
      cancelled.to_string(),
    ]),
  }
}
