///|
/// A rich client can submit one proposed title at a time, including candidates
/// from an optional model. It cannot directly resurrect a deleted or locked row.
fn admit(input : Json) -> Json {
  let title = str(input, "title").trim().to_owned()
  let key = str(input, "key")
  let source = str(input, "source")
  let mut action = "insert"
  let mut id = ""
  if title == "" ||
    key == "" ||
    source == "" ||
    title.has_prefix("[别漏了·收工核对]") {
    action = "ignore"
  } else {
    for old in array_field(input, "existing") {
      if key != str(old, "key") &&
        source != str(old, "source") &&
        source != str(old, "signature") {
        continue
      }
      if flag(old, "removed") ||
        flag(old, "manual") ||
        flag(old, "held") ||
        !flag(old, "closed") {
        action = "ignore"
        id = ""
        break
      }
      action = "reopen"
      id = str(old, "id")
    }
  }
  {
    "engine": "mousecheck/moonbit",
    "action": Json::string(action),
    "id": Json::string(id),
    "title": Json::string(title),
  }
}
