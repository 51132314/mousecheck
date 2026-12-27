///|
/// Keep the transcript on the caller's side. Only one turn is inspected here.
fn inspect_text(input : Json) -> Json {
  let t = str(input, "text")
  let numbered = numbered_items(t) is Some(_)
  let doc = document_tasks(t)
  let miss = miss_request(t)
  let list = list_request(t)
  let direct = paired_actions(t) is Some(_) ||
    detail_request(t) != "" ||
    status_only(t) ||
    followup_title(t) != "" ||
    list != "" ||
    context_request(t) != "" ||
    fault_request(t) != ""
  {
    "engine": "mousecheck/moonbit",
    "brief": Json::string(brief(t)),
    "feature": Json::string(feature_request(t)),
    "miss": Json::string(miss),
    "numbered": Json::boolean(numbered),
    "parts": Json::Json(independent(t)),
    "document": Json::boolean(doc is Some(_)),
    "doc": Json::Json(doc.unwrap_or([])),
    "local": Json::boolean(direct),
    "specific": Json::boolean(numbered || list != "" || miss != ""),
    "stop": Json::boolean(stop_kind(t) == "stop" || stop_kind(t) == "cancel"),
    "cancelAll": Json::boolean(stop_kind(t) == "cancel"),
    "dismiss": Json::boolean(stop_kind(t) == "dismiss"),
  }
}

///|
/// One place decides how a user message ends follow-up. A bare "不用管了" or
/// "算了" only drops the task just discussed and leaves the rest followed.
/// Explicit stop words pause the chat; "全部取消" also cancels open tasks.
fn stop_kind(text : String) -> String {
  let t = text.trim().to_owned()
  if rx(
      t, "^(?:好[了吧啦]?|嗯|哦)?[，, ]*(?:那|这个|那个)?就?(?:算了|不用管了)(?:吧|啦)?[，,。！!~～ ]*$",
    ) {
    "dismiss"
  } else if rx(t, "^(?:全部取消|取消全部|都不用做了)[。！! ]*$") {
    "cancel"
  } else if rx(
      t, "^(?:好[了吧]?|嗯)?[，, ]*(?:先暂停|先停(?:一下|下|止)?|停止|停一下|停下|停|到此为止|先这样|先别做|别做了|别继续|先不做|算了|不用管了|不用做了|暂停|取消全部|全部取消|都不用做了|stop)(?:了|吧)?[，,。！! ]*(?:$|先|我)",
    ) ||
    t.trim(chars="。！! ").to_owned().to_lower() == "stop" {
    "stop"
  } else {
    ""
  }
}

///|
/// A whole message that asks rather than tells.
fn asking(t : String) -> Bool {
  rx(t, "[？?]\\s*$") ||
  rx(
    t, "^(?:能不能|能否|可不可以|可以不可以|是不是|是否|要不要|怎么|为什么|为啥|咋|有没有)",
  )
}

///|
/// An ambiguous edit may not overwrite either task.
fn find_edit(rows : Array[Row], phrase : String, partial : Bool) -> Row? {
  let key = flat_key(phrase)
  let obj = object_key(phrase)
  let mut hits = rows.filter(fn(r) { flat_key(r.task.title) == key })
  if hits.is_empty() && obj.length() >= 2 {
    hits = rows.filter(fn(r) { object_key(r.task.title) == obj })
  }
  if partial && hits.is_empty() {
    hits = rows.filter(fn(r) { r.task.title.contains(phrase) })
  }
  if hits.length() == 1 && !hits[0].held && !hits[0].manual {
    Some(hits[0])
  } else {
    None
  }
}

///|
/// The message without the words that close the conversation at its end:
/// 「然后今天先到这里吧」「先这样吧」「辛苦了」「晚安」. Words inside a request
/// (「把按钮移到这里」) stay.
fn without_closing(text : String) -> String {
  let mut s = text.trim().to_owned()
  for _ in 0..<3 {
    let next = sub(
        sub(
          s, "(?:^|[，,；;。！!～~\\s]+)(?:然后|那|好|好了|那就|那我们|我们|咱们)?\\s*(?:今天|今晚|这次|咱们|我们)?(?:就|先)*(?:到这里|到这儿|到这|到此|先这样|就这样)(?:吧|了|啦|哈|哦)*[。！!～~\\s]*$",
          "",
        ),
        "(?:^|[，,；;。！!～~\\s]+)(?:辛苦(?:你)?(?:了|啦)?|晚安|拜拜|明天见|谢谢(?:你)?(?:啦|了)?)[。！!～~\\s]*$",
        "",
      )
      .trim()
      .to_owned()
    if next == s {
      break
    }
    s = next
  }
  s
}

