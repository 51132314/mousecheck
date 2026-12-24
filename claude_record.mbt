///|
/// Claude Code keeps each conversation in a JSONL record. Its notifications
/// carry only the last text block of a reply and no title, so the window reads
/// the record: the title (the person's own name first, then Claude's), and the
/// whole reply since the latest user message or reminder. C# only reads the
/// file, and only inside Claude Code's own projects folder.

///|
fn block_texts(content : Json) -> Array[String] {
  match content {
    String(s) => [s]
    Array(items) =>
      items.filter_map(fn(b) {
        if str(b, "type") == "text" {
          Some(str(b, "text"))
        } else {
          None
        }
      })
    _ => []
  }
}

///|
/// A message the person typed: plain text, not a tool result or a meta note.
fn typed_by_person(entry : Json) -> Bool {
  if str(entry, "type") != "user" || flag(entry, "isMeta") {
    return false
  }
  match prop(prop(entry, "message"), "content") {
    String(s) => !s.has_prefix("<")
    Array(items) =>
      items.length() > 0 &&
      items.all(fn(b) { str(b, "type") == "text" }) &&
      !block_texts(Json::array(items)).join("").has_prefix("<")
    _ => false
  }
}

///|
fn claude_record(input : Json) -> Json {
  let lines = str(input, "text").split("\n").map(fn(l) { l.to_owned() }).collect()
  // A record read from the middle starts with a partial line.
  let start = if flag(input, "partial") { 1 } else { 0 }
  let mut custom = ""
  let mut ai = ""
  let mut summary = ""
  let reply : Array[String] = []
  for i = start; i < lines.length(); i = i + 1 {
    let line = lines[i].trim().to_owned()
    if line == "" {
      continue
    }
    let entry = @json.parse(line) catch { _ => continue }
    match str(entry, "type") {
      "custom-title" =>
        if str(entry, "customTitle") != "" {
          custom = str(entry, "customTitle")
        }
      "ai-title" =>
        if str(entry, "aiTitle") != "" {
          ai = str(entry, "aiTitle")
        }
      "summary" =>
        if str(entry, "summary") != "" {
          summary = str(entry, "summary")
        }
      "assistant" =>
        for t in block_texts(prop(prop(entry, "message"), "content")) {
          if t.trim() != "" {
            reply.push(t.trim().to_owned())
          }
        }
      "attachment" => {
        let kind = str(prop(entry, "attachment"), "type")
        // A reminder starts a new reply. Messages typed mid-turn do not:
        // everything said after the person's message still answers it.
        if kind == "hook_blocking_error" {
          reply.clear()
        }
      }
      _ =>
        if typed_by_person(entry) {
          reply.clear()
        }
    }
  }
  let title = if custom != "" {
    custom
  } else if ai != "" {
    ai
  } else {
    summary
  }
  {
    "engine": "mousecheck/moonbit",
    "title": Json::string(title),
    "reply": Json::string(reply.join("\n\n")),
  }
}
