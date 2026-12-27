///|
/// One message in the window, decided in the order the window applies its
/// rules: stop and dismissal, short replies and feature requests, ignore words,
/// document lists, answers to options, recovered messages, then the usual
/// intake for a user message, or promises and completion evidence for an
/// assistant reply, and finally whether follow-up stays on.
///
/// C# filters events, stores the list, draws the window, makes the model call
/// in smart mode and runs the final review. It applies the returned changes in
/// order. Smart mode takes two passes: the first answers "model", C# asks the
/// model, and the second pass (phase "model" or "failed") finishes the message.

///|
priv struct Flow {
  input : Json
  user : Bool
  text : String
  list : Array[Item]
  ops : Array[Json]
  notes : Array[Json]
  mut aim : Json
  mut watching : Bool
  mut returned_cleared : Bool
  mut stopped : String
  mut subject : Json
  mut memory : String
  mut save : Bool
  mut verdict : String
  mut remember : String
  mut intake : String
  mut inspect : Json
  mut before : Array[String]
  mut remember_edit : Bool
  mut recent : String
  mut checked : Bool
  mut broken : Bool
}

///|
fn open_item(i : Item) -> Bool {
  !i.done && !i.cancelled && !i.removed
}

///|
fn core_rows(list : Array[Item]) -> Json {
  Json::array(
    list
    .filter(fn(i) { open_item(i) })
    .map(fn(i) -> Json {
      {
        "id": Json::string(i.id),
        "title": Json::string(i.title),
        "manual": Json::boolean(i.manual),
        "held": Json::boolean(i.held),
        "follow": Json::boolean(i.follow),
      }
    }),
  )
}

///|
fn items_json(list : Array[Item]) -> Json {
  Json::array(
    list.map(fn(i) -> Json {
      {
        "id": Json::string(i.id),
        "title": Json::string(i.title),
        "original": Json::string(i.original),
        "signature": Json::string(i.signature),
        "manual": Json::boolean(i.manual),
        "held": Json::boolean(i.held),
        "done": Json::boolean(i.done),
        "cancelled": Json::boolean(i.cancelled),
        "removed": Json::boolean(i.removed),
        "follow": Json::boolean(i.follow),
      }
    }),
  )
}

///|
/// Record a change and mirror it on the working list, so later steps see it.
/// A task added here gets a temporary id (「new:1:」) so later steps of the same
/// message can refer to it; the add carries it as "temp" and C# swaps it for
/// the real id when it creates the task.
fn apply_op(flow : Flow, op : Json) -> Unit {
  if str(op, "op") == "add" {
    let before = flow.list.length()
    simulate_add(flow.list, str(op, "title"), str(op, "raw"))
    if flow.list.length() > before && op is Object(fields) {
      let last = flow.list.length() - 1
      let temp = "new:" + (flow.ops.length() + 1).to_string() + ":"
      flow.list[last] = { ..flow.list[last], id: temp, }
      fields["temp"] = Json::string(temp)
      flow.ops.push(Json::object(fields))
    } else if !flow.ops.any(fn(o) {
        str(o, "op") == "add" &&
        flat_key(str(o, "title")) == flat_key(str(op, "title"))
      }) {
      // 「把不要钱的商品标出来」: one message never adds the same task twice.
      flow.ops.push(op)
    }
    return
  }
  flow.ops.push(op)
  let id = str(op, "id")
  for k, i in flow.list {
    if i.id != id || id == "" {
      continue
    }
    flow.list[k] = {
      ..i,
      title: if prop(op, "title") is String(t) {
        t
      } else {
        i.title
      },
      original: if prop(op, "original") is String(o) {
        o
      } else {
        i.original
      },
      signature: if prop(op, "sign") is String(g) {
        g
      } else {
        i.signature
      },
      cancelled: i.cancelled || flag(op, "cancelled"),
      done: i.done || flag(op, "done"),
    }
  }
}

///|
fn add_task(
  flow : Flow,
  title : String,
  raw : String,
  writer : String,
  original? : String,
) -> Unit {
  let op : Map[String, Json] = {
    "op": "add",
    "title": Json::string(title),
    "raw": Json::string(raw),
    "writer": Json::string(writer),
  }
  if original is Some(o) {
    op["original"] = Json::string(o)
  }
  apply_op(flow, Json::object(op))
}

///|
fn note(flow : Flow, title : String, detail : String) -> Unit {
  flow.notes.push({
    "title": Json::string(title),
    "detail": Json::string(detail),
  })
}

///|
fn open_keys(list : Array[Item]) -> Array[String] {
  list.filter(fn(i) { open_item(i) }).map(fn(i) { i.id + i.title })
}

///|
fn new_open(flow : Flow) -> Array[Item] {
  flow.list.filter(fn(i) {
    open_item(i) && !flow.before.contains(i.id + i.title)
  })
}

///|
/// The task the conversation is about, as the window's Aim picks it.
/// A task added during this message has no id yet; it still counts, as it
/// does for the window once the task exists.
fn point_at(flow : Flow, picked : Array[Item]) -> Unit {
  let ids : Array[String] = []
  for i in picked {
    let key = if i.id == "" { "new:" + i.title } else { i.id }
    if open_item(i) && !i.held && !ids.contains(key) {
      ids.push(key)
    }
  }
  flow.recent = if ids.length() == 1 { ids[0] } else { "" }
}

///|
fn aim_ids(flow : Flow, ids : Array[String]) -> Unit {
  flow.aim = { "ids": Json::array(ids.map(Json::string)) }
  point_at(flow, flow.list.filter(fn(i) { !i.removed && ids.contains(i.id) }))
}

///|
fn aim_titles(flow : Flow, titles : Array[String]) -> Unit {
  flow.aim = { "titles": Json::array(titles.map(Json::string)) }
  point_at(
    flow,
    flow.list.filter(fn(i) { !i.removed && titles.contains(i.title) }),
  )
}

///|
/// Apply what the short-reply step decided (turns.mbt).
fn take_turn(flow : Flow, r : Json) -> Unit {
  flow.memory = str(r, "memory")
  if prop(r, "subject") is String(s) {
    flow.subject = Json::string(s)
  }
  for op in array_field(r, "ops") {
    apply_op(flow, op)
  }
  if strings(r, "aimIds").length() > 0 {
    aim_ids(flow, strings(r, "aimIds"))
  } else if strings(r, "aimTitles").length() > 0 {
    aim_titles(flow, strings(r, "aimTitles"))
  }
  if flag(r, "returned") {
    flow.returned_cleared = true
  }
  match str(r, "watching") {
    "add" => flow.watching = true
    "remove" => flow.watching = false
    _ => ()
  }
  if prop(r, "note") is Object(_) {
    note(flow, str(prop(r, "note"), "title"), str(prop(r, "note"), "detail"))
  }
  if flag(r, "save") {
    flow.save = true
  }
}

