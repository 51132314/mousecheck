///|
/// One conversation handled the way the Windows window handles it: each
/// message goes through the pipeline, the changes are applied as C# applies
/// them, and a finished reply gets the same final review. The command-line
/// hook and the browser demo keep their state in this shape, so all three
/// behave alike.
priv struct Desk {
  items : Array[Json]
  mut memory : String
  mut watching : Bool
  mut returned : Bool
  mut stopped : Bool
  mut recent : String
  mut subject : String
  mut seen : Json
  mut next_id : Int32
  mut paused : Bool
}

///|
fn desk() -> Desk {
  {
    items: [],
    memory: "{}",
    watching: false,
    returned: false,
    stopped: false,
    recent: "",
    subject: "",
    seen: Json::null(),
    next_id: 0,
    paused: false,
  }
}

///|
fn desk_open(d : Desk) -> Array[Json] {
  d.items.filter(fn(i) {
    !flag(i, "done") && !flag(i, "cancelled") && !flag(i, "removed")
  })
}

///|
fn set_field(d : Desk, id : String, key : String, value : Json) -> Unit {
  for k, i in d.items {
    if str(i, "id") == id && i is Object(m) {
      m[key] = value
      d.items[k] = Json::object(m)
    }
  }
}

///|
fn desk_aim(d : Desk, picked : Array[Json]) -> Unit {
  let ids = picked
    .filter(fn(i) {
      !flag(i, "held") &&
      !flag(i, "done") &&
      !flag(i, "cancelled") &&
      !flag(i, "removed")
    })
    .map(fn(i) { str(i, "id") })
  d.recent = if ids.length() == 1 { ids[0] } else { "" }
}

///|
fn desk_apply(d : Desk, r : Json) -> Unit {
  let temp : Map[String, String] = Map([])
  d.memory = str(r, "memory")
  if prop(r, "subject") is String(s) {
    d.subject = s
  }
  for op in array_field(r, "ops") {
    if str(op, "op") == "add" {
      let raw = str(op, "raw")
      let verdict = admit({
        "title": prop(op, "title"),
        "raw": Json::string(raw),
        "existing": Json::array(
          d.items.map(fn(i) -> Json {
            {
              "id": prop(i, "id"),
              "title": prop(i, "title"),
              "original": prop(i, "original"),
              "signature": prop(i, "signature"),
              "removed": prop(i, "removed"),
              "manual": prop(i, "manual"),
              "held": prop(i, "held"),
              "closed": Json::boolean(flag(i, "done") || flag(i, "cancelled")),
            }
          }),
        ),
      })
      match str(verdict, "action") {
        "insert" => {
          d.next_id += 1
          if str(op, "temp") != "" {
            temp[str(op, "temp")] = "t" + d.next_id.to_string()
          }
          d.items.push({
            "id": Json::string("t" + d.next_id.to_string()),
            "title": prop(verdict, "title"),
            "original": if prop(op, "original") is String(o) {
              Json::string(o)
            } else {
              Json::string(raw)
            },
            "signature": prop(verdict, "sign"),
            "follow": true,
            "writer": prop(op, "writer"),
          })
        }
        "reopen" => {
          let id = str(verdict, "id")
          set_field(d, id, "done", false)
          set_field(d, id, "cancelled", false)
          set_field(d, id, "title", prop(verdict, "title"))
        }
        _ => ()
      }
      continue
    }
    let id = match temp.get(str(op, "id")) {
      Some(real) => real
      None => str(op, "id")
    }
    for key in ["title", "original"] {
      if prop(op, key) is String(v) {
        set_field(d, id, key, Json::string(v))
      }
    }
    if prop(op, "sign") is String(v) {
      set_field(d, id, "signature", Json::string(v))
    }
    if flag(op, "cancelled") {
      set_field(d, id, "cancelled", true)
    }
    if flag(op, "done") {
      set_field(d, id, "done", true)
    }
    if prop(op, "proof") is String(p) {
      set_field(d, id, "proof", Json::string(p))
    }
  }
  match prop(r, "aim") {
    Object(a) => {
      let ids = strings(Json::object(a), "ids")
      let titles = strings(Json::object(a), "titles")
      if ids.length() > 0 {
        desk_aim(
          d,
          d.items.filter(fn(i) {
            ids.contains(str(i, "id")) && !flag(i, "removed")
          }),
        )
      } else if titles.length() > 0 {
        desk_aim(
          d,
          d.items.filter(fn(i) {
            titles.contains(str(i, "title")) && !flag(i, "removed")
          }),
        )
      }
    }
    _ => ()
  }
  if flag(r, "clearReturned") {
    d.returned = false
  }
  d.watching = flag(r, "watching")
  if prop(r, "inspect") is Object(_) {
    d.seen = prop(r, "inspect")
  }
  // The open list before the message names new tasks by their real ids too.
  if r is Object(fields) {
    let before = strings(r, "before").map(fn(b) {
      let mut out = b
      for t, real in temp {
        if b.has_prefix(t) {
          out = real + b[t.length():].to_owned()
        }
      }
      Json::string(out)
    })
    fields["before"] = Json::array(before)
  }
  if flag(r, "rememberEdit") {
    let e = remember_edit({
      "before": prop(r, "before"),
      "now": prop(r, "now"),
      "memory": Json::string(d.memory),
      "items": Json::array(d.items),
    })
    d.memory = str(e, "memory")
    let ids = strings(e, "aimIds")
    desk_aim(
      d,
      d.items.filter(fn(i) { ids.contains(str(i, "id")) && !flag(i, "removed") }),
    )
  }
}

