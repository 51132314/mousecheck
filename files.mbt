///|
/// Hands off a file: 「不要改那个文件」 after the assistant said it changed it
/// asks for the change to be undone; said while handing a file over, it is a
/// heads-up and records nothing. The memory keeps what the assistant said it
/// changed (its last reply and the recent ones) and what the person said not
/// to touch, so a later reply that changes it after all is caught.

///|
/// File names in a sentence: 「a.txt」「docs/index.html」「README.md」.
/// Version numbers (0.9.3) and web addresses are not files.
fn files_in(s : String) -> Array[String] {
  if s.contains("://") {
    return []
  }
  let out : Array[String] = []
  for
    f in all_matches(
      s, "(?<![A-Za-z0-9_./\\\\-])[A-Za-z0-9_][A-Za-z0-9_./\\\\-]*\\.[A-Za-z][A-Za-z0-9]{0,7}(?![A-Za-z0-9_])",
    ) {
    let f = f.trim(chars=".").to_owned()
    if f.contains(".") && !out.contains(f) {
      out.push(f)
    }
  }
  out
}

///|
/// What a reply says it changed or deleted: (改 or 删, name). 「我不会改
/// b.txt」「a.txt 改回来了」 and plans are not changes. A file named with
/// 「……里的……」 was edited, not deleted.
fn changed_things(text : String) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  let push = fn(kind : String, name : String) {
    let n = name.trim(chars=" 「」“”\"'").to_owned()
    if n.length() >= 2 && !out.any(fn(x) { x.1.to_lower() == n.to_lower() }) {
      out.push((kind, n))
    }
  }
  for line in text.split("\n") {
    for sentence in divide(line.to_owned(), "[。！!；;]") {
      let s = sentence
        .trim()
        .to_owned()
        .replace_all(old="**", new="")
        .replace_all(old="\u0060", new="")
      if s == "" ||
        rx(
          s, "不会|不改|没改|没有改|没动|没有动|不动|(?<![错区特分告类级识辨鉴性差派个])别(?!人|的|处|名)|不要|如果|假如|比如|例如|[?？]|吗$|改回|撤回|恢复|还原|回滚|撤销|打算|准备|我会|我将|计划|要不要|是否",
        ) ||
        !rx(
          s, "改|修改|更新|删|删除|删掉|移除|重写|替换|覆盖|编辑|写入|调整",
        ) {
        continue
      }
      let files = files_in(s)
      for f in files {
        let parts = around(s, f)
        let (before, after) = if parts.length() > 1 {
          (parts[0], parts[1])
        } else {
          ("", "")
        }
        let gone = !rx(after, "^\\s*(?:文件)?\\s*(?:里|中|内|的|里面)") &&
          (
          // 「删掉了 old.png 和 logo-old.png」: both are gone.
            rx(
              before, "(?:删|删除|删掉|移除)(?:了)?\\s*(?:文件)?\\s*(?:[A-Za-z0-9_./\\\\-]+\\s*(?:和|、|，|,|及|以及|还有)\\s*)*$",
            ) ||
            rx(
              after, "^\\s*(?:文件)?\\s*(?:也)?(?:已经|已)?(?:被)?(?:删|删除|删掉|移除)",
            )
          )
        push(if gone { "删" } else { "改" }, f)
      }
      if files.is_empty() {
        let ba = captures(
          s, "(?:把|将)([^，,：:]{1,12}?)(?:给)?(删除|删掉|删了|移除|改|修改|更新|重写|替换|覆盖|调整|换)",
        )
        let done = captures(
          s, "(改了|修改了|更新了|删了|删掉了|删除了|移除了|重写了|替换了|覆盖了)\\s*([^，,。；;：:\\s]{2,12})",
        )
        let plain = "^(?:它|这个|那个|这|那|一下|代码|东西)$|里|中|的"
        if ba.length() > 2 && !rx(ba[1].trim().to_owned(), plain) {
          push(if rx(ba[2], "删|移除") { "删" } else { "改" }, ba[1])
        } else if done.length() > 2 && !rx(done[2], plain) {
          push(if rx(done[1], "删|移除") { "删" } else { "改" }, done[2])
        }
      }
    }
  }
  out
}

