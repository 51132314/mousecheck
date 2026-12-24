///|
/// Short replies and feature requests in one chat, with a small memory of what
/// was just discussed: the assistant's last offer, the topic and subject of the
/// previous turn, the task a correction can refer to and the last feature.
/// Each memory lasts ten minutes and is used once. C# keeps the memory as an
/// opaque string per chat, applies the returned changes and redraws.

///|
let memory_life : Double = 600000.0

///|
fn remember(mem : Map[String, Json], key : String, value : String, at : Double) -> Unit {
  mem[key] = { "v": Json::string(value), "at": Json::number(at) }
}

///|
/// Take a remembered value out of the memory; stale values come back empty.
fn recall(mem : Map[String, Json], key : String, now : Double) -> (String, Double) {
  let entry = mem.get(key)
  mem.remove(key)
  match entry {
    Some(e) => {
      let at = match prop(e, "at") {
        Number(n, ..) => n
        _ => 0.0
      }
      if now - at < memory_life {
        (str(e, "v"), at)
      } else {
        ("", at)
      }
    }
    None => ("", 0.0)
  }
}

///|
fn is_bare_action(line : String) -> Bool {
  rx(
    line.trim().to_owned(),
    "^(?:(?:那|就|你|赶紧|快|直接|现在|继续|帮我|先|去|给我|请|赶快|赶忙|再|接着)\\s*)*(?:做|弄|改|加|搞|修|处理|优化|安排)(?:一下|一个|起来|下)?[吧呀啦啊哦呢嘛！!。 ]*$",
  )
}

///|
/// A task of this chat as C# reports it, including removed ones.
priv struct Item {
  id : String
  mut title : String
  original : String
  signature : String
  manual : Bool
  held : Bool
  mut done : Bool
  mut cancelled : Bool
  removed : Bool
  follow : Bool
}

///|
fn chat_items(input : Json) -> Array[Item] {
  array_field(input, "items").map(fn(t) {
    {
      id: str(t, "id"),
      title: str(t, "title"),
      original: str(t, "original"),
      signature: str(t, "signature"),
      manual: flag(t, "manual"),
      held: flag(t, "held"),
      done: flag(t, "done"),
      cancelled: flag(t, "cancelled"),
      removed: flag(t, "removed"),
      follow: flag(t, "follow", fallback=true),
    }
  })
}

///|
fn is_open(t : Item) -> Bool {
  !t.done && !t.cancelled && !t.removed
}

///|
fn followable(t : Item) -> Bool {
  is_open(t) && t.follow
}

///|
/// What adding a task does to the list, decided exactly as C# AddAuto will.
fn simulate_add(list : Array[Item], title : String, raw : String) -> Unit {
  if title.trim() == "" || raw.trim() == "" || is_bare_action(title) {
    return
  }
  let existing = list.map(fn(a) -> Json {
    {
      "id": Json::string(a.id),
      "title": Json::string(a.title),
      "original": Json::string(a.original),
      "signature": Json::string(a.signature),
      "removed": Json::boolean(a.removed),
      "held": Json::boolean(a.held),
      "manual": Json::boolean(a.manual),
      "closed": Json::boolean(a.cancelled || a.done),
    }
  })
  let verdict = admit({ "title": Json::string(title), "raw": Json::string(raw), "existing": Json::array(existing) })
  let named = str(verdict, "title")
  match str(verdict, "action") {
    "reopen" =>
      for a in list {
        if a.id == str(verdict, "id") {
          a.done = false
          a.cancelled = false
          a.title = named
        }
      }
    "insert" =>
      list.push({
        id: "",
        title: named.trim().to_owned(),
        original: raw,
        signature: flat_key(raw),
        manual: false,
        held: false,
        done: false,
        cancelled: false,
        removed: false,
        follow: true,
      })
    _ => ()
  }
}

///|
fn add_op(title : String, raw : String, original : String) -> Json {
  {
    "op": "add",
    "title": Json::string(title),
    "raw": Json::string(raw),
    "writer": "本机规则",
    "original": Json::string(original),
  }
}

///|
fn ignored_by_rule(input : Json, text : String) -> Bool {
  let low = text.to_lower()
  strings(input, "ignore").any(fn(w) { w != "" && low.contains(w.to_lower()) })
}

