///|
/// Codex recovery: one line of a Codex session log becomes a user prompt or a
/// final answer event, if it belongs to the chosen thread and is new enough.
/// C# only tails the file and skips lines without "event_msg" near the start.

///|
extern "js" fn before(a : String, b : String) -> Bool =
  #| (a, b) => a < b

///|
fn codex_event(input : Json) -> Json {
  let none : Json = { "engine": "mousecheck/moonbit", "event": Json::null() }
  let sid = str(input, "sid")
  let start = str(input, "start")
  let e = @json.parse(str(input, "line")) catch { _ => return none }
  let at = str(e, "timestamp")
  if str(e, "type") != "event_msg" ||
    before(at, start) ||
    !rx_exact(at, "^\\d{4}-\\d\\d-\\d\\dT\\d\\d:\\d\\d:\\d\\d\\.\\d{3}Z$") {
    return none
  }
  let p = prop(e, "payload")
  let turn = str(p, "turn_id")
  if turn == "" {
    return none
  }
  let user = str(p, "type") == "item_completed"
  let body = if user {
    let item = prop(p, "item")
    if str(p, "thread_id") != sid || str(item, "type") != "UserMessage" {
      return none
    }
    array_field(item, "content")
    .filter(fn(c) { str(c, "type") == "text" })
    .map(fn(c) { str(c, "text") })
    .join("\n")
  } else if str(p, "type") == "task_complete" {
    str(p, "last_agent_message")
  } else {
    ""
  }
  if body.trim() == "" || body.length() > 48000 {
    return none
  }
  let event : Map[String, Json] = {
    "session_id": Json::string(sid),
    "turn_id": Json::string(turn),
    "delivery": "follow",
    "continued": "1",
    "scope": Json::string(str(input, "scope")),
    "at": Json::string(at),
    "hook_event_name": Json::string(
      if user {
        "UserPromptSubmit"
      } else {
        "Stop"
      },
    ),
  }
  event[if user { "prompt" } else { "last_assistant_message" }] = Json::string(
    body,
  )
  { "engine": "mousecheck/moonbit", "event": Json::object(event) }
}