///|
fn encode_changes(list : Array[(String, String)]) -> String {
  list.map(fn(x) { x.0 + "\t" + x.1 }).join("\n")
}

///|
fn decode_changes(s : String) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  for line in s.split("\n") {
    let parts = line.split("\t").map(fn(p) { p.to_owned() }).collect()
    if parts.length() == 2 && parts[1] != "" {
      out.push((parts[0], parts[1]))
    }
  }
  out
}

///|
/// 「文件a」 is a.txt; 「README」 is README.md.
fn same_thing(said : String, name : String) -> Bool {
  let u = sub(said.to_lower(), "\\s|文件|这个|那个|的", "")
  let n = name.to_lower()
  let base = sub(n, "\\.[a-z][a-z0-9]{0,7}$", "")
  u != "" &&
  (u == n || u == base || (u.length() >= 3 && (n.contains(u) || u.contains(n))))
}

///|
/// The very name, or the name without its extension: 「文件a」 for a.txt.
fn same_name(said : String, name : String) -> Bool {
  let u = sub(said.to_lower(), "\\s|文件|这个|那个|的", "")
  let n = name.to_lower()
  u != "" && (u == n || u == sub(n, "\\.[a-z][a-z0-9]{0,7}$", ""))
}

///|
/// 「那个文件」「这个」「它」: a thing named only by pointing.
fn pointing(x : String) -> Bool {
  rx(
    x, "^(?:那个|这个|那|这|该|这份|那份)?(?:文件|东西)$|^(?:它|那个|这个)$",
  )
}

///|
/// The message hands a file over: 「这是 b.txt」「发给你」「你看看」「参考一下」,
/// or nothing but a file name or path.
fn hands_over(s : String) -> Bool {
  let t = s.trim().to_owned()
  // 「把 a.txt 里的错别字改掉」 names a file to work on; it hands nothing over.
  rx(
    t, "发给你|发你|给你看|你看看|你看一下|看一下|参考一下|附件|^这是|给你",
  ) ||
  rx(
    t, "^[\"'「]?(?:[A-Za-z]:\\\\|/|\\./)?[A-Za-z0-9_./\\\\-]+\\.[A-Za-z][A-Za-z0-9]{0,7}[\"'」]?$",
  )
}

///|
/// 「不要改那个文件」「a.txt 别动」「别删 README」: (verb, thing). A lasting
/// rule (「以后不要改 README」「不要修改任何东西」) and a bare 「别改了」 are not
/// about one thing.
fn hands_off_rule(piece : String) -> (String, String)? {
  let p = piece.trim(chars=" 。！!～~").to_owned()
  if rx(
      p, "以后|今后|每次|永远|一律|再也|任何|所有|一切|从今以后|从现在起|[?？]|吗$",
    ) {
    return None
  }
  let lead = captures(
    p, "^(?:你)?(?:先|千万|可)?(?:别|不要|不准|不许)(?:再)?(改|修改|动|碰|删|删掉|删除|覆盖|重写)(?:了|掉)?\\s*(.{1,30}?)(?:了|啊|呀|吧|哦)?$",
  )
  let tail = captures(
    p, "^(.{1,30}?)\\s*(?:你)?(?:先|千万|可)?(?:别|不要|不准|不许)(?:再)?(改|修改|动|碰|删|删掉|删除|覆盖|重写)(?:了|掉)?(?:啊|呀|吧|哦)?$",
  )
  let (verb, x) = if lead.length() > 2 {
    (lead[1], lead[2])
  } else if tail.length() > 2 {
    (tail[2], tail[1])
  } else {
    return None
  }
  let x = x.trim().to_owned()
  if x == "" ||
    rx(x, "^(?:成|为|掉|一下|好|完|把)") ||
    rx(x, "[，,。]") {
    return None
  }
  Some((verb, x))
}