///|
/// A user message read by the local rules: the conservative live rules first,
/// then keyword intake.
fn local_user(flow : Flow) -> Unit {
  let input = flow.input
  let text = flow.text
  if text.trim() == "" {
    return
  }
  let smart = flag(input, "smart")
  // The local rules read Chinese only: a message without any Chinese is not
  // recorded, so an English chat is not followed with reminders it cannot close.
  if !smart && !rx(text, "\\p{Script=Han}") {
    return
  }
  if asks_whether_it_counts(text) || comments_on_task(flow.list, text) {
    return
  }
  // Questions to the assistant and 「X 通过」 approvals in the message are left out.
  let text = task_text(text)
  if text == "" {
    return
  }
  // 「……只告诉我路径，不要执行、测试或修改任何东西」: a lasting rule is no
  // work, and neither are its parts (「测试或修改任何东西」).
  let text = without_lasting_rules(text)
  if text == "" {
    return
  }
  // 「网页解释文字太多了吧 把主体放大」: complaints become requests, and a later
  // 「把主体 / 它 / 这个」 carries what the message is about. Both keep the
  // whole message as the original.
  let plain_rules = if smart {
    !flag(input, "customGuide")
  } else {
    !flag(input, "edited")
  }
  let text = if plain_rules { reframe(flow, text) } else { text }
  if text == "" {
    return
  }
  // 「这个删掉」「把这个关掉」 after a reply about the search box mean the
  // search box. 「这个按钮」 names its own thing and stays.
  let topic = if flow.subject is String(s) { s } else { str(input, "subject") }
  let text = if topic != "" && han_count(topic) >= 2 && topic.length() <= 16 {
    sub(
      text, "(这个|那个|它)(?=(?:删|改|去掉|放|加|换|关|打开|弄|修|做|发|传|推|拿|挪|移|撤|装|补|调|吧|[，,。！!？?\\s]|$))",
      topic,
    )
  } else {
    text
  }
  // 「你没把这个放上去吧？」 doubts a particular thing: a check is recorded.
  // Any other whole question to the assistant is no request.
  match doubt_check(text) {
    Some(title) => {
      add_task(flow, title, text, "本机规则", original=flow.text)
      return
    }
    None => ()
  }
  if question_to_assistant(text) {
    return
  }
  // 「问话和通过都别记」: a change the program should make is work to do.
  if !(smart && flag(input, "customGuide")) && !whole_question(text) {
    for p in message_pieces(text) {
      if prohibition(p) is Some(("change", title, _)) {
        add_task(flow, title, p, "本机规则")
      }
    }
  }
  let edited = flag(input, "edited")
  if !((smart && flag(input, "customGuide")) ||
    (!smart && (edited || flag(input, "editedIgnore")))) {
    // 「修复登录 再加个搜索框」: pieces that are each a request are read one by
    // one, before the whole message could be taken as one.
    let groups = request_pieces(text, false)
    if groups.length() > 1 {
      for g in groups {
        let plan = desktop_capture({
          "text": Json::string(g),
          "rows": core_rows(flow.list),
          "smart": Json::boolean(smart),
          "words": prop(input, "words"),
          "ignore": prop(input, "ignore"),
          "defaults": prop(input, "defaults"),
        })
        let ops = plan_ops({
          "plan": prop(plan, "rows"),
          "rows": core_rows(flow.list),
          "writer": "本机规则",
        })
        for op in array_field(ops, "ops") {
          apply_op(flow, op)
        }
      }
      return
    }
    let out = capture({
      "text": Json::string(text),
      "rows": core_rows(flow.list),
    })
    if flag(out, "changed") {
      for op in array_field(out, "ops") {
        apply_op(flow, op)
      }
      return
    }
  }
  let plan = desktop_capture({
    "text": Json::string(text),
    "rows": core_rows(flow.list),
    "smart": Json::boolean(smart),
    "custom": Json::boolean(edited),
    "words": prop(input, "words"),
    "ignore": if smart && !edited {
      []
    } else {
      prop(input, "ignore")
    },
    "defaults": prop(input, "defaults"),
  })
  let ops = plan_ops({
    "plan": prop(plan, "rows"),
    "rows": core_rows(flow.list),
    "writer": "本机规则",
  })
  for op in array_field(ops, "ops") {
    apply_op(flow, op)
  }
}