///|
/// A missing record, a feature request or "默认开启/关闭" after one.
fn feature_turn(input : Json, mem : Map[String, Json], now : Double, list : Array[Item]) -> Json? {
  let text = str(input, "text")
  let smart = flag(input, "smart")
  // The previous feature is used at most once, even when nothing matches.
  let prev = mem.get("feature")
  mem.remove("feature")
  let fresh = match prev {
    Some(e) =>
      match prop(e, "at") {
        Number(n, ..) => now - n < memory_life
        _ => false
      }
    None => false
  }
  if (smart && flag(input, "customGuide")) ||
    (!smart && (flag(input, "edited") || ignored_by_rule(input, text))) {
    return None
  }
  let seen = inspect_text({ "text": Json::string(text) })
  let bug = str(seen, "miss")
  if bug != "" {
    simulate_add(list, bug, text)
    let open = list.any(fn(t) { t.title == bug && is_open(t) })
    return Some({
      "handled": true,
      "ops": [{ "op": "add", "title": Json::string(bug), "raw": Json::string(text), "writer": "本机规则" }],
      "watching": if open { "add" } else { "" },
      "returned": Json::boolean(open),
      "save": true,
    })
  }
  let s = text.trim().trim_end(chars="。！!吧呀啊").to_owned()
  if rx(s, "^默认(?:开启|打开|启用|关闭|关掉|禁用)$") {
    if fresh && prev is Some(e) {
      let pid = str(e, "id")
      let ptitle = str(e, "v")
      let found = list.filter(fn(i) {
        (if pid != "" { i.id == pid } else { i.title == ptitle }) &&
        !i.done &&
        !i.cancelled &&
        !i.manual &&
        !i.removed
      })
      if found.length() > 0 {
        let task = if pid != "" { found[0] } else { found[found.length() - 1] }
        let title = sub(task.title, "（默认(?:开启|关闭)）$", "") +
          (if rx(s, "关闭|关掉|禁用") { "（默认关闭）" } else { "（默认开启）" })
        let original = sub(task.original, "\\n默认(?:开启|打开|启用|关闭|关掉|禁用)[\\s\\S]*$", "") +
          "\n" +
          text
        mem["feature"] = {
          "v": Json::string(title),
          "id": Json::string(task.id),
          "at": Json::number(now),
        }
        return Some({
          "handled": true,
          "ops": [
            {
              "op": "update",
              "id": Json::string(task.id),
              "title": Json::string(title),
              "original": Json::string(original),
            },
          ],
          "save": true,
        })
      }
    }
    return Some({ "handled": true })
  }
  let feature = str(seen, "feature")
  if (smart && feature != "每条待办可单独开关自动跟进") || feature == "" {
    return None
  }
  let before = list.map(fn(i) { i.id })
  simulate_add(list, feature, text)
  let found = list.filter(fn(i) {
    !i.done && !i.manual && !i.cancelled && !i.removed && i.title == feature
  })
  if found.length() > 0 {
    let last = found[found.length() - 1]
    if rx(feature, "启用|开关|开启|模式|自动|是否|提醒|选项") {
      // A task added just now has no id yet; it is found again by title.
      let id = if before.contains(last.id) { last.id } else { "" }
      mem["feature"] = { "v": Json::string(feature), "id": Json::string(id), "at": Json::number(now) }
    }
  }
  Some({
    "handled": true,
    "ops": [{ "op": "add", "title": Json::string(feature), "raw": Json::string(text), "writer": "本机规则" }],
    "watching": if found.length() > 0 { "add" } else { "" },
    "returned": Json::boolean(found.length() > 0),
    "save": true,
  })
}