///|
fn desktop_capture(input : Json) -> Json {
  let ops : Array[Json] = []
  let result : Json = {
    "engine": "mousecheck/moonbit",
    "rows": Json::array(ops),
  }
  let t = str(input, "text").trim().to_owned()
  fn add(title : String, source : String) -> Unit {
    if title != "" {
      ops.push({
        "action": "add",
        "title": Json::string(title),
        "source": Json::string(source),
      })
    }
  }
  if t == "" ||
    strings(input, "ignore").any(fn(w) { t.to_lower().contains(w.to_lower()) }) {
    return result
  }
  if flag(input, "custom") {
    let defaults = strings(input, "defaults")
    for entry in divide(t, "[；;\\r\\n。]+") {
      let raw = sub(
          entry.trim().to_owned(),
          "^(?:[-*]\\s+|\\d+[、.．)]\\s*)",
          "",
        )
        .trim()
        .to_owned()
      if raw.length() < 2 || raw.length() > 1500 {
        continue
      }
      for word in strings(input, "words") {
        if word != "" && raw.to_lower().has_prefix(word.to_lower()) {
          let rest = raw[word.length():].trim(chars=" :：，,。").to_owned()
          if rest != "" {
            add(if defaults.contains(word) { brief(raw) } else { rest }, raw)
          }
          break
        }
      }
    }
    return result
  }
  // 「然后今天先到这里吧」「辛苦了」 close the conversation; they are not work
  // and are not glued onto the request before them.
  let t = without_closing(t)
  if t == "" || status_only(t) {
    return result
  }
  if paired_actions(t) is Some(names) {
    for name in names {
      add(name, name)
    }
    return result
  }
  let detail = detail_request(t)
  if detail != "" {
    add(detail, t)
    return result
  }
  let feature = if flag(input, "smart") { "" } else { feature_request(t) }
  if feature != "" {
    add(feature, t)
    return result
  }
  let context = context_request(t)
  if context != "" {
    add(context, t)
    return result
  }
  if numbered_items(t) is Some(items) {
    for item in items {
      if !reported_or_example(item) {
        add(brief(item), item)
      }
    }
    return result
  }
  let follow = followup_title(t)
  if follow != "" && !t.contains("改成") && !t.contains("换成") {
    add(follow, t)
    return result
  }
  let pieces = independent(t)
  if pieces.length() > 1 {
    for item in pieces {
      if !reported_or_example(item) {
        add(brief(item), item)
      }
    }
    return result
  }
  let rows = decode_rows(input)
  let tray = rows.any(fn(r) { r.task.title == "工具图标常驻托盘" })
  for
    part in divide(
      sub(
        // 「写交接，记得做视频」: 记得 / 别忘了 after a space or a comma opens
        // a new request.
        sub(
          t, "(?:[，,；;]\\s*|\\s+)(?:然后|还有|另外)?(?:记得|别忘了|别忘记|不要忘了)(?=[\\p{Script=Han}A-Za-z])",
          "；",
        ),
        // People often separate requests with a space; a space before a
        // typical request opening ends the previous one. A question is one
        // sentence and is never split at its spaces.
        if asking(t) {
          "\\s+(?=添加|删除|修改|右键|双击|点击|改成|暂停后|继续无需|点击展开|点开查看|点击收起|默认折叠|再加一个|再添加|还要|同时支持|自动保存)"
        } else {
          "\\s+(?=添加|删除|修改|右键|双击|点击|改成|暂停后|继续无需|点击展开|点开查看|点击收起|默认折叠|再加一个|再添加|还要|同时支持|自动保存)|(?<=\\p{Script=Han})\\s+(?=(?:加|改|修|补上|检查|测试|调整|优化|把|给|帮我|顺便|另外|再)\\p{Script=Han})"
        },
        "；",
      ),
      "[\\r\\n；;。]+|[，,]?\\s*(?:并且|以及|还有|顺便|然后|再帮我|另外)\\s*(?=(?:加|把|帮|添|改|删|做|修|补|看|写|找|查|测|调|打|检查|换|让|给|去|确认|发|整理|记录))|[，,、]\\s*(?=(?:再|帮我|加|修改|删除|补上|检查|更新|修复|确认|记录|缩短|添加|做|写|测试|取消|不用|不要|改成|换成|把|支持|保存|导出|调整|设置|显示|隐藏))",
    ) {
    let v = sub(part, "^(\\d+[、.．)]\\s*|[-*]\\s*)", "").trim().to_owned()
    // A piece that asks something is not a request.
    if v == "" || (v != t && rx(v, "[？?]\\s*$")) {
      continue
    }
    let swap = captures(
      v, "^(?:请|帮我)?(?:把|将)?(.{2,90}?)(?:改成|换成|改为|换为)(.{1,90})$",
    )
    // 「别把按钮改成红色」 is not a rename.
    if swap.length() > 0 &&
      !rx(v, "^(?:别|不要)") &&
      find_edit(rows, swap[1], true) is Some(row) {
      // 「导出 CSV」 then 「导出改成 PDF」: the action stays and the thing after
      // it changes (B1), instead of 「 PDF CSV」.
      let name = if row.task.title.has_prefix(swap[1]) &&
        row.task.title.length() > swap[1].length() &&
        rx(
          swap[1],
          "^(?:" +
          work_verbs +
          "|导出|导入|生成|保存|下载|上传|显示|打开|发布|推送|提交|做|写|加|改)$",
        ) &&
        !rx(swap[2], "^(?:" + work_verbs + ")") {
        let rest = row.task.title.unsafe_substring(
          start=swap[1].length(),
          end=row.task.title.length(),
        )
        let gap = if rx(rest, "^\\s") { " " } else { "" }
        swap[1] + gap + swap[2].trim().to_owned()
      } else if row.task.title.contains(swap[1]) {
        row.task.title.replace_all(old=swap[1], new=swap[2])
      } else {
        brief(swap[2])
      }
      row.task.title = name
      ops.push({
        "action": "rename",
        "id": Json::string(row.id),
        "title": Json::string(name),
        "source": Json::string(v),
      })
      continue
    }
    let cancel = captures(
      v, "^(?:算了|先不|不需要|不用|取消|不要做|别做|不要|别再)(.+?)$|^(.+?)(?:不用做了|不要了|不做了|算了|取消了|先不做了)$",
    )
    if cancel.length() > 0 {
      let key = sub(cancel[1] + cancel[2], "[了吧。]+$", "")
      if find_edit(rows, key, false) is Some(row) {
        ops.push({ "action": "cancel", "id": Json::string(row.id) })
      }
      continue
    }
    // 「修复登录 再加个搜索框」: when every piece between spaces or commas is a
    // request of its own, each is recorded apart. Otherwise the pieces stay
    // together, so 「这个按钮 能不能改成蓝色」 keeps what it is about.
    let groups = request_pieces(v, tray)
    if groups.length() > 1 {
      for g in groups {
        add(plain_request(g, tray), g)
      }
      continue
    }
    add(plain_request(v, tray), v)
  }
  result
}