///|
/// A 「别 / 不要」 instruction in one piece of a message. "change" asks for the
/// program or product to behave differently (「问话和通过都别记」「不要再自动
/// 关闭窗口」) and is work to do. "restraint" tells the assistant to keep its
/// hands off (「别再改了」「标题别再改了」「以后别用英文回复」): it is a lasting
/// rule, never finished, so it is not recorded. Returns (kind, title, object);
/// for a restraint, the title is the action it holds back (改, 删, 加 …).
/// 「别忘了检查……」 is a reminder to do something, not a 别.
fn prohibition(piece : String) -> (String, String, String)? {
  let p = piece.trim(chars=" 。！!～~").to_owned()
  // 「怎么记了一条别给我挤爆了」: a question that quotes a 别 is not one.
  if p == "" ||
    rx(
      p, "(?:别|不要|不用|不需要)(?:再)?(?:记|记录|列入)(?:这|那|它|下来|进去)|不要列入待办",
    ) ||
    rx(p, "^(?:怎么|为什么|为啥|咋)|(?:吗|么)$|[？?]") {
    return None
  }
  let m = captures(
    p, "^(.*?)(?<![区特分告类级识辨鉴性差派个错])(?<!要)(?:别|不要|不准|不许)(?!人|的|处|名|漏了|说|急|担心|怕|紧|钱|客气|生气|难过|忘)((?:再|都|也|又)*)(.+)$",
  )
  // 「把别动的那几个文件列出来」: 「别动的」 says which files, it forbids nothing.
  if rx(
      p, "(?:把|将|那些|这些|哪些|所有|列出|标出|找出)(?:别|不要)(?:再)?\\p{Script=Han}{1,2}的\\p{Script=Han}",
    ) {
    return None
  }
  if m.length() < 4 {
    return None
  }
  let head = sub(m[1], "(?:都|也|再|又|可|就)+$", "").trim().to_owned()
  let act = sub(m[3], "(?:了|啊|呀|吧|哦|啦)+$", "").trim().to_owned()
  if act.length() < 1 {
    return None
  }
  let standing = rx(
      p, "^(?:你|我们|咱们)?(?:以后|今后|每次|永远|一直|往后|下次|之后|从今以后|从现在起)",
    ) ||
    rx(p, "一律|永远|再也|任何时候|无论如何")
  // 「不要出现任何红色按钮」「以后不要自动关闭窗口」 ask the program or the page
  // to behave differently; that stays work to do.
  let behaves = rx(
    act, "^(?:再)?(?:出现|显示|弹出|弹|有|变成|变|自动|提醒|催|闪|跳|报错|卡)",
  )
  // 「不准试图看我电脑里的任何东西」「不要执行、测试或修改任何东西」: a lasting
  // rule about anything at all the assistant might do.
  let anything = rx(
    act, "任何(?:东西|文件|代码|内容|信息|操作|改动|地方|事)",
  )
  let editing = "^(?:改|动|碰|删|换|调|修|弄|做|管|加|写)"
  // 「别给我挤爆了」「别把我的清单搞乱」「别乱动」 tell the assistant to be
  // careful with the person's things.
  if rx(act, "^(?:给我|替我|帮我|把我的?)|^(?:搞|挤|塞|占|乱)") {
    return Some(
      ("restraint", "", sub(act, "^(?:给我|替我|帮我|把我的?)", "")),
    )
  }
  // 「别把按钮改成红色」 holds back that change: it takes back an open
  // 「把按钮改成红色」 and is not recorded itself.
  let held = captures(
    act, "^把(.{1,20}?)(改成|换成|改为|换为|弄成|做成|调成)(.{1,20})$",
  )
  if held.length() > 3 {
    return Some(("restraint", "改", held[1] + held[2] + held[3]))
  }
  if ((standing || anything) && !behaves) || rx(act, editing) {
    let head = sub(
      head, "^(?:以后|今后|每次|永远|一直|往后|下次|之后)", "",
    )
    let object = if head != "" {
      head
    } else {
      sub(act, editing + "(?:一下|掉|成|了)?", "")
    }
    let verb = captures(act, editing)
    Some(("restraint", if verb.length() > 0 { verb[0] } else { "" }, object))
  } else {
    Some(("change", p, head))
  }
}

///|
/// The pieces of a message for reading 「别 / 不要」 rules about named things:
/// 「别删 old.png」「以后不要改 README」 stay whole, since a space next to a
/// name is no break between sentences; a space before 「别 / 不要」, or after
/// a name and before 「把 / 再 / 然后……」, is one.
fn rule_pieces(text : String) -> Array[String] {
  let out : Array[String] = []
  for
    p in divide(
      text, "[，,；;。！!\\n]+|(?<![A-Za-z0-9._/\\\\-])\\s+(?![A-Za-z0-9._/\\\\-])|\\s+(?=(?:你)?(?:先|千万|可)?(?:别|不要|不准|不许))|(?<=[A-Za-z0-9])\\s+(?=(?:把|给|再|然后|还有|另外|帮我|请|顺便|也|同时)\\p{Script=Han})",
    ) {
    if p.trim() != "" {
      out.push(p.trim().to_owned())
    }
  }
  out
}

///|
/// A 「别 / 不要」 rule the assistant keeps for good: 「以后不要改 README」
/// 「不要执行、测试或修改任何东西」.
fn lasting_rule(piece : String) -> Bool {
  prohibition(piece) is Some(("restraint", _, _)) &&
  rx(
    piece, "以后|今后|每次|永远|一律|再也|任何时候|无论如何|从今以后|从现在起|任何(?:东西|文件|代码|内容|信息|操作|改动|地方|事)",
  )
}

///|
fn without_lasting_rules(text : String) -> String {
  let mut t = text
  for p in rule_pieces(text) {
    if lasting_rule(p) {
      t = t.replace(old=p, new="")
    }
  }
  if t == text {
    return text
  }
  sub(
    sub(t, "([，,；;。！!])[，,；;。！!\\s]+", "$1"),
    "^[，,；;。！!\\s]+|[，,；;\\s]+$",
    "",
  )
}

///|
/// 「X 太多 / 太小 / 太大 / 太长了」 as the request it implies: (title, X).
/// 「现在太小了」 names no thing and gives nothing.
fn complaint_task(piece : String) -> (String, String)? {
  let m = captures(
    piece.trim().to_owned(),
    "^(.{1,16}?)(?:也|还|都)?(?:太|有点|有些|好|很|真)(多|小|大|长|呆|丑|土|难看)了?(?:吧|啊|呀|哦|啦)?[。！!～~]*$",
  )
  // 「标题的字体不好看」「按钮丑丑的」 complain about looks too.
  let m = if m.length() >= 3 {
    m
  } else {
    captures(
      piece.trim().to_owned(),
      "^(.{1,16}?)(?:也|还|都)?(?:是)?(不好看|丑丑的|土土的|呆呆的)(?:了)?(?:吧|啊|呀|哦|啦)?[。！!～~]*$",
    )
  }
  if m.length() < 3 {
    return None
  }
  let x = sub(m[1], "(?:的|也|还|都|是)+$", "").trim().to_owned()
  if x == "" ||
    rx(
      x, "^(?:现在|这样|那样|感觉|好像|有点|还是|它|这个|那个|这|那|目前|今天|整体来说|总之|其实|就是)$|[我你]",
    ) {
    return None
  }
  let title = match m[2] {
    "多" => "精简" + x
    "小" => "把" + x + "放大"
    "大" => "把" + x + "缩小"
    "长" => "缩短" + x
    _ => "美化" + x
  }
  Some((title, x))
}

///|
/// The thing a phrase is about: 「网页解释文字」 is about 「网页」.
fn head_noun(x : String) -> String {
  let head = sub(
    x, "(?:的|解释|文字|字体|字|里|上|中|按钮|标题|颜色|内容|部分|主体|界面|区域).*$",
    "",
  )
  if head.length() >= 2 {
    head
  } else {
    x
  }
}