///|
fn undo_title(kind : String, name : String) -> String {
  if kind == "删" {
    "恢复 " + name
  } else {
    "撤回对 " + name + " 的修改"
  }
}

///|
/// The change a hands-off rule asks to undo, if the assistant made it:
/// pointing (「那个文件」) means the one thing the last reply changed, unless
/// a file was just handed over; a name means what any recent reply changed
/// under that name.
fn undo_target(
  x : String,
  handed : Bool,
  last : Array[(String, String)],
  recent : Array[(String, String)],
) -> (String, String)? {
  if pointing(x) {
    if !handed && last.length() == 1 {
      Some(last[0])
    } else {
      None
    }
  } else {
    // 「old.png」 is old.png, not logo-old.png.
    let exact = recent.filter(fn(c) { same_name(x, c.1) })
    let hit = if exact.length() > 0 {
      exact
    } else {
      recent.filter(fn(c) { same_thing(x, c.1) })
    }
    if exact.length() > 0 || hit.length() == 1 {
      Some(hit[hit.length() - 1])
    } else {
      None
    }
  }
}

///|
fn add_hands_off(
  mem : Map[String, Json],
  names : Array[String],
  now : Double,
) -> Unit {
  let kept = peek(mem, "hands_off", now)
    .split("\n")
    .map(fn(s) { s.to_owned() })
    .filter(fn(s) { s != "" })
    .collect()
  for n in names {
    if n != "" && !kept.any(fn(k) { k.to_lower() == n.to_lower() }) {
      kept.push(n)
    }
  }
  let start = if kept.length() > 12 { kept.length() - 12 } else { 0 }
  remember(mem, "hands_off", kept[start:].to_owned().join("\n"), now)
}