///|
fn desk_input(
  d : Desk,
  user : Bool,
  text : String,
  now : Double,
) -> Map[String, Json] {
  {
    "user": Json::boolean(user),
    "text": Json::string(text),
    "via": "hook",
    "now": Json::number(now),
    "memory": Json::string(d.memory),
    "items": Json::array(d.items),
    "watching": Json::boolean(d.watching),
    "stopped": Json::boolean(d.stopped),
    "recentId": Json::string(d.recent),
    "subject": Json::string(d.subject),
    "words": Json::array(default_words().map(Json::string)),
    "ignore": Json::array(default_ignore().map(Json::string)),
    "completionWords": [],
    "defaults": Json::array(default_words().map(Json::string)),
  }
}

///|
/// A message as the window handles it. In smart mode, `answer` is what the
/// model replied; without one the call counts as failed, as it does offline.
fn desk_send(
  d : Desk,
  user : Bool,
  text : String,
  again~ : Bool = false,
  now~ : Double = 1.0,
  smart~ : Bool = false,
  answer? : String,
) -> String {
  if text.has_prefix("[别漏了·收工核对]") {
    return ""
  }
  let input = desk_input(d, user, text, now)
  input["smart"] = Json::boolean(smart)
  let r = desk_message(Json::object(input))
  if user && flag(r, "clearAim") {
    d.recent = ""
    d.seen = Json::null()
  }
  match str(r, "stopped") {
    "add" => d.stopped = true
    "remove" => d.stopped = false
    _ => ()
  }
  desk_apply(d, r)
  let r = if str(r, "next") == "model" {
    let again_input = desk_input(d, user, text, now)
    again_input["smart"] = Json::boolean(smart)
    again_input["before"] = prop(r, "before")
    match answer {
      Some(a) => {
        again_input["phase"] = "model"
        again_input["answer"] = Json::string(a)
      }
      None => again_input["phase"] = "failed"
    }
    let second = desk_message(Json::object(again_input))
    desk_apply(d, second)
    second
  } else {
    r
  }
  let next = str(r, "next")
  if user || next == "skip" {
    return ""
  }
  let verdict = str(r, "verdict")
  if next != "empty" && verdict != "" && verdict != "continue" {
    return ""
  }
  desk_review(d, text, again)
}

///|
/// The final review of a finished reply, as the window runs it.
fn desk_review(d : Desk, text : String, again : Bool) -> String {
  let assessment = if str(d.seen, "text") == text {
    prop(d.seen, "assessment")
  } else {
    Json::null()
  }
  let review = advance({
    "role": "review",
    "text": Json::string(text),
    "subject": Json::string(d.subject),
    "assessment": assessment,
    "recentId": Json::string(d.recent),
    "stopped": Json::boolean(d.stopped),
    "armed": Json::boolean(d.watching),
    "sent": Json::boolean(d.returned),
    "continued": Json::boolean(again),
    "paused": Json::boolean(d.paused),
    "rows": Json::array(
      desk_open(d).map(fn(i) -> Json {
        {
          "id": prop(i, "id"),
          "title": prop(i, "title"),
          "manual": prop(i, "manual"),
          "held": prop(i, "held"),
          "follow": prop(i, "follow"),
        }
      }),
    ),
  })
  if str(review, "decision") == "block" {
    d.returned = true
    return str(review, "reason")
  }
  ""
}