///|
/// A request whose object is only 「主体」「它」「这个」…, with the thing the
/// message is about put in: 「把主体放大」 → 「把网页主体放大」.
fn with_topic(piece : String, topic : String, subject : String) -> String? {
  let p = piece.trim(chars=" 。！!").to_owned()
  if topic == "" || p.contains(topic) {
    return None
  }
  let pronoun = captures(p, "^(.*?把)(它|这个|那个)(.+)$")
  if pronoun.length() > 3 {
    return Some(
      pronoun[1] + (if subject != "" { subject } else { topic }) + pronoun[3],
    )
  }
  let part = captures(
    p, "^(.*?把)(主体|整体|内容|文字|字体|字|界面|页面)(.+)$",
  )
  if part.length() > 3 {
    return Some(part[1] + topic + part[2] + part[3])
  }
  let verb = captures(
    p, "^(放大|缩小|调大|调小|精简|简化|删掉|去掉)(主体|整体|内容|文字|字体|字|界面|页面)(.*)$",
  )
  if verb.length() > 3 {
    return Some(verb[1] + topic + verb[2] + verb[3])
  }
  None
}

///|
/// A message asking something as a whole: it ends with 为什么 / 为啥 / 吗 / ？,
/// or opens with 怎么 / 为什么.
fn whole_question(text : String) -> Bool {
  rx(
    text.trim().to_owned(),
    "(?:为什么|为啥|怎么回事)[？?]?\\s*$|^(?:怎么|为什么|为啥|咋)|(?:吗|么)[？?]?\\s*$|[？?]\\s*$",
  )
}

///|
/// A whole question to the assistant (「你给出方案不算没做完吧？」), not a polite
/// request (「能不能……？」), a problem (「为什么……没记」, 「……为什么」) or a
/// doubt about one thing, which are read elsewhere.
fn question_to_assistant(text : String) -> Bool {
  let t = text.trim().to_owned()
  // 「做吧」「先到这里吧」 are not questions; a question mark, 吗, or 「你……吧」 is.
  rx(t, "[？?]\\s*$|(?:吗|么)\\s*$|^你.{2,30}吧$") &&
  // 「你能帮我做一个吗」「我想要……」 ask politely for work.
  !rx(
    t, "^(?:请|麻烦|帮我)|能不能|可不可以|能否|可以.{0,20}吗|要不要帮|你能|能帮|帮我|我想要|我想|麻烦你|请你|为什么|为啥|怎么|咋",
  ) &&
  !rx(t, "\\n")
}

///|
/// 「你没把GIF放上去吧？」 → 「核对：有没有把GIF放上去」; 「上传做好了吗？」 →
/// 「核对：上传有没有做好」. The person may want it done or want it not done:
/// either way the assistant is to say how things are.
fn doubt_check(text : String) -> String? {
  let t = text.trim(chars=" 。！!").to_owned()
  let a = captures(
    t, "^(?:你)?(?:没|没有|是不是没|是不是|有没有)(?:把)?(.{1,20}?)(放上去|放进去|放上|放进|传上去|上传|推送|发布|提交|删掉|删了|加上|加进去|改掉|装上|关掉|打开)(?:了)?(?:吧|吗|么)?[？?]?$",
  )
  if a.length() > 2 {
    let thing = a[1].trim().to_owned()
    if thing.length() >= 1 && !rx(thing, "^[我你]|[，,。；;！!]") {
      return Some("核对：有没有把" + thing + sub(a[2], "了$", ""))
    }
  }
  let by = captures(
    t, "^(?:你)?(?:有没有|有|是不是|没|没有)(?:按照|按|照|遵守)(.{2,20}?)(?:来)?(做|改|写|办|来)?(?:了)?(?:吗|么|吧)?[？?]?$",
  )
  if by.length() > 2 && !rx(by[1], "[，,。；;！!]|^[我你]") {
    return Some(
      "核对：有没有按照" +
      by[1].trim().to_owned() +
      (if by[2] == "" { "做" } else { by[2] }),
    )
  }
  let b = captures(
    t, "^(.{1,20}?)(上传|推送|发布|提交|加|改|做|修|删|放)(好|完)?了(?:吗|没|没有|么)[？?]?$",
  )
  if b.length() > 3 {
    let thing = sub(b[1].trim().to_owned(), "^(?:你|那)?(?:把)?", "")
    // 「这个改了吗」 asks how things stand, naming nothing; 「……。这个改了吗」
    // carries another sentence in front.
    if thing.length() >= 2 &&
      !rx(
        thing, "^(?:都|全部|它|这个|那个|这些|那些)$|[，,。；;！!]|(?:这个|那个|它)$",
      ) {
      return Some(
        "核对：" +
        thing +
        "有没有" +
        b[2] +
        (if b[3] == "" { "好" } else { b[3] }),
      )
    }
  }
  None
}

///|
/// A change of mind in one message: 「别把按钮改成红色 要蓝的」 and 「按钮不要
/// 红色，要蓝色」 give (按钮, 红色, 蓝色). 「蓝的」 after 「红色」 reads 「蓝色」.
fn correction(text : String) -> (String, String, String)? {
  let t = text.trim(chars=" 。！!～~").to_owned()
  let tail = "[，,\\s]+(?:要|改成|换成|用)(.{1,12}?)(?:的)?(?:吧|啊|呀|哦)?$"
  let a = captures(
    t,
    "^(?:别|不要)(?:再)?把(.{1,20}?)(?:改成|换成|改为|换为|弄成|做成|调成)(.{1,12}?)" +
    tail,
  )
  let b = captures(
    t,
    "^(.{1,20}?)(?:别|不要)(?:用|是|改成|换成|弄成)?(.{1,12}?)" +
    tail,
  )
  let (thing, was, wanted) = if a.length() > 3 {
    (a[1], a[2], a[3])
  } else if b.length() > 3 {
    (b[1], b[2], b[3])
  } else {
    return None
  }
  let thing = thing.trim().to_owned()
  let was = was.trim().to_owned()
  let wanted = wanted.trim().to_owned()
  if thing.length() < 2 ||
    rx(thing, "^(?:我|你|它|这|那|这个|那个|这些|那些)$|[我你]") ||
    was == "" ||
    wanted == "" ||
    rx(t, "[？?]|吗$") {
    return None
  }
  let wanted = if was.has_suffix("色") &&
    !wanted.has_suffix("色") &&
    wanted.length() <= 2 {
    wanted + "色"
  } else {
    wanted
  }
  Some((thing, was, wanted))
}