///|
extern "js" fn split_keep(s : String, pattern : String) -> FixedArray[String] =
  #| (s, pattern) => s.split(new RegExp('(' + pattern + ')', 'u'))

///|
/// The pieces of one part when each is a request by itself; [] otherwise.
fn request_pieces(v : String, tray : Bool) -> Array[String] {
  let segs = split_keep(v.trim().to_owned(), "[\\s，,]+")
  if segs.length() < 3 {
    return []
  }
  let pieces : Array[String] = []
  for i, seg in segs {
    if i % 2 == 0 && seg.trim() != "" {
      pieces.push(seg.trim().to_owned())
    }
  }
  // A piece telling what went wrong or how things are (「导出失败」「记录和
  // 忽略有相同的短语」) is no request, even when it opens with a verb.
  if pieces.length() < 2 ||
    pieces.any(fn(p) {
      plain_request(p, tray) == "" ||
      rx(
        p, "(?:失败|报错|出错|错误|异常|不了|不显示|没反应|打不开|没用|有问题)了?$|有(?:相同|重复)|是一样",
      ) ||
      // 「……这条也没进待办」 points back at the piece before it.
      rx(
        p, "^(?:这|那)(?:一)?(?:条|句)|(?:没|没有)(?:进待办|记录|记上|记下来|记住|记)(?:啊|呀|了)?$|漏记",
      )
    }) {
    return []
  }
  pieces
}