///|
/// The person's message: a hands-off rule, or 「我说的是文件a」 correcting what
/// the last message pointed at. Returns the tasks to add or rename, or None
/// when the message is neither.
fn file_turn(
  text : String,
  before : String,
  mem : Map[String, Json],
  now : Double,
  list : Array[Item],
) -> Json? {
  let last = decode_changes(peek(mem, "changed_last", now))
  let recent = decode_changes(peek(mem, "changed", now))
  // 「我说的是文件a」: the thing the last message pointed at is named now.
  let named = captures(
    text.trim(chars=" 。！!").to_owned(),
    "^(?:不是[，, ]*|不对[，, ]*)?(?:我)?(?:说的是|是说|指的是|讲的是|说的)\\s*([^，,。？?]{1,30}?)(?:啊|呀|吧|呢|啦|哦)?$",
  )
  let corrected = named.length() > 1 && before != ""
  let sentence = if corrected {
    let x = named[1].trim().to_owned()
    let point = captures(
      before, "^(.*?)(那个文件|这个文件|那文件|这文件|该文件|那个|这个|它)(.*)$",
    )
    if point.length() > 3 {
      // 「把那个按钮改成蓝色」 → 「我说的是登录按钮」: the noun after the
      // pointer is part of the new name.
      let rest = point[3]
      let mut drop = 0
      let rc = rest.to_array()
      let xc = x.to_array()
      for k = 1; k <= rc.length() && k <= xc.length(); k = k + 1 {
        if String::from_array(rc[:k].iter().collect()) ==
          String::from_array(xc[xc.length() - k:].iter().collect()) {
          drop = k
        }
      }
      point[1] + x + String::from_array(rc[drop:].iter().collect())
    } else {
      match hands_off_rule(before) {
        Some((_, old)) => before.replace(old~, new=x)
        None => return None
      }
    }
  } else {
    text
  }
  let titles : Array[String] = []
  let mut rule = false
  let pieces = rule_pieces(sentence)
  for p in pieces {
    match hands_off_rule(p) {
      Some((_, x)) => {
        rule = true
        let handed = !corrected && (hands_over(text) || hands_over(before))
        match undo_target(x, handed, last, recent) {
          Some((kind, name)) => {
            let t = undo_title(kind, name)
            if !titles.contains(t) {
              titles.push(t)
            }
          }
          None => {
            // A heads-up: remembered, so a reply that changes it after all
            // is caught.
            let names = if pointing(x) {
              let handed_files = files_in(text)
              if handed_files.length() > 0 {
                handed_files
              } else {
                files_in(before)
              }
            } else {
              [x]
            }
            add_hands_off(mem, names, now)
          }
        }
      }
      None => ()
    }
  }
  if titles.length() > 0 {
    for t in titles {
      simulate_add(list, t, t)
    }
    let original = if corrected { before + "\n" + text } else { text }
    return Some({
      "handled": Json::boolean(corrected),
      "subject": "",
      "ops": Json::array(titles.map(fn(t) { add_op(t, t, original) })),
      "aimTitles": Json::array(titles.map(Json::string)),
      "watching": "add",
      "returned": true,
      "save": true,
    })
  }
  if !corrected {
    return None
  }
  if rule {
    // The corrected rule is a heads-up as well; nothing to record.
    return Some({
      "handled": true,
      "subject": "",
      "ops": [],
      "returned": true,
      "save": true,
    })
  }
  // 「把那个按钮改成蓝色」「我说的是登录按钮」: the task made from the last
  // message is renamed; with none, the corrected request is recorded.
  let title = plain_request(sentence, false)
  if title == "" {
    return None
  }
  let was = list.filter(fn(t) {
    is_open(t) && !t.manual && !t.held && t.original.contains(before)
  })
  let ops : Array[Json] = if was.length() == 1 {
    [
      {
        "op": "update",
        "id": Json::string(was[0].id),
        "title": Json::string(title),
        "original": Json::string(was[0].original + "\n" + text),
        "sign": Json::string(flat_key(title)),
      },
    ]
  } else {
    simulate_add(list, title, title)
    [add_op(title, title, before + "\n" + text)]
  }
  Some({
    "handled": true,
    "subject": "",
    "ops": Json::array(ops),
    "aimTitles": [Json::string(title)],
    "watching": "add",
    "returned": true,
    "save": true,
  })
}

///|
/// The assistant's reply: what it changed is remembered, and a change to
/// something the person said not to touch is to be undone.
fn file_reply(
  text : String,
  mem : Map[String, Json],
  now : Double,
  list : Array[Item],
) -> Array[Json] {
  let changes = changed_things(text)
  let hands = peek(mem, "hands_off", now)
    .split("\n")
    .map(fn(s) { s.to_owned() })
    .filter(fn(s) { s != "" })
    .collect()
  let ops : Array[Json] = []
  for c in changes {
    if hands.any(fn(h) {
        same_name(h, c.1) ||
        (
          same_thing(h, c.1) &&
          !changes.any(fn(o) { o.1 != c.1 && same_name(h, o.1) })
        )
      }) {
      let t = undo_title(c.0, c.1)
      if !list.any(fn(i) { is_open(i) && i.title == t }) {
        simulate_add(list, t, t)
        ops.push(add_op(t, t, "AI：" + text))
      }
    }
  }
  remember(mem, "changed_last", encode_changes(changes), now)
  let recent = decode_changes(peek(mem, "changed", now))
  for c in changes {
    if !recent.any(fn(r) { r.1.to_lower() == c.1.to_lower() }) {
      recent.push(c)
    }
  }
  let start = if recent.length() > 12 { recent.length() - 12 } else { 0 }
  remember(mem, "changed", encode_changes(recent[start:].to_owned()), now)
  ops
}