///|
/// The open 「把按钮改成红色」 becomes 「把按钮改成蓝色」. When it was already
/// done, or never recorded, 「把按钮改成蓝色」 is new work.
fn apply_correction(
  flow : Flow,
  thing : String,
  was : String,
  wanted : String,
) -> Unit {
  let title = "把" + thing + "改成" + wanted
  let about = fn(i : Item) {
    let t = flat_key(i.title)
    !i.removed && t.contains(flat_key(thing)) && t.contains(flat_key(was))
  }
  if flow.list.any(fn(i) {
      open_item(i) && flat_key(i.title) == flat_key(title)
    }) {
    return
  }
  match
    flow.list.search_by(fn(i) {
      open_item(i) && !i.manual && !i.held && about(i)
    }) {
    Some(n) => {
      let old = flow.list[n]
      apply_op(flow, {
        "op": "update",
        "id": Json::string(old.id),
        "title": Json::string(title),
        "original": Json::string(old.original + "\n" + flow.text),
        "sign": Json::string(flat_key(title)),
      })
      note(flow, "已改为「" + title + "」", "")
      flow.save = true
    }
    None => add_task(flow, title, flow.text, "本机规则", original=flow.text)
  }
}

///|
/// 「修一下」「帮我修一下」「解决一下吧」「能修一下吗」 with no object of its own.
fn bare_repair(piece : String) -> Bool {
  rx(
    piece.trim(chars=" 。！!～~？?").to_owned(),
    "^(?:那|你|请|麻烦|赶紧|快|能不能|能|可以|可不可以)*(?:帮我|给我)?(?:修一下|修修|修一修|修下|修复一下|修复下|修好|修掉|解决一下|解决下)(?:它|吧|呗|啊|呀|哈|吗)*$",
  )
}

///|
/// The problem a statement describes, ready to follow 「修复」:
/// 「手机上登录按钮被挡住了」 → 「手机上登录按钮被挡住」. None for a request,
/// a question or a piece too short to name a problem.
fn repair_problem(piece : String) -> String? {
  let p = sub(
    sub(
      piece.trim(chars=" 。！!～~").to_owned(),
      "^(?:我发现|发现|你看|现在|这个|那个|然后|而且|还有|另外|又|还是)+",
      "",
    ),
    "(?:了|啦|啊|呀|哦|呢|吧)+$",
    "",
  )
  if han_count(p) < 3 ||
    asking(p) ||
    rx(p, "[？?]|吗$") ||
    rx(
      p, "^(?:请|帮|把|将|给|加|改|删|做|写|修|补|换|调|查|检查|测试|添加|增加|去掉|实现|支持|让|再|顺便|记得)",
    ) {
    return None
  }
  Some(p)
}

///|
/// Records complaints and topic-carrying requests from a user message and
/// returns the rest of the message for the usual reading.
fn reframe(flow : Flow, text : String) -> String {
  let pieces = message_pieces(text)
  let rest : Array[String] = []
  let mut topic = ""
  let mut subject = ""
  let mut changed = false
  for p in pieces {
    match complaint_task(p) {
      Some((title, x)) => {
        add_task(flow, title, p, "本机规则", original=flow.text)
        subject = x
        if topic == "" {
          topic = head_noun(x)
        }
        changed = true
        continue
      }
      None => ()
    }
    match with_topic(p, topic, subject) {
      Some(title) => {
        add_task(flow, title, p, "本机规则", original=flow.text)
        changed = true
        continue
      }
      None => ()
    }
    // 「手机上登录按钮被挡住了，修一下」: a bare 修一下 asks to repair the
    // problem the piece before it describes, whatever words describe it.
    if bare_repair(p) && rest.length() > 0 {
      match repair_problem(rest[rest.length() - 1]) {
        Some(problem) => {
          let said = rest.pop().unwrap()
          add_task(
            flow,
            "修复" + problem,
            said + "，" + p,
            "本机规则",
            original=flow.text,
          )
          changed = true
          continue
        }
        None => ()
      }
    }
    // 「给首页加搜索框，修一下」「把标题改成蓝色，改一下」: after a request, a
    // bare 修一下 / 改一下 / 弄一下 asks for nothing new.
    if (bare_repair(p) || is_bare_action(p)) &&
      rest.length() > 0 &&
      plain_request(rest[rest.length() - 1], false) != "" {
      changed = true
      continue
    }
    rest.push(p)
  }
  if changed {
    // 「还有」「另外」 left alone between two requests join them, nothing more.
    rest
    .filter(fn(p) {
      !rx(p, "^(?:还有|另外|顺便|然后|以及|而且|再就是)$")
    })
    .join("，")
  } else {
    text
  }
}

///|
fn message_pieces(text : String) -> Array[String] {
  let out : Array[String] = []
  for p in divide(text.trim().to_owned(), "[\\s，,；;。！!\\n]+") {
    if p.trim() != "" {
      out.push(p.trim().to_owned())
    }
  }
  out
}

///|
/// The open tasks a 「别再改」-style rule takes back: those about its object
/// doing the same kind of thing, or, with no object, the task just discussed.
/// 「别再改了」 takes back a change, not an addition; 「别动」 takes back any edit.
fn restrained(
  flow : Flow,
  verb : String,
  object : String,
  just : String,
) -> Array[Item] {
  let edits = match verb {
    "改" | "换" | "调" => "改|换|调|变|替换"
    "删" => "删|去掉|移除"
    "加" => "加|添加|增加|补"
    "写" => "写|补|加|改"
    _ =>
      "改|换|调|删|去掉|移除|加|添加|增加|动|修|变|替换|补|写"
  }
  flow.list.filter(fn(i) {
    open_item(i) &&
    !i.manual &&
    !i.held &&
    // 「撤回对 a.txt 的修改」 is what 「不要改 a.txt」 asked for.
    !rx(i.title, "^(?:撤回对 |恢复 )") &&
    rx(i.title, edits) &&
    (if object != "" {
      flat_key(i.title).contains(flat_key(object))
    } else {
      i.id == just
    })
  })
}

///|
/// One piece of a message that is not work to do: a question about how
/// something behaves (「改一下会记吗」「会不会漏记」), a 「那……呢」 question
/// or an approval (「做完通过」「7通过了」).
fn not_a_task(piece : String) -> Bool {
  let p = piece.trim().to_owned()
  p == "" ||
  rx(p, "会不会|会[^，。,]{0,30}(?:吗|么|呢)[？?]?$") ||
  rx(p, "^那[^，。,]{0,30}呢[？?]?$") ||
  rx(
    p, "^(?!确保|让|使|保证|要|请|帮我|需要|必须|得|直到|直至)[^，。,\\s]{0,40}通过(?:了|啦|吧)?[。！!～~]*$",
  )
}

