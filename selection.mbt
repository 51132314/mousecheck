///|
/// Which tracked conversation is open in the foreground window. C# reports the
/// process, the window title and, for editors, the selected UI elements; only
/// known labels for a connected source are matched, never chat bodies.

///|
extern "js" fn rx_exact(s : String, pattern : String) -> Bool =
  #| (s, pattern) => new RegExp(pattern,'u').test(s)

///|
extern "js" fn regex_escape(s : String) -> String =
  #| (s) => s.replace(/[.*+?^${}()|[\]\\\/-]/g,'\\$&')

///|
extern "js" fn split_title(s : String) -> FixedArray[String] =
  #| (s) => s.split(/\s+(?:[-—–|·])\s+/u)

///|
let generic_titles = "^(?:New (?:Chat|Session|Conversation)|新对话|新会话|新聊天|Chat|Agent|Gemini|OpenCode|Copilot|Cursor|Windsurf|Antigravity|Terminal|PowerShell|对话|聊天)$"

///|
let tool_prefix = "^(?:Gemini(?: CLI)?|OpenCode|Antigravity|Cursor|Windsurf|Copilot|Chat)$"

///|
/// A title worth matching: short, printable, not a generic tool name and free
/// of anything that looks like a secret.
fn clean_caption(value : String) -> String {
  if value.trim() == "" ||
    value.length() > 150 ||
    value
    .iter()
    .any(fn(c) {
      c.to_int() < 0x20 || (c.to_int() >= 0x7f && c.to_int() <= 0x9f)
    }) {
    return ""
  }
  let t = sub(value.trim().to_owned(), "\\s+", " ")
  if t.length() < 2 || scrub(t) != t || rx(t, generic_titles) {
    return ""
  }
  t
}

///|
fn term_title(t : String) -> String {
  let head = match t.find(" | ") {
    Some(i) => t[:i].to_owned()
    None => t
  }
  sub(head, "^[\\u2800-\\u28ff]\\s*", "").trim().to_owned()
}

///|
fn host_key(process : String) -> String {
  match process.to_lower() {
    "antigravity" | "antigravity-insiders" => "ag"
    "cursor" | "cursor-insiders" => "cursor"
    "windsurf" | "windsurf - next" => "windsurf"
    "code" | "code - insiders" => "copilot"
    "opencode" | "opencode desktop" => "opencode"
    "windowsterminal" | "windowsterminalpreview" => "terminal"
    _ => ""
  }
}

///|
fn accept_host(host : String, key : String) -> Bool {
  host != "" &&
  (
    host == key ||
    (
      host == "terminal" &&
      (key == "gemini" || key == "opencode" || key == "ag")
    )
  )
}

///|
/// A Codex conversation whose known title is unique among the labels.
fn resolve_name(title : String, term : Bool, labels : Json) -> String {
  let hits : Array[String] = []
  if labels is Object(m) {
    for sid, v in m {
      if v is Array(a) && a.length() == 3 {
        let name = if a[0] is String(s) { s } else { "" }
        let src = if a[1] is String(s) { s } else { "" }
        let shared = if a[2] is String(s) { s } else { "" }
        if name == title &&
          (src == "Codex" || (src == "codex-tui") == term) &&
          shared == "unique" {
          hits.push(sid)
        }
      }
    }
  }
  if hits.length() == 1 {
    hits[0]
  } else {
    ""
  }
}

///|
priv struct Target {
  sid : String
  key : String
  id : String
  title : String
  original : String
  task : String
  allowed : Bool
}

///|
/// Conversations from editors and terminals that can be followed by title.
fn targets(input : Json) -> Array[Target] {
  let out : Array[Target] = []
  for r in array_field(input, "targets") {
    let sid = str(r, "sid")
    let key = if sid.has_prefix("google/") {
      "ag"
    } else if sid.has_prefix("link/") {
      match sid.split("/").collect() {
        [_, k, ..] => k.to_owned()
        _ => ""
      }
    } else {
      continue
    }
    if !["cursor", "opencode", "windsurf", "copilot", "gemini", "ag"].contains(
        key,
      ) {
      continue
    }
    let id = match sid.rev_find("/") {
      Some(i) => sid[i + 1:].to_owned()
      None => sid
    }
    out.push({
      sid,
      key,
      id,
      title: clean_caption(str(r, "caption")),
      original: clean_caption(str(r, "original")),
      task: clean_caption(str(r, "task")),
      allowed: flag(r, "allowed", fallback=true),
    })
  }
  out
}