///|
/// A short reply resolved against the remembered offer, topic or fault.
fn short_turn(input : Json, mem : Map[String, Json], now : Double, list : Array[Item]) -> Json {
  let user = flag(input, "user")
  let text = str(input, "text")
  let smart = flag(input, "smart")
  let (offered, offered_at) = recall(mem, "proposal", now)
  let filler = mem.get("filler") is Some(True)
  mem.remove("filler")
  let (topic, _) = recall(mem, "topic", now)
  let (recent_key, _) = if user { recall(mem, "fault", now) } else { ("", 0.0) }
  let not_mine : Json = { "handled": false }
  if (smart && flag(input, "customGuide")) || (!smart && flag(input, "edited")) {
    return not_mine
  }
  if user && !smart && ignored_by_rule(input, text) {
    return { "handled": true, "watching": "remove" }
  }
  let target = list.filter(fn(t) {
    recent_key != "" && t.id == recent_key && !t.manual && !t.held && !t.done && !t.cancelled && !t.removed
  })
  let intent = classify({
    "text": Json::string(text),
    "assistant": Json::boolean(!user),
    "offer": Json::string(offered),
    "filler": Json::boolean(filler),
    "topic": Json::string(topic),
    "recent": Json::string(if target.is_empty() { "" } else { target[0].title }),
    "scopes": Json::array(
      if target.is_empty() {
        []
      } else {
        list.filter(fn(t) { !t.cancelled && !t.removed }).map(fn(t) { Json::string(t.title) })
      },
    ),
  })
  let kind = str(intent, "kind")
  let mut subject = ""
  if kind != "filler" {
    let (prior, _) = recall(mem, "object", now)
    if !user && prior != "" {
      subject = prior
    }
    if str(intent, "subject") != "" {
      remember(mem, "object", str(intent, "subject"), now)
    }
  }
  if !user && str(intent, "topic") != "" {
    remember(mem, "topic", str(intent, "topic"), now)
  }
  let pending = str(intent, "offer")
  if pending != "" {
    remember(mem, "proposal", pending, if pending == offered { offered_at } else { now })
  }
  let base : Map[String, Json] = { "subject": Json::string(subject) }
  if !user {
    base["handled"] = false
    return Json::object(base)
  }
  if kind == "correct" && !target.is_empty() {
    let t = target[0]
    let title = str(intent, "correction")
    base["handled"] = true
    base["ops"] = [
      {
        "op": "update",
        "id": Json::string(t.id),
        "title": Json::string(title),
        "original": Json::string(t.original + "\n" + text),
        "sign": Json::string(flat_key(title)),
      },
    ]
    base["aimIds"] = [Json::string(t.id)]
    base["returned"] = true
    base["watching"] = if followable(t) { "add" } else { "" }
    base["save"] = true
    return Json::object(base)
  }
  if kind == "filler" || kind == "status" || kind == "question" {
    // Asking, reporting status or chatting keeps earlier unfinished tasks followed.
    if kind == "filler" && pending != "" {
      mem["filler"] = true
    }
    base["handled"] = true
    base["returned"] = true
    return Json::object(base)
  }
  if kind == "defects" && flag(inspect_text({ "text": Json::string(text) }), "specific") {
    base["handled"] = false
    return Json::object(base)
  }
  let bare = is_bare_action(text)
  if kind != "resume" && kind != "defects" && !bare {
    base["handled"] = false
    return Json::object(base)
  }
  let titles = strings(intent, "titles")
  let titles = if titles.is_empty() && bare && offered != "" { [offered] } else { titles }
  let active = flag(input, "active")
  for title in titles {
    // Keep the actual short reply for display, but deduplicate by its resolved subject.
    simulate_add(list, title, title)
  }
  let keep = list.any(fn(t) {
    followable(t) && !t.held && (titles.contains(t.title) || (titles.is_empty() && active))
  })
  base["handled"] = true
  base["returned"] = true
  base["ops"] = Json::array(titles.map(fn(t) { add_op(t, t, text) }))
  base["watching"] = if keep { "add" } else { "remove" }
  if titles.length() > 0 {
    base["aimTitles"] = Json::array(titles.map(Json::string))
    base["save"] = true
  } else if !active {
    base["note"] = {
      "title": "缺少明确的待办对象",
      "detail": "请说明要做的事。不会把单独的催促记成待办。",
    }
  }
  Json::object(base)
}

///|
fn load_memory(input : Json) -> Map[String, Json] {
  let parsed = @json.parse(str(input, "memory")) catch { _ => Json::null() }
  match parsed {
    Object(m) => m
    _ => Map([])
  }
}

///|
/// One user or assistant message. "path" tells C# which rule handled it.
fn turn(input : Json) -> Json {
  let now = match prop(input, "now") {
    Number(n, ..) => n
    _ => 0.0
  }
  let mem = load_memory(input)
  let list = chat_items(input)
  let result = if flag(input, "user") && flag(input, "feature") {
    match feature_turn(input, mem, now, list) {
      Some(done) => {
        // A feature request starts a new thread of thought.
        for key in ["object", "topic", "fault", "proposal"] {
          mem.remove(key)
        }
        let fields = match done {
          Object(m) => m
          _ => Map([])
        }
        fields["subject"] = ""
        fields["path"] = "feature"
        Json::object(fields)
      }
      None => short_turn(input, mem, now, list)
    }
  } else {
    short_turn(input, mem, now, list)
  }
  let fields = match result {
    Object(m) => m
    _ => Map([])
  }
  if !fields.contains("path") {
    fields["path"] = if flag(result, "handled") { "short" } else { "" }
  }
  if !fields.contains("ops") {
    fields["ops"] = []
  }
  fields["memory"] = Json::string(Json::object(mem).stringify())
  fields["engine"] = "mousecheck/moonbit"
  Json::object(fields)
}