///|
/// The message without its questions and approvals; "" when nothing is left.
/// A leading bare yes (「可以 ……」) goes too. A polite request phrased as a
/// question (「能不能……？」) is kept whole, as the intake keeps it.
fn task_text(text : String) -> String {
  let whole = text.trim().to_owned()
  if not_a_task(whole) || bare_yes(whole) || all_yes(whole) >= 0 {
    return ""
  }
  if asking(whole) {
    return text
  }
  let pieces : Array[String] = []
  for p in divide(whole, "[\\s，,；;]+") {
    if p.trim() != "" {
      pieces.push(p.trim().to_owned())
    }
  }
  let kept : Array[String] = []
  for i, p in pieces {
    if not_a_task(p) || (i == 0 && bare_yes(p)) {
      continue
    }
    kept.push(p)
  }
  if kept.length() == pieces.length() {
    text
  } else {
    kept.join("，")
  }
}

///|
/// 「修这两处说的是啥也不知道啊」「按这个改法做是什么意思」: a message that opens
/// with a task's title and then talks about it comments on that task.
fn comments_on_task(list : Array[Item], text : String) -> Bool {
  let t = flat_key(text)
  list.any(fn(i) {
    let title = flat_key(i.title)
    !i.removed &&
    title.length() >= 2 &&
    t.has_prefix(title) &&
    rx(
      t[title.length():].to_owned(),
      "^(?:说的是|说的|是指|指的是)?(?:啥|什么|哪|看不懂|不知道|不明白|记错|写错|不对|啥意思|什么意思|是啥|是什么)",
    )
  })
}

///|
/// Asking whether something counts (「这样也算完成吧」「算不算解决」「这算吗」)
/// discusses a rule; it is not work to do.
fn asks_whether_it_counts(text : String) -> Bool {
  let t = text.trim().to_owned()
  let counts = "(?<![计预打运核清推估换结盘])算(?![法了术账])"
  rx(t, counts + "不" + counts) ||
  rx(
    t,
    "(?:也|还|就|应该|可以)" +
    counts +
    "(?:是)?[^，。,]{0,24}吧[？?。！!～~\\s]*$",
  ) ||
  rx(
    t,
    counts + "(?:是)?[^，。,]{0,24}(?:吗|么|呢)[？?。！!～~\\s]*$",
  ) ||
  rx(t, "^" + counts + "(?:吗|么)")
}

///|
/// An assistant reply: promises it makes, then evidence that tasks are done.
fn local_assistant(flow : Flow, advice : Json, mistakes : Json) -> Unit {
  let input = flow.input
  flow.checked = true
  let smart = flag(input, "smart")
  let custom_review = if smart {
    flag(input, "customGuide")
  } else {
    flag(input, "edited")
  }
  let subject = if flow.subject is String(s) {
    s
  } else {
    str(input, "subject")
  }
  let stopped = flag(input, "stopped")
  if !stopped && !custom_review {
    let rows = flow.list.map(fn(i) -> Json {
      {
        "id": Json::string(i.id),
        "title": Json::string(i.title),
        "held": Json::boolean(i.held),
        "status": Json::string(
          if i.removed || i.cancelled {
            "cancelled"
          } else if i.done {
            "done"
          } else {
            "open"
          },
        ),
      }
    })
    let plans = commitments(
      flow.text,
      decode_rows({ "rows": Json::array(rows) }),
      subject,
    )
    for p in plans {
      if str(p, "id") == "" {
        add_task(
          flow,
          str(p, "title"),
          str(p, "title"),
          "助手承诺",
          original=str(p, "quote"),
        )
      }
    }
  }
  let open = flow.list.filter(fn(i) { open_item(i) && !i.held })
  if open.is_empty() {
    return
  }
  let using_model = !(advice is Null)
  let hints : Array[Json] = array_field({ "a": advice }, "a")
    .iter()
    .take(50)
    .filter(fn(x) { str(x, "action") == "done" })
    .map(fn(x) -> Json { { "id": prop(x, "id"), "proof": prop(x, "quote") } })
    .collect()
  let custom = if using_model {
    flag(input, "customGuide")
  } else {
    flag(input, "editedDone")
  }
  let state = advance({
    "role": "assistant",
    "text": Json::string(flow.text),
    "subject": Json::string(subject),
    "rows": Json::array(
      open.map(fn(i) -> Json {
        {
          "id": Json::string(i.id),
          "title": Json::string(i.title),
          "manual": Json::boolean(i.manual),
          "held": Json::boolean(i.held),
          "follow": Json::boolean(i.follow),
        }
      }),
    ),
    "desktop": true,
    "hints": Json::array(hints),
    "custom": Json::boolean(custom),
    "completionWords": if custom && !using_model {
      prop(input, "completionWords")
    } else {
      []
    },
    "notify": false,
    "mistakes": mistakes,
    "recentId": Json::string(flow.recent),
    "stopped": Json::boolean(stopped),
    "customReview": Json::boolean(custom_review),
  })
  if flag(state, "armed") && !stopped {
    flow.watching = true
  }
  if flag(state, "needsCorrection") || flag(prop(state, "assessment"), "seen") {
    flow.inspect = {
      "text": Json::string(flow.text),
      "assessment": prop(state, "assessment"),
      "needs": prop(state, "needsCorrection"),
    }
  }
  let ids = open.map(fn(i) { i.id })
  for r in array_field(state, "rows") {
    if ids.contains(str(r, "id")) &&
      str(r, "status") == "done" &&
      str(r, "proof") != "" {
      apply_op(flow, {
        "op": "update",
        "id": prop(r, "id"),
        "done": true,
        "proof": prop(r, "proof"),
      })
    }
  }
}

///|
/// Whether follow-up stays on after the message.
fn settle(flow : Flow) -> Unit {
  let input = flow.input
  let added = flow.user &&
    flow.list.any(fn(i) {
      open_item(i) &&
      i.follow &&
      !i.held &&
      !flow.before.contains(i.id + i.title)
    })
  let p = follow_policy({
    "text": Json::string(flow.text),
    "user": Json::boolean(flow.user),
    "review": Json::string(flow.verdict),
    "custom": Json::boolean(flag(input, "smart") && flag(input, "customGuide")),
    "needsCorrection": Json::boolean(!flow.user && flag(flow.inspect, "needs")),
    "armed": Json::boolean(flow.watching),
    "added": Json::boolean(added),
  })
  flow.watching = flag(p, "armed")
  flow.verdict = str(p, "review")
  if flow.user {
    flow.remember_edit = true
    flow.save = true
  }
}