///|
fn match_target(
  host : String,
  rows : Array[Target],
  labels : Array[String],
) -> String {
  let hits : Array[String] = []
  for raw in labels {
    let text = clean_caption(raw)
    if text == "" {
      continue
    }
    for t in rows {
      if !accept_host(host, t.key) {
        continue
      }
      let named = t.id.length() >= 8 &&
        rx_exact(
          text,
          "(?<![\\p{L}\\p{Mn}\\p{Nd}\\p{Pc}-])" +
          regex_escape(t.id) +
          "(?![\\p{L}\\p{Mn}\\p{Nd}\\p{Pc}-])",
        )
      if (text == t.title || text == t.original || text == t.task || named) &&
        !hits.contains(t.sid) {
        hits.push(t.sid)
      }
    }
  }
  if hits.length() == 1 && rows.any(fn(t) { t.allowed && t.sid == hits[0] }) {
    hits[0]
  } else {
    ""
  }
}

///|
fn caption_parts(title : String) -> Array[String] {
  let out = [title]
  let clean = sub(title.trim().to_owned(), "^[\\u2800-\\u28ff]\\s*", "")
  let parts = split_title(clean)
  out.push(parts[0])
  if parts.length() > 1 && rx(parts[0], tool_prefix) {
    out.push(parts[1])
  }
  out.push(
    sub(
      clean, "^(?:Gemini(?: CLI)?|OpenCode|Antigravity|Cursor|Windsurf|Copilot|Chat)\\s*[:：]\\s*",
      "",
    ),
  )
  out
}

///|
/// One decision per tick. "next" asks C# for the selected UI elements of an
/// editor or the selected Codex sidebar entries when they are needed.
fn select_chat(input : Json) -> Json {
  let reply = fn(sid : String, next : String) -> Json {
    {
      "engine": "mousecheck/moonbit",
      "sid": Json::string(sid),
      "next": Json::string(next),
    }
  }
  let process = str(input, "process")
  let title = str(input, "title")
  let labels = prop(input, "labels")
  let host = host_key(process)
  let rows = targets(input)
  if host == "terminal" {
    let other = if rows.any(fn(t) { accept_host(host, t.key) }) {
      match_target(host, rows, caption_parts(title))
    } else {
      ""
    }
    let code = resolve_name(term_title(title), true, labels)
    return reply(
      if code != "" && other != "" {
        ""
      } else if code != "" {
        code
      } else {
        other
      },
      "",
    )
  }
  if host != "" {
    if !rows.any(fn(t) { accept_host(host, t.key) }) {
      return reply("", "")
    }
    let items = match prop(input, "items") {
      Array(a) => a
      _ => return reply("", "editor")
    }
    let picked : Array[String] = []
    for item in items {
      let name = str(item, "name")
      if (
          !rx(
            str(item, "cls"),
            "chat|conversation|session|agent|composer|thread|cascade",
          ) &&
          !flag(item, "tab")
        ) ||
        name.length() > 150 {
        continue
      }
      picked.append(caption_parts(name))
      picked.push(str(item, "aid"))
    }
    return reply(
      match_target(
        host,
        rows,
        if picked.is_empty() {
          caption_parts(title)
        } else {
          picked
        },
      ),
      "",
    )
  }
  if process == "ChatGPT" || process == "Codex" {
    let names = match prop(input, "names") {
      Array(a) => a
      _ => return reply("", "codex")
    }
    let found = names.map(fn(n) {
      resolve_name(
        if n is String(s) {
          s.trim().to_owned()
        } else {
          ""
        },
        false,
        labels,
      )
    })
    return reply(if found.length() == 1 { found[0] } else { "" }, "")
  }
  reply("", "")
}

///|
/// A caption received from a tool, cleaned before it is shown.
fn caption_role(input : Json) -> Json {
  {
    "engine": "mousecheck/moonbit",
    "caption": Json::string(clean_caption(str(input, "text"))),
  }
}