///|
/// The window's default rules: words that open a request, words that mark a
/// remark not to record, and words that open a completion report.
let default_rules : Array[String] = [
  "增加、添加、加、改、删除、删、做、检查、测试、确认、帮、调、修、优化、缩短、扩大、保留、记录、设置、导出、导入、保存、整理、查、找、写、设计、开发、生成、更新、显示、支持、让、去、把、给、用、换、补、打开、关闭、实现、列出、比较、对比、准备、核对、排查、验证、解决、完成、收起、展开、重写、创建、取消、允许、禁止、清理、隐藏、切换、上传、发送、发布、build、add、fix、test、check、write、请、希望、我希望、麻烦、我想要、能不能、点击、点开、双击、自动、默认、右键、暂停后、继续无需、可折叠、自己监工",
  "仅供参考、只作参考、不要列入待办、别记这条、随口一说",
  "已完成、完成了、已经、已、改好了、通过、[x]、done",
]

///|
fn default_words() -> Array[String] {
  default_rules[0].split("、").map(fn(s) { s.to_owned() }).collect()
}

///|
fn default_ignore() -> Array[String] {
  default_rules[1].split("、").map(fn(s) { s.to_owned() }).collect()
}

///|
/// A saved conversation, including lists saved by older versions (rows with
/// a status but no original text).
fn desk_from_state(state : Json) -> Desk {
  let d = desk()
  for r in array_field(state, "rows") {
    let status = str(r, "status")
    d.items.push({
      "id": prop(r, "id"),
      "title": prop(r, "title"),
      "original": Json::string(
        if str(r, "original") != "" {
          str(r, "original")
        } else {
          str(r, "title")
        },
      ),
      "signature": Json::string(
        if str(r, "signature") != "" {
          str(r, "signature")
        } else {
          flat_key(str(r, "title"))
        },
      ),
      "proof": prop(r, "proof"),
      "done": Json::boolean(status == "done"),
      "cancelled": Json::boolean(status == "cancelled"),
      "follow": Json::boolean(flag(r, "follow", fallback=true)),
      "held": Json::boolean(flag(r, "held")),
      "manual": Json::boolean(flag(r, "manual")),
    })
  }
  d.memory = if str(state, "memory") == "" {
    "{}"
  } else {
    str(state, "memory")
  }
  d.watching = flag(state, "armed")
  d.returned = flag(state, "sent")
  d.stopped = flag(state, "stopped")
  d.recent = str(state, "recentId")
  d.subject = str(state, "subject")
  d.seen = prop(state, "seen")
  d.paused = flag(state, "paused")
  d.next_id = match prop(state, "nextId") {
    Number(n, ..) => n.to_int()
    _ => d.items.length()
  }
  d
}

///|
fn desk_to_state(d : Desk, session : String, turn : Json) -> Json {
  {
    "session": Json::string(session),
    "turn": turn,
    "rows": Json::array(
      d.items.map(fn(i) -> Json {
        {
          "id": prop(i, "id"),
          "title": prop(i, "title"),
          "original": prop(i, "original"),
          "signature": prop(i, "signature"),
          "proof": if prop(i, "proof") is String(_) {
            prop(i, "proof")
          } else {
            ""
          },
          "status": Json::string(
            if flag(i, "done") {
              "done"
            } else if flag(i, "cancelled") || flag(i, "removed") {
              "cancelled"
            } else {
              "open"
            },
          ),
          "follow": Json::boolean(flag(i, "follow", fallback=true)),
          "held": Json::boolean(flag(i, "held")),
          "manual": Json::boolean(flag(i, "manual")),
        }
      }),
    ),
    "memory": Json::string(d.memory),
    "armed": Json::boolean(d.watching),
    "sent": Json::boolean(d.returned),
    "stopped": Json::boolean(d.stopped),
    "recentId": Json::string(d.recent),
    "subject": Json::string(d.subject),
    "seen": d.seen,
    "paused": Json::boolean(d.paused),
    "nextId": Json::number(d.next_id.to_double()),
  }
}
