///|
/// Short replies and feature requests in one chat, with a small memory of what
/// was just discussed: the assistant's last offer, the topic and subject of the
/// previous turn, the task a correction can refer to and the last feature.
/// Each memory lasts ten minutes and is used once. C# keeps the memory as an
/// opaque string per chat, applies the returned changes and redraws.

///|
let memory_life : Double = 600000.0

///|
fn remember(
  mem : Map[String, Json],
  key : String,
  value : String,
  at : Double,
) -> Unit {
  mem[key] = { "v": Json::string(value), "at": Json::number(at) }
}

///|
/// Read a remembered value and leave it for later turns (code definitions
/// last across replies).
fn peek(mem : Map[String, Json], key : String, now : Double) -> String {
  match mem.get(key) {
    Some(e) => {
      let at = match prop(e, "at") {
        Number(n, ..) => n
        _ => 0.0
      }
      if now - at < memory_life * 6.0 {
        str(e, "v")
      } else {
        ""
      }
    }
    None => ""
  }
}

///|
/// Take a remembered value out of the memory; stale values come back empty.
fn recall(
  mem : Map[String, Json],
  key : String,
  now : Double,
) -> (String, Double) {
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
    "^(?:(?:那|就|你|赶紧|快|直接|现在|继续|帮我|先|去|给我|请|赶快|赶忙|再|接着|要)\\s*)*(?:做|弄|改|加|搞|修|处理|优化|安排)(?:一下|一个|起来|下)?[吧呀啦啊哦呢嘛！!。 ]*$",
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
  let verdict = admit({
    "title": Json::string(title),
    "raw": Json::string(raw),
    "existing": Json::array(existing),
  })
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
fn feature_turn(
  input : Json,
  mem : Map[String, Json],
  now : Double,
  list : Array[Item],
) -> Json? {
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
      "ops": [
        {
          "op": "add",
          "title": Json::string(bug),
          "raw": Json::string(text),
          "writer": "本机规则",
        },
      ],
      "watching": if open {
        "add"
      } else {
        ""
      },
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
          (if rx(s, "关闭|关掉|禁用") {
            "（默认关闭）"
          } else {
            "（默认开启）"
          })
        let original = sub(
            task.original,
            "\\n默认(?:开启|打开|启用|关闭|关掉|禁用)[\\s\\S]*$",
            "",
          ) +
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
  if (smart && feature != "每条待办可单独开关自动跟进") ||
    feature == "" {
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
      mem["feature"] = {
        "v": Json::string(feature),
        "id": Json::string(id),
        "at": Json::number(now),
      }
    }
  }
  Some({
    "handled": true,
    "ops": [
      {
        "op": "add",
        "title": Json::string(feature),
        "raw": Json::string(text),
        "writer": "本机规则",
      },
    ],
    "watching": if found.length() > 0 {
      "add"
    } else {
      ""
    },
    "returned": Json::boolean(found.length() > 0),
    "save": true,
  })
}