///|
/// Display names of the connected tools, by the key in their session ids.
let tool_names : Array[(String, String)] = [
  ("gemini", "Gemini CLI"),
  ("cursor", "Cursor"),
  ("copilot", "VS Code Copilot"),
  ("opencode", "OpenCode"),
  ("windsurf", "Windsurf"),
  ("other", "通用接入"),
  ("claudecode", "Claude Code"),
]

///|
/// Where a conversation came from, as shown to the user. A plain id is only
/// called Codex with evidence: it arrived through a Codex connection, it was
/// read from Codex's own logs, or Codex lists it. Otherwise it is unknown.
fn source_label(input : Json) -> Json {
  let sid = str(input, "sid")
  let platform = str(input, "platform")
  let label = if sid == "" {
    "手动添加"
  } else if platform != "" {
    platform
  } else if sid.has_prefix("google/") {
    "Antigravity"
  } else {
    let mut named = ""
    for pair in tool_names {
      if sid.has_prefix("link/" + pair.0 + "/") {
        named = pair.1
      }
    }
    if named != "" {
      named
    } else if flag(input, "ticket") ||
      str(input, "indexed").to_lower().has_prefix("codex") {
      "Codex"
    } else {
      "未知"
    }
  }
  { "engine": "mousecheck/moonbit", "label": Json::string(label) }
}

///|
extern "js" fn first_graphemes(s : String, n : Int32) -> String =
  #| (s, n) => { const g=[...new Intl.Segmenter().segment(s)].map(x=>x.segment); return g.length>n?g.slice(0,n).join('')+'…':s }

///|
/// Sources a person can choose when renaming a conversation. "" means automatic.
let source_choices : Array[String] = [
  "", "Codex", "Claude Code", "Cursor", "Gemini CLI", "Antigravity", "OpenCode",
  "VS Code Copilot", "Windsurf", "通用接入", "未知",
]

///|
/// Short tool names for group headings, so a narrow window keeps the title.
fn short_source(name : String) -> String {
  match name {
    "Claude Code" => "Claude"
    "VS Code Copilot" => "Copilot"
    "Gemini CLI" => "Gemini"
    other => other
  }
}

///|
/// The source and title shown for a conversation. What the person set by
/// right-clicking comes first; otherwise the automatic rules decide.
fn chat_label(input : Json) -> Json {
  let sid = str(input, "sid")
  let chosen = str(input, "customSource")
  let source = if chosen != "" && source_choices.contains(chosen) {
    chosen
  } else {
    str(source_label(input), "label")
  }
  let custom = sub(str(input, "customTitle").trim().to_owned(), "\\s+", " ")
  let index = str(input, "indexName")
  let shared_suffix = if flag(input, "indexShared") {
    " · " +
    (if sid.length() > 5 { sid[sid.length() - 5:].to_owned() } else { sid })
  } else {
    ""
  }
  // A short label from the first task stays fixed once chosen (C# keeps it).
  let short_name = if str(input, "alias") != "" &&
    str(input, "alias") != "新对话" {
    str(input, "alias")
  } else if str(input, "firstTitle") == "" {
    "新对话"
  } else {
    first_graphemes(sub(str(input, "firstTitle"), "\\s+", " "), 10)
  }
  let caption = str(input, "caption")
  let order = match prop(input, "order") {
    Number(n, ..) => n.to_int()
    _ => 1
  }
  let compose = fn(src : String) -> (String, String) {
    if sid == "" {
      ("手动添加", "手动添加")
    } else if custom != "" {
      (src + " · " + custom, custom)
    } else if index != "" {
      (src + " · " + index + shared_suffix, index + shared_suffix)
    } else if caption != "" {
      (src + " · " + caption, caption)
    } else {
      let heading = src + " " + order.to_string() + "  ·  " + short_name
      (heading, if short_name == "新对话" { heading } else { short_name })
    }
  }
  let (heading, title) = compose(source)
  // Group headings use the short tool name; details and dialogs keep the full one.
  let (brief, _) = compose(short_source(source))
  {
    "engine": "mousecheck/moonbit",
    "source": Json::string(source),
    "heading": Json::string(heading),
    "brief": Json::string(brief),
    "title": Json::string(title),
    "alias": Json::string(short_name),
    "choices": Json::array(source_choices.map(Json::string)),
  }
}
