///|
/// The model proposes edits, but only a verbatim quotation from the current
/// user turn can change its own conversation. Receipts take a separate path.
fn proposed_edits(input : Json) -> Json {
  let edits : Array[Json] = []
  let rows = decode_rows(input)
  let custom = flag(input, "custom")
  let text = str(input, "text")
  fn add(title : String, quote : String) -> Unit {
    if title != "" {
      edits.push({
        "action": "add",
        "title": Json::string(title),
        "source": Json::string(quote),
      })
    }
  }
  for index, item in array_field(input, "changes") {
    if index >= 50 {
      break
    }
    let op = str(item, "action")
    let title = str(item, "title").trim().to_owned()
    let quote = str(item, "quote")
    if quote.trim().length() < 2 ||
      !text.contains(quote) ||
      title.length() > 100 {
      continue
    }
    if op == "add" {
      if !custom {
        let parts = independent(quote)
        if parts.length() > 1 || numbered_items(quote) is Some(_) {
          for part in parts {
            add(brief(part), part)
          }
          continue
        }
      }
      add(title, quote)
      continue
    }
    let id = str(item, "id")
    if id != "" &&
      (op == "cancel" || (op == "rename" && title != "")) &&
      rows.any(fn(r) {
        r.id == id && r.task.state == "待办" && !r.held && !r.manual
      }) {
      edits.push({
        "action": Json::string(op),
        "id": Json::string(id),
        "title": Json::string(title),
        "source": Json::string(quote),
      })
    }
  }
  { "engine": "mousecheck/moonbit", "rows": Json::array(edits) }
}

///|
/// Transition into follow-up mode only for new work or an explicit resume.
/// The final block/wait/once decision still runs against the latest rows.
fn follow_policy(input : Json) -> Json {
  let text = str(input, "text").trim().to_owned()
  let mut armed = flag(input, "armed")
  let mut review = str(input, "review")
  if flag(input, "user") {
    if flag(input, "added") ||
      rx(
        text, "^(?:继续|接着做|接着来|继续做|再试试|做下去)[吧呀啊。！! ]*$",
      ) {
      armed = true
    } else if rx(
        text, "^(?:为什么|怎么|什么|哪里|有多少|你好|谢谢|只是问|我只是问)|[?？]$",
      ) {
      armed = false
    }
  } else if armed &&
    !flag(input, "custom") &&
    review == "allow" &&
    rx(
      text, "^(?:[，。！! ]|对不起|抱歉|我错了|我的疏忽|我知道了|我这就做|马上做|我现在继续|还在处理|我会继续)+$",
    ) {
    review = "continue"
  }
  {
    "engine": "mousecheck/moonbit",
    "armed": Json::boolean(armed),
    "review": Json::string(review),
  }
}