///|
fn finish(flow : Flow, next : String) -> Json {
  let out : Map[String, Json] = {
    "engine": "mousecheck/moonbit",
    "next": Json::string(next),
    "ops": Json::array(flow.ops),
    "notes": Json::array(flow.notes),
    "aim": flow.aim,
    "clearAim": Json::boolean(flow.user && str(flow.input, "phase") == ""),
    "watching": Json::boolean(flow.watching),
    "clearReturned": Json::boolean(flow.returned_cleared),
    "stopped": Json::string(flow.stopped),
    "memory": Json::string(flow.memory),
    "save": Json::boolean(flow.save),
    "verdict": Json::string(flow.verdict),
    "remember": Json::string(flow.remember),
    "intake": Json::string(flow.intake),
    "inspect": flow.inspect,
    "before": Json::array(flow.before.map(Json::string)),
    "rememberEdit": Json::boolean(flow.remember_edit),
    "checked": Json::boolean(flow.checked),
    "broken": Json::boolean(flow.broken),
  }
  if flow.subject is String(_) {
    out["subject"] = flow.subject
  }
  Json::object(out)
}

///|
fn first_user_pass(flow : Flow) -> Json {
  let input = flow.input
  let text = flow.text
  let smart = flag(input, "smart")
  let custom_guide = flag(input, "customGuide")
  let ending = inspect_text({ "text": Json::string(text) })
  let just = str(input, "recentId")
  flow.stopped = if flag(ending, "stop") {
    "add"
  } else if !rx(text, "^[\\s.。…！!？?]+$") {
    "remove"
  } else {
    ""
  }
  let t = turn({
    "user": true,
    "text": Json::string(text),
    "feature": true,
    "now": prop(input, "now"),
    "memory": Json::string(flow.memory),
    "items": items_json(flow.list),
    "smart": Json::boolean(smart),
    "customGuide": Json::boolean(custom_guide),
    "edited": prop(input, "edited"),
    "ignore": prop(input, "ignore"),
    "active": Json::boolean(flow.watching),
  })
  take_turn(flow, t)
  match str(t, "path") {
    "feature" => return finish(flow, "skip")
    "short" => {
      if smart &&
        !custom_guide &&
        flow.recent != "" &&
        text.length() <= 240 &&
        !text.contains("\n") {
        flow.remember = "用户 " + text
      }
      return finish(flow, "skip")
    }
    _ => ()
  }
  if !smart && ignored_by_rule(input, text) {
    flow.watching = false
    return finish(flow, "skip")
  }
  if flag(ending, "document") && (!smart || !custom_guide) {
    flow.returned_cleared = true
    let actions = strings(ending, "doc")
    if actions.is_empty() {
      flow.watching = false
      return finish(flow, "skip")
    }
    let low = text.to_lower()
    let starts = strings(input, "words").any(fn(w) {
      w != "" && low.has_prefix(w.to_lower())
    })
    for title in actions {
      if smart || !flag(input, "edited") || starts {
        add_task(flow, title, title, "本机规则")
      }
    }
    aim_titles(flow, actions)
    if flow.list.any(fn(i) { open_item(i) && actions.contains(i.title) }) {
      flow.watching = true
    }
    flow.save = true
    return finish(flow, "skip")
  }
  if (!smart || !custom_guide) &&
    rx(
      text, "^(?:都启用|全部启用|都可以|可以|好呀|按第[一二三四五六七八九两0-9]+个)[吧。！! ]*$",
    ) {
    return finish(flow, "skip")
  }
  if (!smart || !custom_guide) && task_text(text) == "" {
    return finish(flow, "skip")
  }
  if str(input, "via") == "recover" {
    local_user(flow)
    if flow.list.all(fn(i) { i.removed }) {
      let brief = str(ending, "brief")
      let short = if brief.length() > 30 {
        brief[:30].to_owned()
      } else {
        brief
      }
      add_task(flow, short, text, "本机规则")
    }
    flow.save = true
    note(flow, "已补回刚才的要求", "")
    return finish(flow, "skip")
  }
  flow.returned_cleared = true
  if flag(ending, "dismiss") {
    let gone = dismissed(decode_rows({ "rows": core_rows(flow.list) }), just)
    let titles = flow.list
      .filter(fn(i) { gone.contains(i.id) })
      .map(fn(i) { i.title })
    for id in gone {
      apply_op(flow, {
        "op": "update",
        "id": Json::string(id),
        "cancelled": true,
        "proof": Json::string(text),
      })
    }
    if titles.length() > 0 {
      flow.save = true
      note(flow, "已取消「" + titles[0] + "」· 其余照常跟进", "")
    } else {
      note(flow, "没认出是哪一项 · 待办都保留", "")
    }
    return finish(flow, "skip")
  }
  if flag(ending, "stop") {
    flow.watching = false
    if flag(ending, "cancelAll") {
      let targets = flow.list.filter(fn(i) {
        !i.done && !i.manual && !i.removed
      })
      for i in targets {
        apply_op(flow, {
          "op": "update",
          "id": Json::string(i.id),
          "cancelled": true,
        })
      }
      flow.save = true
    }
    note(flow, "已暂停 · 不再催办", "")
    return finish(flow, "skip")
  }
  if !smart || !custom_guide {
    // A whole question (「……都记下来了 为什么」) quotes its 别 / 不要; it sets
    // no rule and takes nothing back.
    let asked = whole_question(text)
    // 「别把按钮改成红色 要蓝的」「按钮不要红色，要蓝色」: a change of mind.
    match correction(text) {
      Some((thing, was, wanted)) => {
        flow.before = open_keys(flow.list)
        apply_correction(flow, thing, was, wanted)
        settle(flow)
        return finish(flow, "end")
      }
      None => ()
    }
    let rules = message_pieces(if asked { "" } else { text }).filter_map(fn(p) {
      match prohibition(p) {
        Some(("restraint", verb, object)) => Some((verb, object))
        _ => None
      }
    })
    if rules.length() > 0 {
      let gone : Array[String] = []
      for rule in rules {
        let (verb, object) = rule
        for i in restrained(flow, verb, object, just) {
          if !gone.contains(i.id) {
            gone.push(i.id)
            apply_op(flow, {
              "op": "update",
              "id": Json::string(i.id),
              "cancelled": true,
              "proof": Json::string(text),
            })
            note(
              flow,
              "已取消「" + i.title + "」· 其余照常跟进",
              "",
            )
          }
        }
      }
      if gone.length() > 0 {
        flow.save = true
      }
      // A message that only sets such rules records nothing.
      if message_pieces(text).all(fn(p) {
          not_a_task(p) || prohibition(p) is Some(("restraint", _, _))
        }) {
        return finish(flow, "skip")
      }
    }
  }
  flow.before = open_keys(flow.list)
  let choice = flag(input, "choice")
  if (!smart || !custom_guide) && (choice || flag(ending, "local")) {
    local_user(flow)
    if smart &&
      !choice &&
      text.length() <= 240 &&
      !text.contains("\n") &&
      new_open(flow).length() > 0 {
      flow.remember = "用户 " + text
    }
  } else if smart && !flag(input, "demo") {
    return finish(flow, "model")
  } else {
    local_user(flow)
  }
  settle(flow)
  finish(flow, "end")
}

