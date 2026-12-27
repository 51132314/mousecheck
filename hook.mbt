///|
/// Decode one real host event. The I/O adapter owns the file lock only.
/// No replay, model, UI or client-generated decision is required.
#export_name("hook")
pub fn hook(raw : String, previous : String, now : Double) -> String {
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
  // The same handling as the Windows window (desk.mbt, pipeline.mbt).
  let d = desk_from_state(state)
  let reason = desk_send(
    d,
    user,
    text,
    again=flag(event, "stop_hook_active"),
    now~,
  )
  let result : Json = if reason != "" && !user {
    { "decision": "block", "reason": Json::string(reason) }
  } else {
    Json::empty_object()
  }
  let snapshot = desk_to_state(
    d,
    sid,
    if user {
      Json::string(turn)
    } else {
      prop(state, "turn")
    },
  )
  let output : Json = {
    "state": snapshot,
    "response": result,
    "engine": "mousecheck/moonbit",
  }
  output.stringify()
}