///|
/// A short reply resolved against the remembered offer, topic or fault.
fn short_turn(
  input : Json,
  mem : Map[String, Json],
  now : Double,
  list : Array[Item],
) -> Json {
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
  let (listed, _) = recall(mem, "options", now)
  let (choosing, _) = recall(mem, "choosing", now)
  let (asked, _) = recall(mem, "asked", now)
  let (problems, _) = recall(mem, "problems", now)
  let (problems_from, _) = recall(mem, "problems_from", now)
  let (asked_from, _) = recall(mem, "asked_from", now)
  // What the work was, as the assistant put it, kept with the person's yes.
  let with_context = fn(from : String) {
    if from == "" {
      text
    } else {
      "AI：" + from + "\n你：" + text
    }
  }
  // 「都做」 picks every listed option only when the reply asks to choose
  // among them; after a list that only explains, it agrees to what was asked.
  let all_of_list = listed != "" && choosing == "1"
  let per_code = if user { per_code_reply(text, mem, now) } else { [] }
  // 「自检通过了 都做」「测完了 可以」: a report first, then the yes.
  let yes = after_report(text)
  // The person's last message, for a correction of it in this one.
  // Taken only when the person speaks: the assistant's reply in between
  // leaves it for the correction.
  let (said_before, _) = if user {
    recall(mem, "last_user", now)
  } else {
    ("", 0.0)
  }
  if user {
    remember(mem, "last_user", text, now)
  }
  // 「也不是说不算没做完 就是不要催」 corrects the message before it:
  // 「你给出方案不算没做完吧？」 becomes 「给出方案不要催」. An open task made
  // from that message is renamed; otherwise the corrected wish is recorded.
  // The same correction sent again was read the first time.
  if user &&
    said_before != "" &&
    flat_key(said_before) == flat_key(text) &&
    rx(
      text.trim().to_owned(),
      "^(?:也|其实|我)?(?:不是说|不是).{1,24}?[，,\\s]+(?:就是|而是|是|我是说)",
    ) {
    return {
      "handled": true,
      "subject": "",
      "ops": [],
      "watching": "",
      "returned": true,
      "save": true,
    }
  }
  if user {
    match correction_of(said_before, text) {
      Some(title) => {
        let was = list.filter(fn(t) {
          is_open(t) &&
          !t.manual &&
          !t.held &&
          t.original.contains(said_before) &&
          said_before != ""
        })
        let ops : Array[Json] = if was.length() == 1 {
          [
            {
              "op": "update",
              "id": Json::string(was[0].id),
              "title": Json::string(title),
              "original": Json::string(was[0].original + "\n" + text),
              "sign": Json::string(flat_key(title)),
            },
          ]
        } else {
          simulate_add(list, title, title)
          [add_op(title, title, said_before + "\n" + text)]
        }
        return {
          "handled": true,
          "subject": "",
          "ops": Json::array(ops),
          "aimTitles": [Json::string(title)],
          "watching": "add",
          "returned": true,
          "save": true,
        }
      }
      None => ()
    }
  }
  if !user {
    let found = listed_options(text)
    if found.length() >= 2 {
      remember(mem, "options", found.join("\n"), now)
      remember(
        mem,
        "choosing",
        if offers_choice(text, found.length()) {
          "1"
        } else {
          ""
        },
        now,
      )
    }
    // Problems the reply found are what a bare 「修」 next refers to; a new
    // reply without any clears them.
    remember(mem, "problems", found_problems(text).join("\n"), now)
    remember(mem, "problems_from", proposal_context(text), now)
    let labels = parse_labels(peek(mem, "code_labels", now))
    for pair in code_definitions(text) {
      labels[pair.0] = pair.1
    }
    remember(mem, "code_labels", labels_json(labels), now)
    let asked_codes = closing_codes(text).filter(fn(c) { labels.contains(c) })
    remember(mem, "asked_codes", asked_codes.join(","), now)
    let agreed = asked_actions(text, labels~)
    if agreed.length() > 0 || asked_codes.length() > 0 {
      remember(mem, "asked", agreed.join("\n"), now)
      remember(mem, "asked_from", proposal_context(text), now)
    }
  } else if asked == "" && problems != "" && leading_yes(text) {
    // 「那你修吧 你有按照比赛规则做吗」 after 「还有个小毛病：……」: the problem
    // is repaired; the rest of the message is still read.
    let titles = problems.split("\n").map(fn(t) { t.to_owned() }).collect()
    for title in titles {
      simulate_add(list, title, title)
    }
    return {
      "handled": false,
      "subject": "",
      "ops": Json::array(
        titles.map(fn(t) { add_op(t, t, with_context(problems_from)) }),
      ),
      "aimTitles": Json::array(titles.map(Json::string)),
      "watching": "add",
      "returned": true,
      "save": true,
    }
  } else if per_code.length() > 0 {
    // 「k1：每条分开记 l：……也加进去 m：……另外一部分通过 没提到的通过」
    let titles = per_code
    for title in titles {
      simulate_add(list, title, title)
    }
    return {
      "handled": true,
      "subject": "",
      "ops": Json::array(
        titles.map(fn(t) { add_op(t, t, with_context(asked_from)) }),
      ),
      "aimTitles": Json::array(titles.map(Json::string)),
      "watching": "add",
      "returned": true,
      "save": true,
    }
  } else if asked != "" &&
    (
      bare_yes(yes) ||
      leading_yes(yes) ||
      (
      // 「都做」 picks every listed option when there is a list; otherwise it
      // agrees to everything asked, when any number it states fits.
        !all_of_list &&
        all_yes(yes) >= 0 &&
        (all_yes(yes) == 0 || all_yes(yes) == asked.split("\n").count())
      )
    ) {
    // A short yes records what was asked, or what the reply recommended.
    let titles = asked.split("\n").map(fn(t) { t.to_owned() }).collect()
    for title in titles {
      simulate_add(list, title, title)
    }
    return {
      "handled": false,
      "subject": "",
      "ops": Json::array(
        titles.map(fn(t) { add_op(t, t, with_context(asked_from)) }),
      ),
      "aimTitles": Json::array(titles.map(Json::string)),
      "watching": "add",
      "returned": true,
      "save": true,
    }
  } else if listed != "" && (all_of_list || all_yes(yes) < 0) {
    match
      pick_options(
        yes,
        listed.split("\n").map(fn(s) { s.to_owned() }).collect(),
      ) {
      Some(chosen) if chosen.length() > 0 => {
        // A pick adds the chosen options; the rest of the message is still read.
        for title in chosen {
          simulate_add(list, title, title)
        }
        return {
          "handled": false,
          "subject": "",
          "ops": Json::array(chosen.map(fn(c) { add_op(c, c, text) })),
          "aimTitles": Json::array(chosen.map(Json::string)),
          "watching": "add",
          "returned": true,
          "save": true,
        }
      }
      _ => ()
    }
  }
  let target = list.filter(fn(t) {
    recent_key != "" &&
    t.id == recent_key &&
    !t.manual &&
    !t.held &&
    !t.done &&
    !t.cancelled &&
    !t.removed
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
        list
        .filter(fn(t) { !t.cancelled && !t.removed })
        .map(fn(t) { Json::string(t.title) })
      },
    ),
  })
  let kind = str(intent, "kind")
  let mut subject = ""
  // What the assistant's reply was about (「搜索框加好了」 → 搜索框), for a
  // 「这个」 in the person's next message.
  let (reply_thing, _) = recall(mem, "reply_thing", now)
  if !user {
    remember(mem, "reply_thing", thing_of_reply(text), now)
  } else if reply_thing != "" && rx(text, "这个|那个|它") {
    subject = reply_thing
  }
  if kind != "filler" {
    let (prior, _) = recall(mem, "object", now)
    if !user && prior != "" {
      subject = prior
    }
    if user && subject != "" {
      remember(mem, "object", subject, now)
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
    remember(
      mem,
      "proposal",
      pending,
      if pending == offered {
        offered_at
      } else {
        now
      },
    )
  }
  if !user && pending == "" {
    // A stated cause makes the repair the thing a bare 「修一下」 refers to.
    let repair = repair_after_cause(text, list)
    if repair != "" {
      remember(mem, "proposal", repair, now)
    }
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
  if kind == "defects" &&
    flag(inspect_text({ "text": Json::string(text) }), "specific") {
    base["handled"] = false
    return Json::object(base)
  }
  let bare = is_bare_action(text)
  if kind != "resume" && kind != "defects" && !bare {
    base["handled"] = false
    return Json::object(base)
  }
  let titles = strings(intent, "titles")
  let titles = if titles.is_empty() && bare && offered != "" {
    [offered]
  } else {
    titles
  }
  // 「刚才核对时发现一个问题：……」 then 「修」: each problem becomes a repair.
  let from_problems = titles.is_empty() && bare && problems != ""
  let titles = if from_problems {
    problems.split("\n").map(fn(t) { t.to_owned() }).collect()
  } else {
    titles
  }
  let active = flag(input, "active")
  for title in titles {
    // Keep the actual short reply for display, but deduplicate by its resolved subject.
    simulate_add(list, title, title)
  }
  let keep = list.any(fn(t) {
    followable(t) &&
    !t.held &&
    (titles.contains(t.title) || (titles.is_empty() && active))
  })
  base["handled"] = true
  base["returned"] = true
  base["ops"] = Json::array(
    titles.map(fn(t) {
      add_op(
        t,
        t,
        if from_problems {
          with_context(problems_from)
        } else {
          text
        },
      )
    }),
  )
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
/// After the assistant states the cause of an open investigation, the repair
/// it leads to: 「排查待办未自动勾选」 gives 「修复待办未自动勾选」.
fn repair_after_cause(text : String, list : Array[Item]) -> String {
  let proof = cause_stated(text)
  if proof == "" {
    return ""
  }
  let probes = list.filter(fn(t) {
    is_open(t) && !t.manual && !t.held && investigation(t.title)
  })
  let what = fn(t : Item) {
    let w = sub(
      t.title,
      "^(?:排查|查明|查清|查一下|查查|查找|找出|分析|调查)",
      "",
    )
    // 「查一下按钮为什么被挡住」 → 「按钮被挡住」.
    sub(
      sub(w, "^(?:一下)?|为什么|为啥|怎么会|咋会", ""),
      "(?:的)?原因$",
      "",
    )
    .trim()
    .to_owned()
  }
  let named = probes.filter(fn(t) {
    let w = flat_key(what(t))
    w.length() >= 2 && flat_key(proof).contains(w)
  })
  let picked = if named.length() == 1 {
    named[0]
  } else if probes.length() == 1 {
    probes[0]
  } else {
    return ""
  }
  let w = what(picked)
  if w.length() < 2 {
    ""
  } else {
    "修复" + w
  }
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
  let user = flag(input, "user")
  let text = str(input, "text")
  // The default local rules read hands-off rules about files and what the
  // assistant says it changed; the model does in smart mode.
  let plain = !flag(input, "smart") && !flag(input, "edited")
  let said_before = match mem.get("last_user") {
    Some(e) if user && plain =>
      match prop(e, "at") {
        Number(n, ..) if now - n < memory_life => str(e, "v")
        _ => ""
      }
    _ => ""
  }
  let files = if user && plain {
    file_turn(text, said_before, mem, now, list)
  } else {
    None
  }
  let result = if files is Some(r) && flag(r, "handled") {
    remember(mem, "last_user", text, now)
    r
  } else if user && flag(input, "feature") {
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
  let extra : Array[Json] = match files {
    Some(r) if !flag(r, "handled") => array_field(r, "ops")
    _ => if !user && plain { file_reply(text, mem, now, list) } else { [] }
  }
  if extra.length() > 0 {
    fields["ops"] = Json::array(
      array_field(Json::object(fields), "ops") + extra,
    )
    let aims = extra
      .map(fn(o) { Json::string(str(o, "title")) })
      .filter(fn(t) { t != Json::string("") })
    if aims.length() > 0 &&
      !(fields.get("aimTitles") is Some(Array(a)) && a.length() > 0) {
      fields["aimTitles"] = Json::array(aims)
    }
    fields["watching"] = "add"
    fields["save"] = true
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
  let changed = if changed.length() > 2 {
    changed[:2].to_owned()
  } else {
    changed
  }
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
  let out = advance({
    "role": "user",
    "text": Json::string(text),
    "rows": prop(input, "rows"),
    "conservative": true,
  })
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
  let writer = if str(input, "writer") == "" {
    "本机规则"
  } else {
    str(input, "writer")
  }
  let ops : Array[Json] = []
  for op in array_field(input, "plan") {
    let title = str(op, "title")
    let source = str(op, "source")
    let action = str(op, "action")
    if action == "add" {
      ops.push({
        "op": "add",
        "title": Json::string(title),
        "raw": Json::string(source),
        "writer": Json::string(writer),
      })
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
  {
    "engine": "mousecheck/moonbit",
    "keep": Json::array(keep.map(Json::string)),
  }
}

///|
/// The action one question asks permission for, or "" when it is vague.
fn permission_action(last : String) -> String {
  // 「要按上面这样推送并发布 v1.0.0 吗？」「要把导出改成 CSV 吗？」 ask too,
  // without 我.
  let m = captures(
    last, "(?:要我|要不要我?|需要我|要不我|^要(?=按|照|把|给|在|先|再|一起|顺便|推送|发布|提交|打包|上传|部署|合并|更新|改|修|加|删|写|换|装|挂|放))(.{2,80}?)(?:吗|么)?[？?]\\s*$",
  )
  if m.length() < 2 {
    return thing_question(last)
  }
  // 「README 里那一节，要不要也补上这批说法？」: the place before the question
  // says where; it stays in the title.
  let place = captures(
    last, "^(.{2,40}?)[，,]\\s*(?:要我|要不要我?|需要我|要不我)",
  )
  let place = if place.length() > 1 {
    let raw = sub(place[1], "\\*\\*", "").trim(chars=" ，,").to_owned()
    // 「README 里「普通模式认得的说法」那一节」 reads 「README「普通模式认得的说法」
    // 一节」; without a quoted name the words stay as they are.
    let p = if raw.contains("「") {
      sub(
        sub(raw, "\\s*(?:里|中|上)\\s*(?=「)", ""),
        "(?:那|这)(?=一?(?:节|段|部分|页|处))",
        "",
      )
    } else {
      raw
    }
    if rx(
        p, "(?:里|中|上|下|一节|节|一段|部分|页|页面|文件|那里|这里|那边|这边)$",
      ) &&
      !rx(
        p, "^(?:那|那么|好|好的|另外|还有|然后|如果|假如|这样|那样|按|照|就|对了|顺便|最后)|[我你？?]|的话$|(?:之后|以后)$",
      ) {
      p
    } else {
      ""
    }
  } else {
    ""
  }
  // 「按上面的修法，把导出改成 CSV」: the reference before the comma is skipped,
  // so the action after it decides. Quote marks stay, so examples read apart.
  let title = sub(m[1], "[（(][^）)]*[）)]|\\*\\*", "")
  let title = sub(
    title, "^(?:照|按|就|依照|按照)?着?(?:上面|这个|那个|刚才|前面|你说的|我说的|上述|以上|这样|那样)的?(?:修法|方案|改法|做法|办法|思路|说的|讲的|步骤|计划)?来?[，,、]\\s*",
    "",
  )
  // 「按上面这样推送并发布 v1.0.0」: the reference names no work, the action
  // after it does.
  let title = sub(
      title, "^(?:照|按|就|依照|按照)着?(?:上面|刚才|前面|上述|以上)?(?:这样|那样|说的|列的|写的)?的?(?:修法|方案|改法|做法|办法|思路|步骤|计划)?来?\\s*(?=(?:推送|发布|提交|打包|上传|部署|合并|更新|改|修|做|加|删|写|装|挂|发|放))",
      "",
    )
    .trim(chars=" ，,。")
    .to_owned()
  // 「按改法做 S1、S2、S3」「按 W2、W3 修」 name coded work and nothing else;
  // it is recorded code by code.
  if rx(
      title, "^(?:(?:照|按|依照|按照)着?.{0,8}?(?:修法|方案|改法|做法|办法|思路|步骤|计划))?(?:都|全部|一起)?(?:做|改|修|加|弄|处理)\\s*(?:[A-Z][0-9]{0,2}[\\s、，,和与及]*)+$",
    ) ||
    rx(
      title, "^(?:照|按|依照|按照)?着?\\s*(?:[A-Z][0-9]{0,2}[\\s、，,和与及]*)+(?:都|全部|一起)?(?:做|改|修|加|弄|处理)?$",
    ) {
    return ""
  }
  let title = if place != "" && !title.contains(place) {
    place + sub(title, "^(?:也|再|顺便|一起)+", "")
  } else {
    title
  }
  // 「演示视频要不要一起挂上？」: the thing before the question is part of it.
  let subject = captures(
    sub(sub(last, "\\*\\*", ""), "[（(][^）)]*[）)]", ""),
    "^([^，,。？?]{2,24}?)\\s*(?:也|还)?(?:要不要|需不需要)",
  )
  let title = if place == "" &&
    subject.length() > 1 &&
    !rx(
      subject[1].trim().to_owned(),
      "^(?:那|那么|好|另外|还有|然后|如果|这样|那样|这个|那个|它|这|那)$|[我你]|^(?:那|那么|好|另外|还有|然后|如果)[，,]?",
    ) &&
    !title.contains(subject[1].trim()) {
    subject[1].trim().to_owned() + title
  } else {
    title
  }
  if title.length() < 2 ||
    title.length() > 60 ||
    rx(
      title, "^(?:照|按|就)?(?:这个|那个|这样|那样|上面|刚才|你说的)|^(?:照|按|就)?(?:这|那|上面|下面|以上|上述)[一二两三四五六七八九十几]*(?:点|项|条|处|个|些|样)|(?:这|那|上面|以上|上述)[一二两三四五六七八九十几]+(?:点|项|条|处|个|些)|^把?(?:这些|那些|上面这些|以上)(?:都|全部|一起)?(?:改|做|修|处理|弄)|这么(?:做|办|改)$|^(?:继续|做|改|开始|动手|开工|开干|干|进行|执行|处理|修|弄|搞|接着做|开始做|动手做)(?:吗|吧)?$|哪|什么|怎么|多少|几个",
    ) {
    return ""
  }
  title
}

///|
/// A question that names the work only as 「上面的方案 / 这个改法」: 「要我按上面的
/// 方案改吗？」「按这个方案做可以吗？」. A thing (「这个老问题」), codes or a
/// count (「这两处」) name more and are read elsewhere.
fn plan_only(q : String) -> Bool {
  let t = sub(q.trim().to_owned(), "\\*\\*", "")
  let plan = "(?:照|按|依照|按照)着?(?:(?:上面|这个|那个|刚才|刚刚|前面|上述|以上|你说|我说|上一条|上条|上次)(?:说|讲|提|写|列)?的?)?(?:修法|方案|改法|做法|办法|思路|步骤|计划)"
  rx(
    t,
    "^(?:那|那么|好|那就)?[，,]?\\s*(?:要我|需要我|要不要我?|要不我|要|就)?" +
    plan +
    "(?:来|去)?(?:做|改|修|弄|处理|办|来|走)?(?:吗|么|可以吗|行吗|好吗|可不可以|行不行)[？?]?$",
  ) &&
  referred_keys(t).filter(fn(k) { rx(k, "^[A-Z][0-9]{0,2}$") }).is_empty()
}

///|
/// The work a plan above the question lists: after its lead (「我建议这样改：」
/// 「改法：……」「**方案**」), the items under it one by one, or the sentence
/// on the lead line, or the first sentence after it. A plan named by a code
/// (「**改法 V1**」) gives that code's task. [] when there is no plan.
fn plan_items(text : String, labels : Map[String, String]) -> Array[String] {
  let raw = text.split("\n").map(fn(l) { l.to_owned() }).collect()
  let lead = "^\\s*(?:[-*•]\\s*)?(?:\\*\\*)?(?:我)?(?:建议|打算|准备|决定)?(?:这样|如下|下面这样)?的?(?:改法|方案|做法|修法|计划|步骤|思路|改|做)(?:\\s*[A-Z][0-9]{0,2})?(?:如下|是)?(?:\\*\\*)?\\s*(?:[：:](.*))?$"
  let mut at = -1
  let mut on_line = ""
  for i = raw.length() - 1; i >= 0; i = i - 1 {
    let m = captures(raw[i], lead)
    if m.length() > 1 {
      at = i
      on_line = m[1]
      break
    }
  }
  if at < 0 {
    return []
  }
  let clean = fn(s : String) -> String {
    let t = sub(
        sub(
          s.replace_all(old="**", new=""),
          "^\\s*(?:[-*•]|\\d{1,2}[.、)）])\\s*",
          "",
        ),
        "[。；;！!].*$",
        "",
      )
      .trim(chars=" ：:，,")
      .to_owned()
    if t.length() > 30 {
      String::from_array(t.to_array()[:29].iter().collect()) + "…"
    } else {
      t
    }
  }
  // 「**改法 V1**」: the code's own task.
  let code = captures(
    raw[at],
    "(?<![A-Za-z0-9])([A-Z][0-9]{0,2})(?![A-Za-z0-9])",
  )
  if code.length() > 1 {
    return each_referred(text, "", code[1], labels~)
  }
  if clean(on_line).length() >= 2 {
    return [clean(on_line)]
  }
  let items : Array[String] = []
  let mut started = false
  for i = at + 1; i < raw.length(); i = i + 1 {
    let l = raw[i]
    if l.trim() == "" {
      if started {
        break
      }
      continue
    }
    if rx(l, "^(?:[-*•]|\\d{1,2}[.、)）])\\s") {
      started = true
      let item = clean(l)
      if item.length() >= 2 && !items.contains(item) {
        items.push(item)
      }
    } else if rx(l, "^\\s+(?:[-*•]|\\d{1,2}[.、)）])\\s") {
      continue
    } else {
      if !started && !rx(l, "[？?]\\s*$") && clean(l).length() >= 2 {
        items.push(clean(l))
      }
      break
    }
  }
  items
}

///|
/// The message after a report it opens with: 「自检通过了 都做」 → 「都做」,
/// 「测完了，可以」 → 「可以」. Otherwise the message itself.
fn after_report(text : String) -> String {
  let t = text.trim().to_owned()
  let m = captures(
    t, "^[^，,。！!\\s]{0,10}?(?:通过了|通过|过了|跑完了|测完了|试过了|没问题|好了|都过了)[，,。！!～~\\s]+(.+)$",
  )
  if m.length() > 1 && m[1].trim() != "" {
    m[1].trim().to_owned()
  } else {
    t
  }
}

///|
/// 「演示视频（2.3 MB）要一起挂在发布页上吗？」: a question whether a named
/// thing should be put somewhere, sent or added, as the work it asks about
/// (「演示视频一起挂在发布页上」). 「这样要改吗？」 names nothing and is "".
fn thing_question(q : String) -> String {
  let t = sub(
    sub(q.trim().to_owned(), "\\*\\*", ""),
    "[（(][^）)]*[）)]",
    "",
  )
  let m = captures(
    t, "^(.{2,24}?)\\s*(?:也|还)?(?:要|需要)((?:一起|也|顺便|同时|一并)?(?:挂|放|加|发|推|上传|附上|附|带上|提交|装|写进|放进|贴)[^？?，,]{0,30}?)(?:吗|么)[？?]\\s*$",
  )
  if m.length() < 3 {
    return ""
  }
  let thing = m[1].trim(chars=" ，,").to_owned()
  if rx(
      thing, "^(?:这样|那样|这个|那个|它|这|那|是否|要不要)$|[我你？?]|^(?:那|那么|好|另外|还有|然后|如果)",
    ) {
    return ""
  }
  thing + m[2].trim().to_owned()
}

///|
/// The questions a reply ends with, last sentence first back to the first
/// sentence that is not a question.
fn closing_questions(text : String) -> Array[String] {
  closing_parts(text).0
}

///|
/// The questions a reply ends with, and what follows them only to widen what
/// is asked (「T6 用第三版加补充，T8 也一起做。」) or to say what comes next
/// (「修完我打第 27 轮的包给你跑自检。」). Code ranges are spelled out.
fn closing_parts(text : String) -> (Array[String], Array[String]) {
  let sentences : Array[String] = []
  for line in text.split("\n") {
    for piece in divide(line.trim().to_owned(), "(?<=[。！!？?；;])") {
      let p = piece.trim().to_owned()
      if p != "" {
        sentences.push(p)
      }
    }
  }
  // 「……要按改法做吗？哪几处不做或要改，直接说。」: an invitation to answer
  // after the question does not end the asking.
  while sentences.length() > 1 &&
        rx(
          sentences[sentences.length() - 1],
          "^.{0,24}(?:直接说|告诉我|说一声|随时说|跟我说)[。！!～~]*$",
        ) {
    ignore(sentences.pop())
  }
  // 「要不要推送并发布 v1.0.0、演示视频要不要一起挂上，到时请一起告诉我。」
  // asks without a question mark: each thing it asks about is a question.
  if sentences.length() > 0 {
    let last = sentences[sentences.length() - 1]
    let asks = captures(
      last, "^(.*(?:要不要|要不|需不需要|是否|用不用).*?)[，,]\\s*(?:到时(?:候)?)?(?:请|麻烦)?(?:你)?(?:一起|都)?(?:直接)?(?:告诉我|跟我说|说一声|你定|你决定|回我|决定)[。！!～~]*$",
    )
    if asks.length() > 1 && !rx(last, "[？?]") {
      ignore(sentences.pop())
      for part in divide(asks[1], "[、，,]") {
        let p = part.trim().to_owned()
        if p != "" && rx(p, "要不要|要不|需不需要|是否|用不用") {
          sentences.push(p + "？")
        }
      }
    }
  }
  // At most three sentences after the questions: what else the questions
  // cover, or what happens once they are answered.
  let scope : Array[String] = []
  let mut back = 0
  while back < 3 && sentences.length() > 1 {
    let last = sentences[sentences.length() - 1]
    if rx(last, "[？?]$") {
      break
    }
    let widens = rx(last, "(?<![A-Za-z0-9])[A-Z][0-9]{0,2}(?![A-Za-z0-9])") &&
      last.length() <= 60
    let next = rx(
      last, "^(?:修完|改完|做完|弄完|写完|做好|改好|修好|完成|通过|自检通过|测试通过|然后|之后|接着|到时|等你)",
    )
    if !(widens || next) {
      break
    }
    if widens {
      scope.insert(0, expand_code_ranges(last))
    }
    ignore(sentences.pop())
    back = back + 1
  }
  let out : Array[String] = []
  for i = sentences.length() - 1; i >= 0; i = i - 1 {
    if !rx(sentences[i], "[？?]$") {
      break
    }
    out.insert(0, expand_code_ranges(sentences[i]))
  }
  if out.is_empty() {
    return ([], [])
  }
  (out, scope)
}

///|
/// What a short yes agrees to. Each concrete question at the end of the reply
/// counts (「要我把导出改成 CSV 吗？要不要顺便加搜索框？」). When the question is
/// vague (「要我开始吗？」), the thing the reply recommends stands in:
/// 「我建议先做「统一顺序」」, or a bold or quoted item just before the question.
/// Nothing else is guessed.
fn asked_actions(
  text : String,
  labels~ : Map[String, String] = Map([]),
) -> Array[String] {
  let questions = closing_questions(text)
  if questions.is_empty() {
    return conditional_offer(text)
  }
  // Each question is read on its own: 「U1 要按上面的改法修吗？README 里那一
  // 节，要不要也补上……？」 asks for U1 and for the README.
  let scope_codes = closing_parts(text).1
    .map(fn(s) {
      referred_keys(s).filter(fn(k) { rx(k, "^[A-Z][0-9]{0,2}$") }).join("、")
    })
    .filter(fn(e) { e != "" })
    .join("、")
  let concrete : Array[String] = []
  for i, q in questions {
    let named = split_actions(permission_action(q))
    let acts = if named.is_empty() { tail_ask(text, q, labels) } else { named }
    for a in acts {
      if !concrete.contains(a) {
        concrete.push(a)
      }
    }
    if acts.length() > 0 || questions.length() < 2 {
      continue
    }
    if plan_only(q) {
      for a in plan_items(text, labels) {
        if !concrete.contains(a) {
          concrete.push(a)
        }
      }
      continue
    }
    let r = referred_action(q)
    if r == "" || !referred_keys(r).any(fn(k) { rx(k, "^[A-Z][0-9]{0,2}$") }) {
      continue
    }
    let widened = if i == questions.length() - 1 && scope_codes != "" {
      r + " " + scope_codes
    } else {
      r
    }
    // A code the record never defined is kept in the question's own words
    // (「按上面的改法修 U1」), as for a single question.
    let each = each_referred(text, q, widened, labels~)
    let found = if each.is_empty() { [r] } else { each }
    for a in found {
      if !concrete.contains(a) {
        concrete.push(a)
      }
    }
  }
  if concrete.length() > 0 {
    return concrete
  }
  let last = questions[questions.length() - 1]
  // 「要我按上面的方案改吗？」「按这个方案做可以吗？」 name no work: the plan
  // above says what it is. Nothing is recorded when no plan is found.
  if plan_only(last) {
    return plan_items(text, labels)
  }
  // 「Y1 这两点要做吗？」「这个老问题要按上面的改法修吗？」 name the work only
  // by a reference; the question's own words, as work to do, still say what
  // was agreed, and the reply above it holds the details.
  let refer = match referred_action(last) {
    "" => ""
    r => r
  }
  // Codes named after the question (「T8 也一起做」) are asked too.
  let widened = if refer != "" &&
    referred_keys(refer).any(fn(k) { rx(k, "^[A-Z][0-9]{0,2}$") }) {
    let extra = closing_parts(text).1.map(fn(s) {
      referred_keys(s).filter(fn(k) { rx(k, "^[A-Z][0-9]{0,2}$") }).join("、")
    })
    refer + " " + extra.filter(fn(e) { e != "" }).join("、")
  } else {
    refer
  }
  let each = if refer != "" {
    each_referred(text, last, widened, labels~)
  } else {
    []
  }
  if each.length() > 0 {
    return each
  }
  if !rx(
      last, "要我|要不要|需要我|要不|(?:开始|动手)(?:吗|么)|^(?:这样|那|那就)?(?:可以|行|好|同意)(?:吗|么)|怎么样|如何|行不行|好不好|可不可以",
    ) {
    return if refer != "" { [refer] } else { [] }
  }
  let advised = recommended(text)
  if advised != "" {
    return [advised]
  }
  let marked = marked_before(text, questions[0])
  if marked != "" {
    [marked]
  } else if refer != "" {
    [refer]
  } else {
    []
  }
}

///|
/// The question endings that ask whether to go ahead with what was just said:
/// 「可以吗」「行吗」「好吗」「这样行吗」「照这样做吗」「同意吗」「通过吗」.
let tail_asks = "(?:你看|你觉得)?(?:这样|这么|就这样|照这样|按这样)?(?:做|改|办|来)?(?:可以|行|好|同意|通过)(?:吗|么|不)|(?:照|按)(?:这样|这个|上面这样)(?:做|改|办|来)(?:吗|么)|(?:这样|这么)(?:做|改|办)(?:吗|么)"

///|
/// What a yes agrees to when the question asks only whether to go ahead.
/// 「把按钮改成蓝色、标题居中，照这样做吗？」 agrees to what comes before the
/// question (Z1). A question that stands alone (「改法：……。同意吗？」) agrees
/// to the plan above it, or else to the sentence just before it (Z2). Work
/// already done (「改好了，通过吗？」) and a check of understanding (「我理解得
/// 对吗？」) agree to nothing.
fn tail_ask(
  text : String,
  question : String,
  labels : Map[String, String],
) -> Array[String] {
  let q = sub(question.trim().to_owned(), "\\*\\*", "")
  let before = captures(
    q,
    "^(.{2,90}?)[，,]\\s*(?:" + tail_asks + ")[？?]\\s*$",
  )
  if before.length() > 1 {
    // 「按 Z1、Z2、Z3 改，可以吗？」: each code is the work its line defines.
    if referred_keys(before[1]).any(fn(k) { rx(k, "^[A-Z][0-9]{0,2}$") }) {
      let each = each_referred(text, q, before[1], labels~)
      if each.length() > 0 {
        return each
      }
    }
    let work = asked_work(before[1])
    // 「按上面的方案改，可以吗？」 names no work: the plan above says what it is.
    if work.length() > 0 ||
      !rx(
        before[1],
        "^(?:照|按|依照|按照)着?.{0,10}(?:修法|方案|改法|做法|办法|思路|步骤|计划|这样|那样)(?:来|去)?(?:做|改|修|弄|办)?$",
      ) {
      return work
    }
  } else if !rx(
      q,
      "^(?:那|那么|好|所以)?[，,]?\\s*(?:" + tail_asks + ")[？?]\\s*$",
    ) {
    return []
  }
  let planned : Array[String] = []
  for item in plan_items(text, labels) {
    for t in split_work(item) {
      if !planned.contains(t) {
        planned.push(t)
      }
    }
  }
  if planned.length() > 0 {
    return planned
  }
  // What the reply recommends, or marks just before the question, as before.
  let advised = recommended(text)
  if advised != "" {
    return [advised]
  }
  let marked = marked_before(text, question)
  if marked != "" {
    return [marked]
  }
  let all = captures_all_sentences(text)
  let mut at = -1
  for i, s in all {
    if sub(s, "\\*\\*", "") == q {
      at = i
    }
  }
  if at <= 0 ||
    rx(all[at - 1], "^(?:[-*•]\\s*|\\d{1,2}[.、)）]\\s*|#)|[：:]$") {
    return []
  }
  asked_work(all[at - 1])
}

///|
/// The work a sentence asks for, one task per action: 「mooncakes 的版本号按
/// 0.1.0 改、README 加那句说明，然后推送并发布」 gives three. [] for work
/// already done, a check of understanding, or a sentence without an action.
fn asked_work(raw : String) -> Array[String] {
  // 「请你定两件事：照 A1–A3 这个方案做」: the lead-in only says a question
  // is coming; 「README：加一段说明」 keeps its place.
  let x = sub(
      sub(raw, "\\*\\*|[「」『』“”\"]", ""),
      "^[^：:]{0,16}(?:你|事|问题)[^：:]{0,6}[：:]\\s*",
      "",
    )
    .trim(chars=" ，,。.！!；;")
    .to_owned()
  let x = sub(
      x, "^(?:那么?|所以|接下来|然后|那就|好)?[，,]?\\s*(?:我们|咱们|我)?(?:觉得|认为)?(?:打算|准备|想|建议|应该|可以|会|先|就|来)?",
      "",
    )
    .trim(chars=" ，,")
    .to_owned()
  // 「按上面这样发 v1.0.2」: the reference says how, the rest is the work (Q1).
  let x = sub(
    x,
    "^(?:照|按|就|依照|按照)着?(?:上面|刚才|刚刚|前面|上述|以上|你说的|我说的)?(?:这样|那样|说的|列的|写的)?的?(?:修法|方案|改法|做法|办法|思路|步骤|计划)?来?[，,、]?\\s*(?=(?:把|给|" +
    work_verbs +
    "))",
    "",
  )
  if x.length() < 2 ||
    rx(
      x, "(?<!为)了(?!解)|已经?|搞定|完成|理解|意思|是说|是指|对吧|没错|[？?]",
    ) ||
    !rx(x, "把|给|" + work_verbs) {
    return []
  }
  split_work(x)
}

///|
/// Actions that make a piece of work by themselves, 把 and 给 aside.
let work_verbs = "加|改|删|修|补|做|写|换|调|添加|增加|去掉|检查|测试|更新|整理|发布|推送|上传|提交|打包|部署|合并|装|挂|放|发|移|拆|统一|恢复|还原|保留|关掉|打开|重做|重写|居中|对齐|放大|缩小|变大|变小|变短|变长|隐藏|显示|加粗|置顶"

///|
/// One task per action: after the usual split, 「、」 parts that each carry
/// an action are apart too (「按钮改成蓝色、标题居中」), while 「把按钮、标题
/// 改成蓝色」 stays one.
fn split_work(x : String) -> Array[String] {
  let out : Array[String] = []
  for part in split_actions(x) {
    let pieces = divide(part, "\\s*、\\s*")
    let each = if pieces.length() > 1 &&
      pieces.iter().all(fn(p) { rx(p, work_verbs) }) {
      pieces.iter().collect()
    } else {
      [part]
    }
    for e in each {
      let t = e.trim(chars=" ，,。").to_owned()
      if t.length() >= 2 && !out.contains(t) {
        out.push(t)
      }
    }
  }
  out
}

///|
/// The part of a reply a proposal is in: from the last paragraph with a list
/// or a heading to the end, at most 600 characters, for the record of what
/// was agreed.
fn proposal_context(text : String) -> String {
  let paras = text
    .split("\n\n")
    .map(fn(p) { p.trim().to_owned() })
    .filter(fn(p) { p != "" })
    .collect()
  if paras.is_empty() {
    return ""
  }
  let mut start = if paras.length() >= 2 { paras.length() - 2 } else { 0 }
  for i, p in paras {
    // Where the list or the bold heading is, not every line naming a plan.
    if rx(p, "(?:^|\\n)\\s*(?:[-*•]\\s|\\d{1,2}[.、)）]|\\*\\*)") {
      start = i
    }
  }
  let ctx = paras[start:].to_owned().join("\n")
  let chars = ctx.to_array()
  if chars.length() > 600 {
    "……" + String::from_array(chars[chars.length() - 600:].iter().collect())
  } else {
    ctx
  }
}

///|
/// A reference to listed work, one task each: 「这两处要修的话」 after a list of
/// two records each item (「修「打字音和提示音都加好了」」); codes defined in
/// the reply (「**K1（标题写清楚）**：……」) record 「K1：标题写清楚」. [] when
/// the list or a definition is missing.
fn each_referred(
  text : String,
  question : String,
  refer : String,
  labels~ : Map[String, String] = Map([]),
) -> Array[String] {
  let lines = text.split("\n").map(fn(l) { l.trim().to_owned() }).collect()
  let codes = referred_keys(refer).filter(fn(k) { rx(k, "^[A-Z][0-9]{0,2}$") })
  if codes.length() > 0 {
    let out : Array[String] = []
    for code in codes {
      let mut label = ""
      for n, l in lines {
        let m = captures(
          l,
          "^(?:[-*•]\\s*)?\\*\\*\\s*(?:改法\\s*)?" +
          code +
          "(?![A-Za-z0-9])([^*]*)\\*\\*\\s*[：:]?\\s*(.*)$",
        )
        // 「**A. ……什么都没记。**」: the heading says what it is.
        let m = if m.length() > 2 &&
          m[2].trim() == "" &&
          heading_label(m[1]) != "" &&
          !rx(m[1], "[（(]") {
          FixedArray::from_array([m[0], "", heading_label(m[1])])
        } else {
          m
        }
        // 「**改法 U1**」 alone: the next line that says something tells what it is.
        let m = if m.length() > 2 && m[1].trim() == "" && m[2].trim() == "" {
          let mut next = ""
          for k = n + 1; k < lines.length() && next == ""; k = k + 1 {
            next = sub(lines[k], "^(?:[-*•]\\s*|\\d{1,2}[.、)）]\\s*)", "")
          }
          // As the definitions read it: up to the first comma.
          FixedArray::from_array([
            m[0],
            "",
            sub(
              sub(next.replace_all(old="**", new=""), "[。；;].*$", ""),
              "[，,].*$",
              "",
            ),
          ])
        } else {
          m
        }
        if m.length() > 2 &&
          !status_word(sub(m[1], "[（(][^）)]*[）)]", "").trim().to_owned()) {
          let named = captures(m[1], "[（(]([^）)]{2,24})[）)]")
          let named = if named.length() > 1 && status_word(named[1]) {
            FixedArray::make(0, "")
          } else {
            named
          }
          // The last definition in the reply wins (the proposal after the
          // list of problems).
          label = if named.length() > 1 {
            named[1]
          } else {
            sub(m[2].replace_all(old="**", new=""), "[。；;].*$", "")
          }
        }
      }
      let label = label.trim(chars=" ：:").to_owned()
      // Defined in an earlier reply.
      let label = if label.length() < 2 {
        labels.get(code).unwrap_or("")
      } else {
        label
      }
      if label.length() < 2 {
        return []
      }
      let short = if label.length() > 30 {
        String::from_array(label.to_array()[:29].iter().collect()) + "…"
      } else {
        label
      }
      out.push(code + "：" + short)
    }
    return out
  }
  let count = captures(
    refer, "这([一二两三四五六七八九十]|[2-9])(?:处|点|项|条|件|个)",
  )
  if count.length() < 2 {
    return []
  }
  let n = ordinal_value(count[1])
  let verb = match
    captures(
      sub(refer, "改法|修法|做法|方案", ""),
      "(修|改|做|加|删|弄|处理)",
    ) {
    [_, v] => v
    _ => return []
  }
  // The last block of list items before the question with exactly n items.
  let item_rx = "^(?:[-*•]\\s+|\\d{1,2}[.、)）]\\s*)(.+)$"
  let mut end = lines.length() - 1
  for i, l in lines {
    if l.contains(question.trim().to_owned()) {
      end = i
    }
  }
  let mut i = end - 1
  while i >= 0 {
    if rx(lines[i], item_rx) {
      let mut j = i
      while j > 0 && rx(lines[j - 1], item_rx) {
        j = j - 1
      }
      if i - j + 1 == n {
        let out : Array[String] = []
        for k = j; k <= i; k = k + 1 {
          let body = captures(lines[k], item_rx)[1].replace_all(
            old="**",
            new="",
          )
          let lead = match captures(body, "^「([^」]{2,40})」") {
            [_, q] => q
            _ => sub(body, "[：:，,。；;].*$", "")
          }
          let lead = lead.trim().to_owned()
          if lead.length() < 2 {
            return []
          }
          out.push(verb + "「" + lead + "」")
        }
        return out
      }
      i = j - 1
    } else {
      i = i - 1
    }
  }
  []
}

///|
/// 「这两处要修的话，我再写改法给你看。」 offers to do something without asking:
/// the thing it names, as work to do (「修这两处」).
fn conditional_offer(text : String) -> Array[String] {
  for s in captures_all_sentences(text) {
    let m = captures(
      s, "^(.{1,30}?)(?:要|需要|想)?(修|改|做|加|删)的话[，,]?\\s*我(?:再|就|会)",
    )
    if m.length() > 2 {
      let object = sub(m[1], "^(?:那|如果|要是)", "")
        .trim(chars=" ，,")
        .to_owned()
      if object.length() >= 2 &&
        !rx(object, "^(?:这个|那个|它|这样|那样)$|[我你]") {
        let each = each_referred(text, s, m[2] + object)
        return if each.length() > 0 { each } else { [m[2] + object] }
      }
    }
  }
  []
}

///|
/// A closing question that names the work only by a reference, as work to do:
/// 「Y1 这两点要做吗？」 → 「做 Y1 这两点」, 「R、S1 这两处，按上面的改法都做
/// 吗？」 → 「按上面的改法做 R、S1 这两处」, 「这个老问题要按上面的改法修吗？」 →
/// 「按上面的改法修这个老问题」. "" for anything else.
fn referred_action(question : String) -> String {
  let q = sub(question.trim().to_owned(), "\\*\\*", "")
  let q = sub(q, "^(?:那|那么|好|那就)[，,]?\\s*", "")
  let plan = "(?:照|按|依照|按照)着?(?:(?:上面|这个|那个|刚才|刚刚|前面|上述|以上|你说|我说|上一条|上条|上一次|上次)(?:说|讲|提|写)?的?)?(?:修法|方案|改法|做法|办法|思路|步骤|计划)"
  let verb = "(做|改|修|加|弄|处理)"
  // 「要我把这三处都改了吗？」 → 改这三处
  let ba = captures(
    q,
    "^(?:要我|需要我|要不要我?|要不我|要(?=按|照|把))?把(.{1,30}?)(?:都|全部|全|一起)?" +
    verb +
    "(?:了|掉|好|一下)?(?:吗|么)[？?]$",
  )
  if ba.length() > 2 {
    let object = ba[1].trim().to_owned()
    return if referred_keys(object).is_empty() { "" } else { ba[2] + object }
  }
  // 「要我按上面的改法修 B1、B2 和 T1 吗？」 → 修 B1、B2 和 T1
  let coded = captures(
    q,
    "^(?:要我|需要我|要不要我?|要不我|要(?=按|照|把))?(?:(?:照|按|依照|按照)着?.{0,16}?)?" +
    verb +
    "\\s*((?:[A-Z][0-9]{0,2}[\\s、，,和与及]*)+)(?:都|也|一起|全部)?(?:吗|么)[？?]$",
  )
  if coded.length() > 2 && !referred_keys(coded[2]).is_empty() {
    return coded[1] + " " + coded[2].trim(chars=" 、，,").to_owned()
  }
  // 「要我按这三点改吗？」 → 按这三点改; 「要我按上面的改法改吗？」 → 按上面的改法改
  let by = captures(
    q,
    "^(?:要我|需要我|要不要我?|要不我|要(?=按|照|把))?((?:照|按|依照|按照)着?.{1,16}?)(?:都|全部|一起)?" +
    verb +
    "(?:吗|么)[？?]$",
  )
  if by.length() > 2 {
    let how = by[1].trim().to_owned()
    return if rx(how, "^" + plan + "$") || !referred_keys(how).is_empty() {
      how + by[2]
    } else {
      ""
    }
  }
  // 「Y1 这两点要做吗？」 → 做 Y1 这两点; 「这个老问题要按上面的改法修吗？」 →
  // 按上面的改法修这个老问题
  let m = captures(
    q,
    "^(.{1,40}?)[，,]?\\s*(?:要|需要|是否)?(?:我)?\\s*(" +
    plan +
    ")?\\s*(?:都|也|一起|全部)?(?:要|需要)?(?:我)?" +
    verb +
    "(?:吗|么)[？?]$",
  )
  if m.length() < 4 {
    return ""
  }
  let object = sub(m[1], "要(?=和|跟|与)", "")
    .trim(chars=" ，,")
    .to_owned()
  // A single-letter code (「Q 要做吗？」) names the work as well as a longer one.
  if (object.length() < 2 && !rx(object, "^[A-Z][0-9]{0,2}$")) ||
    rx(object, "^(?:要我|需要我|要不要)") ||
    referred_keys(object).is_empty() {
    return ""
  }
  m[2] + m[3] + (if rx(object, "^[A-Za-z0-9]") { " " } else { "" }) + object
}

///|
/// What a reference names, to find it again in a report: the codes in it
/// (「Y1」「R、S1」), or else the count or the thing after 这 / 那 (「两点」
/// 「五处」「老问题」). Empty when it names nothing to find.
fn referred_keys(object : String) -> Array[String] {
  let codes : Array[String] = []
  for c in divide(object, "[^A-Za-z0-9]+") {
    if rx(c, "^[A-Z][0-9]{0,2}$") && !codes.contains(c) {
      codes.push(c)
    }
  }
  if codes.length() > 0 {
    return codes
  }
  let m = captures(
    object, "(?:这|那)(?:个|些)?([一二两三四五六七八九十几]+(?:处|点|项|条|件|个)|[\\p{Script=Han}]{2,8})$",
  )
  if m.length() > 1 && !rx(m[1], "^(?:样|么|里|边|些|种)") {
    [m[1]]
  } else {
    []
  }
}

///|
/// 「把导出改成 CSV，再给首页加一个搜索框」 asks for two things, recorded
/// apart as they are when the person says them. A clause that does not start
/// with an action (「，文件名带上日期」) stays with the one before it.
fn split_actions(action : String) -> Array[String] {
  if action == "" {
    return []
  }
  let verbs = "(?:把|给|在|加|改|删|修|补|做|写|换|调|添加|增加|去掉|检查|测试|更新|整理|发布|推送|上传)"
  let out : Array[String] = []
  for
    part in divide(
      action,
      "\\s*(?:[，,；;、]\\s*(?:再|然后|并且|并|顺便|另外|还要|同时|也)?|(?:再|然后|顺便)|和)(?=" +
      verbs +
      ")",
    ) {
    let p = part.trim(chars=" ，,。").to_owned()
    if p.length() >= 2 {
      out.push(p)
    }
  }
  if out.length() < 2 {
    [action]
  } else {
    out
  }
}

///|
fn agreed_title(raw : String, quoted : Bool) -> String {
  let t = sub(raw, "\\*\\*|[「」『』“”\"]", "")
    .trim(chars=" ，,。.!！吧")
    .to_owned()
  let t = sub(t, "^(?:先|优先|还是|就)", "")
  if t.length() < 2 ||
    t.length() > 40 ||
    rx(
      t, "^(?:照|按|就)?(?:这个|那个|这样|那样|上面|刚才|你说的)|^(?:继续|做|改|开始)$|哪|什么|怎么",
    ) {
    return ""
  }
  if !quoted &&
    !rx(
      t, "^(?:做|把|改|加|修|换|删|写|用|开始|接着|搬|统一|补|去掉|添加|增加|实现|支持|处理|调整|优化|拆|合并|上传|发布|推送|迁移|重写|整理|检查|测试|更新)",
    ) {
    return ""
  }
  t
}

///|
/// The last thing the reply recommends: 「我建议先做「统一顺序」：……」 gives
/// 「做统一顺序」. Not 「我不建议……」.
fn recommended(text : String) -> String {
  let found = captures_all_sentences(text)
  for i = found.length() - 1; i >= 0; i = i - 1 {
    let m = captures(
      found[i],
      "(?<!不)(?:建议|推荐)(?:你|我们)?(?:先|优先|还是|就)?([^：:，,；;（(—。！!？?]{2,60})",
    )
    if m.length() > 1 {
      let t = agreed_title(m[1], rx(m[1], "[「『“\"]|\\*\\*"))
      if t != "" {
        return t
      }
    }
  }
  ""
}

///|
fn captures_all_sentences(text : String) -> Array[String] {
  let out : Array[String] = []
  for line in text.split("\n") {
    for
      piece in divide(
        line.trim().to_owned().replace_all(old="**", new="\u0001"),
        "(?<=[。！!？?；;])",
      ) {
      let p = piece.trim().replace_all(old="\u0001", new="**").to_owned()
      if p != "" {
        out.push(p)
      }
    }
  }
  out
}

///|
/// A bold or quoted item in the sentence just before the closing question,
/// such as 「我觉得 **先修导出** 最划算。要我开始吗？」. Headings (「**修法**：」) do not count.
fn marked_before(text : String, first_question : String) -> String {
  let all = captures_all_sentences(text)
  let mut at = -1
  for i, s in all {
    if s == first_question {
      at = i
    }
  }
  if at <= 0 {
    return ""
  }
  let before = all[at - 1]
  if rx(before, "^(?:[-*•]\\s*|\\d{1,2}[.、)）]\\s*)") {
    return ""
  }
  let m = captures(
    before, "(?:\\*\\*([^*]{2,40})\\*\\*|「([^」]{2,40})」)(?![：:])[^「*]*$",
  )
  if m.length() < 3 {
    return ""
  }
  let item = m[1] + m[2]
  if rx(
      item, "(?:建议|方案|原因|结论|情况|问题|修法|效果|测试|说明)$",
    ) {
    return ""
  }
  agreed_title(item, true)
}

///|
/// 「可以 网页解释文字太多了吧」: a yes first, then more to read.
fn leading_yes(text : String) -> Bool {
  let m = captures(
    text.trim().to_owned(),
    "^([^\\s，,。！!]+)[\\s，,。！!]+(.+)$",
  )
  m.length() > 2 && bare_yes(m[1])
}

///|
/// A yes, or a bare 「修」「要改」「做吧」 that agrees to the work just
/// mentioned without naming it.
fn bare_yes(text : String) -> Bool {
  short_yes(text) ||
  rx(
    text.trim().to_owned(),
    "^(?:那|就|那就|好|行)?[，, ]*(?:你|要|就|赶紧|快|直接|现在|帮我|先|去|给我|请|再|接着)*(?:修|改|做|弄|搞)(?:一下|下|好)?[吧呀啦啊哦！!。~～ ]*$",
  )
}

///|
/// Problems a reply reports having found, as repairs: 「发现一个问题：单字母
/// 代号被漏掉了」 gives 「修复单字母代号被漏掉」. A list after 「发现几个问题：」
/// gives one each. None when the reply says there is none, guesses or asks.
fn found_problems(text : String) -> Array[String] {
  let out : Array[String] = []
  let repair = fn(p : String) {
    let p = sub(
      p.trim().to_owned().replace_all(old="**", new=""),
      "^(?:[-*•]\\s*|\\d{1,2}[.、)）]\\s*)",
      "",
    )
    // 「还有个小毛病，之前记下了，这次没动：X」: what comes after the colon is
    // the problem, the whole sentence of it.
    let colon = captures(p, "[：:]\\s*(.+)$")
    let p = if colon.length() > 1 {
      sub(sub(colon[1], "[；;。！!].*$", ""), "[「」“”]", "")
    } else {
      sub(p, "[，,；;。！!].*$", "")
    }
    let p = sub(
        sub(p, "^(?:就是|是|那就是)", ""),
        "(?:了|的问题)$",
        "",
      )
      .trim()
      .to_owned()
    let p = if p.length() > 30 {
      String::from_array(p.to_array()[:29].iter().collect()) + "…"
    } else {
      p
    }
    if han_count(p) >= 3 && !out.contains("修复" + p) {
      out.push("修复" + p)
    }
  }
  let mut listing = false
  for raw in text.split("\n") {
    let line = raw.trim().to_owned()
    if listing {
      if rx(line, "^(?:[-*•]\\s+|\\d{1,2}[.、)）]\\s*)") {
        repair(line)
        continue
      }
      if line != "" {
        listing = false
      }
    }
    for s in divide(line, "(?<=[。！!；;])") {
      if rx(
          s, "没(?:有)?(?:发现|什么|任何)?(?:问题|毛病|bug)|没问题|不是问题|如果|假如|比如|可能|也许|吗|[？?]",
        ) {
        continue
      }
      if rx(
          s, "(?:发现|查到|看到|注意到|还有)(?:了)?(?:两|三|几|一些)个?(?:小)?(?:问题|毛病|bug)[：:]\\s*$",
        ) {
        listing = true
        continue
      }
      let m = captures(
        s, "(?:发现|查到|看到|注意到)(?:了)?(?:一个|个|一处)?(?:小)?(?:问题|毛病|bug|漏洞)[：:，,]\\s*(.{2,90})|(?:有|还有)(?:一个|个|一处)(?:小)?(?:问题|毛病|bug)[：:，,]\\s*(.{2,90})|问题(?:出)?在于?[：:]?\\s*(.{2,90})",
      )
      if m.length() > 3 {
        repair(m[1] + m[2] + m[3])
      }
    }
  }
  out
}

///|
/// 「都做」「全都做」「两个都做吧」: agreeing to everything asked. Returns the
/// number stated (0 when none), or -1 when the text is not such a yes.
fn all_yes(text : String) -> Int32 {
  let m = captures(
    sub(text, "\\s+", ""),
    "^(?:那|好|行|可以)?[，,]?(?:这|那)?([两三四五六七八九几]|[2-9])?(?:个|件|项|条|样|处)?(?:都|全都|全部|全)(?:做|要|改|弄|办|修|搞|加)(?:吧|了|啊|呀|哈)?[！!。~～]*$",
  )
  if m.length() < 2 {
    -1
  } else if m[1] == "" || m[1] == "几" {
    0
  } else {
    ordinal_value(m[1])
  }
}

///|
/// 「刚才的问题按你说的改」「那就按你说的来」「这个可以」: a lead naming what
/// is agreed to (刚才的问题、这个、那就、都) does not change the yes.
fn short_yes(text : String) -> Bool {
  rx(
    text.trim().to_owned(),
    "^(?:(?:刚才|刚刚)(?:的|那个|那些)?(?:问题|改法|几处|那个)?|这个|那个|这些|那些|那就|那|都|就)?[，, ]*(?:可以|好|好的|行|嗯|嗯嗯|做吧|改吧|来吧|搞吧|ok|同意|通过|(?:就)?(?:按|照)你说的(?:改|修|弄|做|来|办)?|就这么(?:办|做)|就照这个来|没问题)[吧呀啊啦哈！!。~～ ]*$",
  )
}

///|
/// The options an assistant reply ends with: the last block of list items
/// that asks the person to choose. Fewer than two means no options.
fn listed_options(text : String) -> Array[String] {
  if !rx(text, "[？?]") {
    return []
  }
  let lines = text.split("\n").map(fn(l) { l.trim().to_owned() }).collect()
  let item_rx = "^(?:[-*•]\\s+|\\d{1,2}[.、)）]\\s*|[①-⑩]\\s*|[（(]\\d{1,2}[)）]\\s*)(.+)$"
  // Find the last contiguous block of list items.
  let mut end = -1
  for i = lines.length() - 1; i >= 0; i = i - 1 {
    if rx(lines[i], item_rx) {
      end = i
      break
    }
  }
  if end < 0 {
    return []
  }
  let mut start = end
  while start > 0 && rx(lines[start - 1], item_rx) {
    start = start - 1
  }
  let block = lines[start:end + 1].to_owned()
  let lead = if start > 0 { lines[start - 1] } else { "" }
  let tail = lines[end + 1:].to_owned().filter(fn(l) { l != "" }).join("")
  let asks = block.any(fn(l) { rx(l, "[？?]") }) ||
    rx(lead, "(?:定|选|决定|要不要|哪|问你|问一下)[^。]*[：:]$") ||
    rx(tail, "[？?]")
  if !asks {
    return []
  }
  let out : Array[String] = []
  for line in block {
    let body = captures(line, item_rx)[1]
    let bold = captures(body, "^\\*\\*(.+?)\\*\\*")
    let mut title = if bold.length() > 1 { bold[1] } else { body }
    // "X：要不要加？" keeps X; otherwise drop the question framing.
    let head = captures(title, "^(.+?)[：:](.*)$")
    if head.length() > 2 && rx(head[2], "[？?]|吗|要不要|是否") {
      title = head[1]
    }
    title = sub(title, "\\*\\*|[「」『』]", "")
    title = sub(title, "[（(][^）)]*[）)]", "")
    title = sub(
      title, "^(?:要我|要不要|需不需要|是否|请问|你要|要)\\s*", "",
    )
    title = sub(
      title, "[，,]?\\s*(?:可以|好|行|对)?(?:吗|呢|么)?[？?]+$", "",
    )
    title = sub(title, "(?:吗|呢)$", "")
    title = title.trim(chars=" 　，,。：:；;「」").to_owned()
    if title != "" && title.length() <= 60 {
      out.push(title)
    }
  }
  if out.length() >= 2 {
    out
  } else {
    []
  }
}

///|
/// Whether the question after a list asks the person to choose among its
/// items: 「选哪个？」「要哪几个？」「A 还是 B？」「这两个都要吗？」「要我两个
/// 都做吗？」. 「要一起做吗？」 after a list that explains does not.
/// A question that names codes (「V1、W 这两处都做吗？」), or a count that
/// does not fit the list (「这四处」 after seven lines), is about something
/// else and picks nothing from it.
fn offers_choice(text : String, options : Int32) -> Bool {
  let lines = text
    .split("\n")
    .map(fn(l) { l.trim().to_owned() })
    .filter(fn(l) { l != "" })
    .collect()
  let asking = lines.filter(fn(l) { rx(l, "[？?]|[：:]$") })
  let elsewhere = asking.any(fn(l) {
    rx(l, "(?<![A-Za-z0-9])[A-Z][0-9]{0,2}(?![A-Za-z0-9])") ||
    (match
      captures(
        l, "这([一二两三四五六七八九十几]+|[2-9])(?:处|点|项|条|件|个)",
      ) {
      [_, n] => n != "几" && ordinal_value(n) != options
      _ => false
    })
  })
  !elsewhere &&
  asking.any(fn(l) {
    rx(
      l, "哪|选|还是|这[两三四五六七八九几]个|[两三四五六七八九几](?:个|项|条|件|样)?都(?:要|做|加|改)(?:吗|么)|都(?:要|做)(?:吗|么)",
    )
  })
}

///|
extern "js" fn ordinal_value(s : String) -> Int32 =
  #| (s) => ({一:1,二:2,两:2,三:3,四:4,五:5,六:6,七:7,八:8,九:9,十:10})[s] || parseInt(s,10) || 0

///|
/// Which remembered options a reply picks: all of them, some by position,
/// or explicitly none. None of these means "not a pick" (nothing is guessed).
fn pick_options(text : String, options : Array[String]) -> Array[String]? {
  if options.length() < 2 {
    return None
  }
  let t = sub(text, "\\s+", "")
  if rx(
      t, "都(?:不|别)(?:要|做|用|加|改|需要)|都不用了|一个都不",
    ) {
    return Some([])
  }
  let picks : Array[Int32] = []
  let ordinal = "第([一二两三四五六七八九十]|[1-9])(?:个|件|项|条|点)(?=$|[也都就吧呀啊，,。！!、和与跟及]|做|要|加|改|行|可以|选)"
  let mut rest = t
  while true {
    let m = captures(rest, ordinal)
    if m.length() < 2 {
      break
    }
    let n = ordinal_value(m[1])
    if n < 1 || n > options.length() {
      return None
    }
    if !picks.contains(n) {
      picks.push(n)
    }
    rest = match rest.find(m[0]) {
      Some(i) => rest[i + m[0].length():].to_owned()
      None => ""
    }
  }
  if rx(
      t, "(?:^|[，,。！!])(?:前一个|第一个)(?:吧)?(?:$|[，,。！!])",
    ) &&
    !picks.contains(1) {
    picks.push(1)
  }
  if rx(t, "(?:后一个|最后一个|最后那个)") &&
    !picks.contains(options.length()) {
    picks.push(options.length())
  }
  if picks.length() > 0 {
    return Some(picks.map(fn(n) { options[n - 1] }))
  }
  let all = captures(
    t, "(?:这|那)?([两三四五六七八九几]|[2-9])?(?:件|个|项|条|样)?(?:都|全都|全部)(?:做|要|加|改|弄|办|装|修|上|搞)(?:吧|了|啊|呀|哈|吧！)?(?=$|[，,。！!~～])",
  )
  if all.length() > 0 {
    let stated = if all[1] == "" || all[1] == "几" {
      0
    } else {
      ordinal_value(all[1])
    }
    if stated != 0 && stated != options.length() {
      return None
    }
    return Some(options)
  }
  None
}

///|
/// Codes a reply defines in bold, with their short label:
/// 「- **K1（标题写清楚）**：……」 gives (K1, 标题写清楚); 「**改法 Q**：「按你说的
/// 改」也算同意。」 gives (Q, 「按你说的改」也算同意).
fn code_definitions(text : String) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  let lines = text
    .split("\n")
    .map(fn(l) { l.trim().to_owned() })
    .filter(fn(l) { l != "" })
    .collect()
  for i, raw in lines {
    let m = captures(
      raw, "^(?:[-*•]\\s*)?\\*\\*\\s*(?:改法\\s*)?([A-Z][0-9]{0,2})(?![A-Za-z0-9])([^*]*)\\*\\*\\s*[：:]?\\s*(.*)$",
    )
    // 「**T6 补充**：……」 adds to T6; it does not rename it.
    if m.length() > 3 &&
      !status_word(sub(m[2], "[（(][^）)]*[）)]", "").trim().to_owned()) {
      let named = captures(m[2], "[（(]([^）)]{2,24})[）)]")
      // 「**T1（重写）**」: the brackets say how it changed, not what it is.
      let named = if named.length() > 1 && status_word(named[1]) {
        FixedArray::make(0, "")
      } else {
        named
      }
      // 「**改法 L**」 alone: the line after it says what it is. A heading
      // that says something itself (「**A. ……什么都没记。**」) is its own label.
      let heading = if m[3].trim() == "" { heading_label(m[2]) } else { "" }
      let rest = if m[3].trim() == "" && i + 1 < lines.length() {
        sub(lines[i + 1], "^(?:[-*•]\\s*|\\d{1,2}[.、)）]\\s*)", "")
      } else {
        m[3]
      }
      let label = if named.length() > 1 {
        named[1]
      } else if heading != "" {
        heading
      } else {
        sub(
          sub(rest.replace_all(old="**", new=""), "[。；;].*$", ""),
          "[，,].*$",
          "",
        )
      }
      let label = label.trim(chars=" ：:").to_owned()
      if label.length() >= 2 {
        let short = if label.length() > 30 {
          String::from_array(label.to_array()[:29].iter().collect()) + "…"
        } else {
          label
        }
        out.push((m[1], short))
      }
    }
    // 「……现在 K1 记条目已经是这样做的。**M2**：判断……」: a definition can
    // also start inside a line, after the end of a sentence.
    let mut tail = raw
    for _ in 0..<8 {
      let d = captures(
        tail, "^.*?[。；;！!？?\\s]\\*\\*\\s*([A-Z][0-9]{0,2})(?![A-Za-z0-9])([^*]*)\\*\\*\\s*[：:]\\s*(.*)$",
      )
      if d.length() < 4 {
        break
      }
      if status_word(sub(d[2], "[（(][^）)]*[）)]", "").trim().to_owned()) {
        tail = d[3]
        continue
      }
      let named = captures(d[2], "[（(]([^）)]{2,24})[）)]")
      let named = if named.length() > 1 && status_word(named[1]) {
        FixedArray::make(0, "")
      } else {
        named
      }
      let label = if named.length() > 1 {
        named[1]
      } else {
        sub(
          sub(d[3].replace_all(old="**", new=""), "[。；;].*$", ""),
          "[，,].*$",
          "",
        )
      }
      let label = label.trim(chars=" ：:").to_owned()
      if label.length() >= 2 && !out.any(fn(x) { x.0 == d[1] }) {
        let short = if label.length() > 30 {
          String::from_array(label.to_array()[:29].iter().collect()) + "…"
        } else {
          label
        }
        out.push((d[1], short))
      }
      tail = d[3]
    }
  }
  out
}

///|
/// The sentence in a bold heading after its code: 「**A. 「手机上登录按钮被挡住
/// 了，修一下」什么都没记。**」 → 「「手机上登录按钮被挡住了，修一下」什么都没记」.
/// "" when the heading is only the code (「**改法 U1**」) or a status.
fn heading_label(inside : String) -> String {
  let t = sub(
    sub(inside, "[（(][^）)]*[）)]", ""),
    "^[\\s.．、:：-]+",
    "",
  )
  let t = sub(t, "[。；;].*$", "").trim(chars=" 。").to_owned()
  if t.length() < 2 || status_word(t) {
    ""
  } else {
    t
  }
}

///|
/// 「重写」「第三版」「可选」「补充」: how a proposal changed or how much it
/// matters, not what it is.
fn status_word(s : String) -> Bool {
  rx(
    s.trim().to_owned(),
    "^(?:重写|改写|再改|再收紧|收紧|第[一二三四五六七八九十0-9]+版|新版|可选|必做|补充|追加|再补充|部分通过|通过|已改|待批|修订|更新|新增|备选|推荐|建议|再改一版|最要紧|要紧|重要|最重要|优先|紧急|顺带)$",
  )
}

///|
fn parse_labels(json : String) -> Map[String, String] {
  let out : Map[String, String] = Map([])
  if json == "" {
    return out
  }
  let data = @json.parse(json) catch { _ => return out }
  match data {
    Json::Object(obj) =>
      for k, v in obj {
        match v {
          Json::String(s) => out[k] = s
          _ => ()
        }
      }
    _ => ()
  }
  out
}

///|
fn labels_json(labels : Map[String, String]) -> String {
  let obj : Map[String, Json] = Map([])
  for k, v in labels {
    obj[k] = Json::string(v)
  }
  Json::object(obj).stringify()
}

///|
/// The codes in the reply's closing question (「K1、K2、L、M，要按上面的改法
/// 都做吗？」).
fn closing_codes(text : String) -> Array[String] {
  let (questions, scope) = closing_parts(text)
  let out : Array[String] = []
  for q in questions + scope {
    for x in divide(q, "[^A-Za-z0-9]+") {
      if rx(x, "^[A-Z][0-9]{0,2}$") && !out.contains(x) {
        out.push(x)
      }
    }
  }
  out
}

///|
extern "js" fn code_segments(s : String) -> String =
  #| (s) => { const re = /(?<![A-Za-z0-9])([A-Za-z][0-9]{0,2})\s*[：:]/gu; const out = []; let m, last = null;
  #|   while ((m = re.exec(s))) { if (last) last[1] = s.slice(last[2], m.index); last = [m[1].toUpperCase(), '', re.lastIndex]; out.push(last) }
  #|   if (last) last[1] = s.slice(last[2]); return JSON.stringify(out.map(x => [x[0], x[1].trim()])) }

///|
/// A reply that answers the asked codes one by one: each code's part decides
/// for that code. Agreed, or given a short instruction of its own, it is
/// recorded (「K1：标题写清楚（每条分开记）」, 「M：……（部分通过）」); asked about
/// or argued over, it waits. 「没提到的通过」 agrees to the codes not named.
fn per_code_reply(
  text : String,
  mem : Map[String, Json],
  now : Double,
) -> Array[String] {
  let (asked, _) = recall(mem, "asked_codes", now)
  let labels = parse_labels(peek(mem, "code_labels", now))
  let codes = if asked == "" {
    []
  } else {
    asked.split(",").map(fn(c) { c.to_owned() }).collect()
  }
  if codes.is_empty() {
    return []
  }
  let parts : Array[(String, String)] = []
  let data = @json.parse(code_segments(text)) catch { _ => return [] }
  match data {
    Json::Array(list) =>
      for item in list {
        match item {
          Json::Array([Json::String(c), Json::String(body)]) =>
            if codes.contains(c) || labels.contains(c) {
              parts.push((c, body))
            }
          _ => ()
        }
      }
    _ => ()
  }
  if parts.is_empty() {
    return []
  }
  let rest_agreed = rx(
    text, "没提到的(?:都)?通过|其他(?:的)?(?:都)?通过|剩下的(?:都)?通过|其余(?:的)?(?:都)?通过|没说的(?:都)?通过",
  )
  let out : Array[String] = []
  let named : Array[String] = []
  for part in parts {
    let (code, raw) = part
    named.push(code)
    let body = sub(
        raw, "没提到的(?:都)?通过|其他(?:的)?(?:都)?通过|剩下的(?:都)?通过|其余(?:的)?(?:都)?通过|没说的(?:都)?通过",
        "",
      )
      .trim()
      .to_owned()
    let label = labels.get(code).unwrap_or("")
    let head = if label != "" { code + "：" + label } else { code }
    let partial = rx(body, "一部分通过|部分通过")
    let pieces : Array[String] = []
    for p in divide(body, "[\\s。！!；;]+") {
      let p = p.trim(chars=" ，,").to_owned()
      if p != "" &&
        !rx(
          p, "[？?]|吗$|怎么|为什么|为啥|是不是|会不会|能不能|吧$|部分通过|^通过$",
        ) {
        pieces.push(p)
      }
    }
    let instruction = pieces.join(" ")
    let arguing = rx(
      body, "我觉得|应该|想到|问题|才是|根本|但是|可是|不过",
    )
    if partial {
      out.push(head + "（部分通过）")
    } else if rx(
        body, "^(?:通过|可以|没问题|就这样|做吧|好的?|行)[。！! ]*$",
      ) {
      out.push(head)
    } else if instruction != "" && instruction.length() <= 24 && !arguing {
      out.push(head + "（" + instruction + "）")
    }
  }
  if rest_agreed {
    for code in codes {
      if !named.contains(code) {
        let label = labels.get(code).unwrap_or("")
        out.push(if label != "" { code + "：" + label } else { code })
      }
    }
  }
  out
}

///|
/// 「也不是说 A，就是 B」「不是 A，是 B」「我的意思是 B」 against the message
/// before: A replaced by B there, as a wish. None when A is not in it, so a
/// bare B (「不要催」) is never recorded alone.
fn correction_of(before : String, text : String) -> String? {
  // The same message sent again corrects nothing.
  if before == "" || flat_key(before) == flat_key(text) {
    return None
  }
  let t = text.trim(chars=" 。！!").to_owned()
  let m = captures(
    t, "^(?:也|其实|我)?(?:不是说|不是)(.{1,24}?)[，,\\s]+(?:就是|而是|是|我是说)(.{1,24})$",
  )
  if m.length() < 3 {
    return None
  }
  let a = sub(m[1].trim().to_owned(), "(?:了|啊|吧)+$", "")
  let b = sub(m[2].trim().to_owned(), "(?:吧|啊|呀|了)+$", "")
  if a.length() < 2 || b.length() < 1 || !before.contains(a) {
    return None
  }
  let fixed = sub(
    sub(
      before.replace(old=a, new=b).trim().to_owned(),
      "^(?:你|我|那|就|那就)+",
      "",
    ),
    "(?:吧|吗|么|呢)?[？?。！!]*$",
    "",
  )
  if han_count(fixed) < 3 {
    None
  } else {
    Some(fixed)
  }
}

///|
/// The thing a reply opens by reporting on: 「搜索框加好了，放在右上角。」 →
/// 搜索框; 「我把导出改成了 CSV」 → 导出. "" when it opens otherwise.
fn thing_of_reply(text : String) -> String {
  let first = sub(
    text.trim().to_owned().replace_all(old="**", new=""),
    "[。！!；;\\n][\\s\\S]*$",
    "",
  )
  let first = sub(first, "^(?:我|现在|刚才|已经)+", "")
  let m = captures(
    first, "^([\\p{Script=Han}A-Za-z0-9]{2,10}?)(?:也|都)?(?:已经|已)?(?:加好了|加上了|做好了|改好了|修好了|删掉了|删好了|放上去了|放进去了|搞定了|弄好了|换好了|改成了|换成了)",
  )
  let n = captures(
    first, "^(?:把|将)([\\p{Script=Han}A-Za-z0-9]{2,10}?)(?:加上了|改成了|换成了|删掉了|放上去了|放进去了)",
  )
  let thing = if m.length() > 1 {
    m[1]
  } else if n.length() > 1 {
    n[1]
  } else {
    ""
  }
  if rx(thing, "^(?:这个|那个|它|都|全部|这些|那些)$") {
    ""
  } else {
    thing
  }
}