///|
fn first_assistant_pass(flow : Flow) -> Json {
  let input = flow.input
  let t = turn({
    "user": false,
    "text": Json::string(flow.text),
    "feature": false,
    "now": prop(input, "now"),
    "memory": Json::string(flow.memory),
    "items": items_json(flow.list),
    "smart": prop(input, "smart"),
    "customGuide": prop(input, "customGuide"),
    "edited": prop(input, "edited"),
    "ignore": prop(input, "ignore"),
    "active": Json::boolean(flow.watching),
  })
  take_turn(flow, t)
  flow.before = open_keys(flow.list)
  if flow.text == "" {
    return finish(flow, "empty")
  }
  if flag(input, "smart") && !flag(input, "demo") {
    return finish(flow, "model")
  }
  local_assistant(flow, Json::null(), Json::null())
  settle(flow)
  finish(flow, "review")
}

///|
/// The second pass in smart mode, with the model's answer or after a failure.
fn model_pass(flow : Flow) -> Json {
  let input = flow.input
  let custom_guide = flag(input, "customGuide")
  flow.before = strings(input, "before")
  if str(input, "phase") == "failed" {
    if flow.user {
      local_user(flow)
    } else {
      local_assistant(flow, Json::null(), Json::null())
    }
    settle(flow)
    return finish(flow, if flow.user { "end" } else { "review" })
  }
  let answer = @json.parse(strip_fence(str(input, "answer"))) catch {
    _ => Json::null()
  }
  let changes = prop(answer, "changes")
  if !(changes is Array(_)) {
    // An answer that cannot be read is handled like a failed call.
    flow.broken = true
    if flow.user {
      local_user(flow)
    } else {
      local_assistant(flow, Json::null(), Json::null())
    }
    settle(flow)
    return finish(flow, if flow.user { "end" } else { "review" })
  }
  flow.verdict = str(answer, "review")
  if flow.user {
    let plan = proposed_edits({
      "text": Json::string(flow.text),
      "custom": Json::boolean(custom_guide),
      "changes": changes,
      "rows": core_rows(flow.list),
    })
    let writer = if str(input, "writer") == "" {
      "智能模型"
    } else {
      str(input, "writer")
    }
    let ops = plan_ops({
      "plan": prop(plan, "rows"),
      "rows": core_rows(flow.list),
      "writer": Json::string(writer),
    })
    for op in array_field(ops, "ops") {
      apply_op(flow, op)
    }
    let edits = array_field({ "c": changes }, "c")
    if edits.is_empty() {
      flow.intake = "模型未提取待办"
    } else if edits.any(fn(d) { str(d, "action") == "add" }) &&
      new_open(flow).is_empty() {
      flow.intake = "重复或原话不匹配 · 未新增"
    }
    let quotes = new_open(flow).map(fn(i) { i.original })
    if !custom_guide && quotes.length() > 0 {
      for
        part in strings(
          inspect_text({ "text": Json::string(flow.text) }),
          "parts",
        ) {
        if !quotes.any(fn(q) { q.contains(part) || part.contains(q) }) {
          add_task(
            flow,
            str(inspect_text({ "text": Json::string(part) }), "brief"),
            part,
            "本机规则",
          )
        }
      }
    }
    if !custom_guide && flow.intake == "模型未提取待办" {
      local_user(flow)
      if new_open(flow).length() > 0 {
        flow.intake = ""
      }
    }
    flow.remember = "用户 " + flow.text
  } else {
    local_assistant(flow, changes, prop(answer, "mistakes"))
    flow.remember = "助手 " + flow.text
  }
  settle(flow)
  finish(flow, if flow.user { "end" } else { "review" })
}

///|
fn desk_message(input : Json) -> Json {
  let flow = new_flow(input)
  if str(input, "phase") != "" {
    model_pass(flow)
  } else if flow.user {
    first_user_pass(flow)
  } else {
    first_assistant_pass(flow)
  }
}

///|
fn new_flow(input : Json) -> Flow {
  {
    input,
    user: flag(input, "user"),
    text: str(input, "text"),
    list: chat_items(input),
    ops: [],
    notes: [],
    aim: Json::null(),
    watching: flag(input, "watching"),
    returned_cleared: false,
    stopped: "",
    subject: Json::null(),
    memory: if str(input, "memory") == "" {
      "{}"
    } else {
      str(input, "memory")
    },
    save: false,
    verdict: "",
    remember: "",
    intake: "",
    inspect: Json::null(),
    before: [],
    remember_edit: false,
    recent: if flag(input, "user") && str(input, "phase") == "" {
      ""
    } else {
      str(input, "recentId")
    },
    checked: false,
    broken: false,
  }
}

///|
/// Only the local reading of one message (no short replies, no follow-up decision).
fn desk_local(input : Json) -> Json {
  let flow = new_flow(input)
  if flow.user {
    local_user(flow)
  } else {
    local_assistant(flow, Json::null(), Json::null())
  }
  finish(flow, "end")
}

///|
/// A model answer applied to the list (no follow-up decision).
fn desk_changes(input : Json) -> Json {
  let flow = new_flow(input)
  let answer = @json.parse(strip_fence(str(input, "answer"))) catch {
    _ => Json::null()
  }
  let changes = prop(answer, "changes")
  if flow.user {
    let plan = proposed_edits({
      "text": Json::string(flow.text),
      "custom": prop(input, "customGuide"),
      "changes": changes,
      "rows": core_rows(flow.list),
    })
    let writer = if str(input, "writer") == "" {
      "智能模型"
    } else {
      str(input, "writer")
    }
    let ops = plan_ops({
      "plan": prop(plan, "rows"),
      "rows": core_rows(flow.list),
      "writer": Json::string(writer),
    })
    for op in array_field(ops, "ops") {
      apply_op(flow, op)
    }
  } else {
    local_assistant(flow, changes, prop(answer, "mistakes"))
  }
  finish(flow, "end")
}
