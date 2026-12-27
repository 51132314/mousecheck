///|
/// A transcript read the way the Windows window reads a conversation: each
/// message in turn through the same pipeline (desk.mbt, pipeline.mbt), so
/// 「搜索框不要了」 cancels and 「修复登录 再加个搜索框」 gives two tasks.
/// Each task as (status, title, evidence); status is 完成, 待办 or 取消.
fn checklist_rows(transcript : String) -> Array[(String, String, String)] {
  let d = desk()
  let mut now = 1798000000000.0
  for m in transcript_messages(transcript) {
    now = now + 20000.0
    ignore(desk_send(d, m.0 == "user", m.1, now~))
  }
  d.items
  .filter(fn(i) { !flag(i, "removed") })
  .map(fn(i) {
    let status = if flag(i, "done") {
      "完成"
    } else if flag(i, "cancelled") {
      "取消"
    } else {
      "待办"
    }
    (status, str(i, "title"), str(i, "proof").replace_all(old="\u200B", new=""))
  })
}

///|
/// The checklist of a transcript, one task per line: status, title and
/// evidence separated by tabs, as `audit` writes it.
#export_name("checklist")
pub fn checklist(transcript : String) -> String {
  checklist_rows(transcript)
  .map(fn(r) {
    r.0 +
    "\t" +
    r.1.replace_all(old="\t", new=" ") +
    "\t" +
    r.2.replace_all(old="\t", new=" ").replace_all(old="\n", new=" ")
  })
  .join("\n")
}

///|
/// The same checklist as a versioned JSON report, in the shape of `report`.
#export_name("checklist_report")
pub fn checklist_report(transcript : String) -> String {
  let rows : Array[Json] = []
  let mut left = 0
  let mut done = 0
  let mut cancelled = 0
  for i, r in checklist_rows(transcript) {
    let code = match r.0 {
      "完成" => {
        done += 1
        "done"
      }
      "取消" => {
        cancelled += 1
        "cancelled"
      }
      _ => {
        left += 1
        "open"
      }
    }
    rows.push({
      "id": Json::number((i + 1).to_double()),
      "title": Json::string(r.1),
      "status": Json::string(code),
      "evidence": Json::string(r.2),
    })
  }
  let data : Json = {
    "version": 1,
    "open": Json::number(left.to_double()),
    "done": Json::number(done.to_double()),
    "cancelled": Json::number(cancelled.to_double()),
    "items": Json::array(rows),
  }
  data.stringify()
}