///|
/// After a user message: the one new task it created becomes what a later
/// correction can refer to.
fn remember_edit(input : Json) -> Json {
  let now = match prop(input, "now") {
    Number(n, ..) => n
    _ => 0.0
  }
  let mem = load_memory(input)
  let before = strings(input, "before")
  let changed = chat_items(input).filter(fn(a) {
    is_open(a) && !a.manual && !a.held && !before.contains(a.id + a.title)
  })
  let changed = if changed.length() > 2 { changed[:2].to_owned() } else { changed }
  mem.remove("fault")
  if changed.length() == 1 {
    remember(mem, "fault", changed[0].id, now)
  }
  {
    "engine": "mousecheck/moonbit",
    "aimIds": Json::array(changed.map(fn(a) { Json::string(a.id) })),
    "memory": Json::string(Json::object(mem).stringify()),
  }
}

///|
/// A user message handled by the conservative live rules: the list changes
/// it implies, skipping tasks the user wrote or put on hold.
fn capture(input : Json) -> Json {
  let text = str(input, "text")
  let before = decode_rows(input)
  let out = advance({ "role": "user", "text": Json::string(text), "rows": prop(input, "rows"), "conservative": true })
  if !flag(out, "changed") {
    return { "engine": "mousecheck/moonbit", "changed": false, "ops": [] }
  }
  let short = text.length() <= 240 && !text.contains("\n")
  let ops : Array[Json] = []
  for r in array_field(out, "rows") {
    let id = str(r, "id")
    let title = str(r, "title")
    match before.search_by(fn(b) { b.id == id }) {
      None =>
        ops.push({
          "op": "add",
          "title": Json::string(title),
          "raw": Json::string(title),
          "writer": "本机规则",
          "original": Json::string(if short { text } else { title }),
        })
      Some(i) => {
        let old = before[i]
        if old.manual || old.held {
          continue
        }
        if str(r, "status") == "cancelled" {
          ops.push({ "op": "update", "id": Json::string(id), "cancelled": true })
        } else if old.task.title != title {
          ops.push({
            "op": "update",
            "id": Json::string(id),
            "title": Json::string(title),
            "original": Json::string(text),
            "sign": Json::string(flat_key(text)),
          })
        }
      }
    }
  }
  { "engine": "mousecheck/moonbit", "changed": true, "ops": Json::array(ops) }
}

///|
/// A plan from intake or the smart model, as list changes. Tasks the user
/// wrote or put on hold are never renamed or cancelled.
fn plan_ops(input : Json) -> Json {
  let rows = decode_rows(input)
  let writer = if str(input, "writer") == "" { "本机规则" } else { str(input, "writer") }
  let ops : Array[Json] = []
  for op in array_field(input, "plan") {
    let title = str(op, "title")
    let source = str(op, "source")
    let action = str(op, "action")
    if action == "add" {
      ops.push({ "op": "add", "title": Json::string(title), "raw": Json::string(source), "writer": Json::string(writer) })
      continue
    }
    let id = str(op, "id")
    match rows.search_by(fn(r) { r.id == id }) {
      Some(i) if !rows[i].manual && !rows[i].held =>
        if action == "cancel" {
          ops.push({ "op": "update", "id": Json::string(id), "cancelled": true })
        } else if action == "rename" {
          ops.push({
            "op": "update",
            "id": Json::string(id),
            "title": Json::string(title),
            "original": Json::string(source),
            "sign": Json::string(flat_key(source)),
          })
        }
      _ => ()
    }
  }
  { "engine": "mousecheck/moonbit", "ops": Json::array(ops) }
}

///|
/// Which conversations keep follow-up across a restart: those being followed
/// now that still have an unfinished, followed task that is not on hold, and
/// that are not paused or hidden. Chats stopped with 停 are not followed, so
/// they stay stopped.
fn kept_watch(input : Json) -> Json {
  let blocked = strings(input, "blocked")
  let rows = array_field(input, "items")
  let keep = strings(input, "watching").filter(fn(sid) {
    sid != "" &&
    !blocked.contains(sid) &&
    rows.any(fn(t) {
      str(t, "sid") == sid &&
      !flag(t, "done") &&
      !flag(t, "cancelled") &&
      !flag(t, "removed") &&
      flag(t, "follow", fallback=true) &&
      !flag(t, "held")
    })
  })
  { "engine": "mousecheck/moonbit", "keep": Json::array(keep.map(Json::string)) }
}
