///|
/// Decode one real host event. The I/O adapter owns the file lock only.
/// No replay, model, UI or client-generated decision is required.
#export_name("hook")
pub fn hook(raw : String, previous : String) -> String {
  let event = @json.parse(raw) catch { _ => return "{}" }
  let sid = str(event, "session_id")
  if sid == "" || sid.length() > 180 || str(event, "agent_id") != "" {
    return "{}"
  }
  let state = @json.parse(previous) catch { _ => return "{}" }
  if str(state, "session") != "" && str(state, "session") != sid {
    return "{}"
  }
  let kind = str(event, "hook_event_name")
  if kind != "Stop" && kind != "UserPromptSubmit" {
    return "{}"
  }
  let user = kind == "UserPromptSubmit"
  let turn = str(event, "turn_id")
  if !user &&
    turn != "" &&
    str(state, "turn") != "" &&
    turn != str(state, "turn") &&
    !flag(event, "stop_hook_active") {
    return "{}"
  }
  let text = str(event, if user { "prompt" } else { "last_assistant_message" })
    .trim()
    .to_owned()
  let text = if user { reply_text(text) } else { text }
  if text == "" ||
    text.length() > 48000 ||
    text.has_prefix("[别漏了·收工核对]") ||
    text.has_prefix("<") ||
    text.has_prefix("# AGENTS") {
    return "{}"
  }
  let ask : Json = {
    "rows": prop(state, "rows"),
    "role": Json::string(if user { "user" } else { "assistant" }),
    "text": Json::string(text),
    "armed": prop(state, "armed"),
    "stopped": prop(state, "stopped"),
    "subject": prop(state, "subject"),
    "recentId": prop(state, "recentId"),
    "offer": prop(state, "offer"),
    "topic": prop(state, "topic"),
    "filler": prop(state, "filler"),
    "sent": prop(state, "sent"),
    "paused": prop(state, "paused"),
    "continued": prop(event, "stop_hook_active"),
  }
  let next = advance(ask)
  let result : Json = if str(next, "decision") == "block" && !user {
    { "decision": "block", "reason": prop(next, "reason") }
  } else {
    Json::empty_object()
  }
  let snapshot : Json = {
    "session": Json::string(sid),
    "turn": if user {
      Json::string(turn)
    } else {
      prop(state, "turn")
    },
    "rows": prop(next, "rows"),
    "paused": prop(state, "paused"),
    "armed": prop(next, "armed"),
    "stopped": prop(next, "stopped"),
    "subject": prop(next, "subject"),
    "recentId": prop(next, "recentId"),
    "sent": prop(next, "sent"),
    "offer": prop(next, "offer"),
    "topic": prop(next, "topic"),
    "filler": prop(next, "filler"),
  }
  let output : Json = {
    "state": snapshot,
    "response": result,
    "engine": prop(next, "engine"),
  }
  output.stringify()
}
