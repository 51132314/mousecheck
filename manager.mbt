///|
/// Each source has an independent filtered list. Hidden, paused sessions remain
/// searchable so they can be resumed without resurrecting old tasks.
fn manager_view(req : Json) -> Json {
  let current = str(req, "current")
  let pins = strings(req, "pins")
  let query = str(req, "query").trim().to_owned().to_lower()
  let by_source : Map[String, Array[Json]] = Map([])
  let others : Array[String] = []
  let sources : Array[String] = []
  let mut chosen = str(req, "chosen")
  for chat in array_field(req, "chats") {
    if flag(chat, "hidden") && !flag(chat, "paused") {
      continue
    }
    let src = str(chat, "source")
    if !by_source.contains(src) {
      by_source[src] = []
      if src != "Codex" && src != "Antigravity" {
        others.push(src)
      }
    }
    if query != "" && !str(chat, "name").to_lower().contains(query) {
      continue
    }
    by_source[src].push(chat)
  }
  for s in ["Codex", "Antigravity"] {
    if by_source.contains(s) {
      sources.push(s)
    }
  }
  for s in others {
    sources.push(s)
  }
  if !sources.contains(chosen) {
    chosen = ""
  }
  let blocks : Array[Json] = []
  let mut count = 0
  for source in sources {
    if chosen != "" && chosen != source {
      continue
    }
    let matches = by_source[source]
    if matches.is_empty() {
      continue
    }
    let entries : Array[Json] = []
    let rank : Map[String, Int32] = Map([])
    for i, id in pins {
      rank[id] = i
    }
    for chat in matches {
      let id = str(chat, "sid")
      if !rank.contains(id) {
        rank[id] = pins.length() + (if id == current { 0 } else { 1 })
      }
    }
    matches.sort_by(fn(a, b) {
      let diff = rank[str(a, "sid")] - rank[str(b, "sid")]
      if diff != 0 {
        diff
      } else {
        str(a, "name").compare(str(b, "name"))
      }
    })
    for chat in matches {
      let id = str(chat, "sid")
      let paused = flag(chat, "paused")
      let state = if paused {
        "已暂停  ·  "
      } else if id != "" && id == current {
        "当前  ·  "
      } else {
        ""
      }
      let pin = if pins.contains(id) { "已置顶  ·  " } else { "" }
      entries.push({
        "sid": Json::string(id),
        "name": prop(chat, "name"),
        "paused": Json::boolean(paused),
        "jump": Json::boolean(id != "" && !flag(chat, "hidden")),
        "menu": Json::boolean(flag(chat, "hasItems") && !flag(chat, "hidden")),
        "detail": Json::string(state + pin + str(chat, "count") + " 项待办"),
        "button": Json::string(
          if id == "" {
            ""
          } else if paused {
            "继续"
          } else {
            "暂停"
          },
        ),
      })
    }
    count += entries.length()
    blocks.push({
      "caption": Json::string(source + "   " + entries.length().to_string()),
      "entries": Json::array(entries),
    })
  }
  {
    "engine": "mousecheck/moonbit",
    "chosen": Json::string(chosen),
    "sources": Json::Json(sources),
    "blocks": Json::array(blocks),
    "count": Json::string("共 " + count.to_string() + " 个对话"),
    "empty": Json::string(
      if count > 0 {
        ""
      } else if query == "" {
        "还没有对话"
      } else {
        "没有匹配的对话"
      },
    ),
  }
}
