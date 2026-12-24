///|
/// The original writer is independent of the current mode and later edits.
fn record_line(raw : Json) -> String {
  if !flag(raw, "expanded") {
    return ""
  }
  let origin = str(raw, "origin")
  let author = str(raw, "writer")
  let stamp = str(raw, "recorded")
  let by = if author == "" { "记录方式未知" } else { author }
  let at = if stamp == "" { "时间未保存" } else { stamp }
  if origin != "" && origin != by {
    origin + " · " + by + " · " + at
  } else {
    by + " · " + at
  }
}

///|
fn first_steps(step : String) -> Json {
  let (page, title, body, button) = match step {
    "2" =>
      (
        "2 / 3", "发出第一条要求", "在接好的工具里发一条真实要求，比如“给列表加搜索框”。收到消息后，待办会出现在对话标题下。",
        "下一步",
      )
    "3" =>
      (
        "3 / 3", "点开待办，看进度", "点标题看来源、记录方式和时间。勾选后能查看完成依据。支持补做的工具每轮最多提醒一次。",
        "知道了",
      )
    _ =>
      (
        "1 / 3", "先接入编程工具", "选好工具，按提示接入项目。普通模式无需配置模型。",
        "选择工具",
      )
  }
  {
    "engine": "mousecheck/moonbit",
    "step": Json::string(page),
    "skip": Json::boolean(step != "3"),
    "backLabel": Json::string(
      if step == "1" {
        "已接入，下一步"
      } else {
        "上一步"
      },
    ),
    "backStep": Json::string(if step == "2" { "1" } else { "2" }),
    "nextStep": Json::string(
      match step {
        "2" => "3"
        "3" => "0"
        _ => "2"
      },
    ),
    "primaryLeft": Json::boolean(step == "1"),
    "openTools": Json::boolean(step == "1"),
    "title": Json::string(title),
    "body": Json::string(body),
    "button": Json::string(button),
  }
}

///|
/// Only the selected answer is a request. A question can supply a short
/// missing object for a concrete selection, never tool permissions or options.
fn picked_request(answer : String, question : String) -> String {
  let a = answer.trim().to_owned()
  if a.length() < 2 ||
    a.length() > 400 ||
    rx(
      a, "[<>]|^(?:是|好|好的|好呀|可以|确认|同意|就这样|继续|不用|取消|暂不|跳过|先不|仅同意|不做|否|不要|保持原样|都可以|都行|[0-9 ]+)[。！! ]*$|^(?:取消|仅同意|同意本次|暂不|先不|这次不|不要|不用|只保留原样)",
    ) {
    return ""
  }
  if rx(
      a, "^(?:一起做|一起加|都做|都加|需要|加上|做吧|可以)[，, ]",
    ) {
    let m = captures(
      question, "(?:把|加上|增加|加入|加一个|添加|做一个|做个)([^？?。！!，,\\n<>]{2,26}?)(?:一起做|一起加|一起放|加进|做进|放进|也做|一起实现|吗[？?])",
    )
    if m.length() == 0 ||
      !rx(
        m[1],
        "快速上手|指引|引导|教程|说明|按钮|功能|设置|显示|图标|菜单|搜索|提醒|工具栏|窗口|开关|筛选|排序|主题|界面|模式",
      ) {
      return ""
    }
    let detail = sub(
      a, "^(?:一起做|一起加|都做|都加|需要|加上|做吧|可以)[，, ]+",
      "",
    )
    if detail == "" ||
      rx(
        detail, "授权|许可|密码|密钥|本次读取|登录|付款|允许访问",
      ) {
      return ""
    }
    return "添加" + m[1] + "（" + detail + "）"
  }
  // A decision about reviewing the existing checklist is not a new deliverable.
  if rx(
      question, "本对话的旧待办|整理(?:本对话|旧清单)|整理.{0,10}待办|旧待办怎么处理",
    ) &&
    rx(a, "^(?:整理|只补回|保持|保留|不动|跳过|不用|仅整理)") {
    return ""
  }
  if instruction(a) ||
    rx(
      a, "^(?:点击|自动|默认|新增|加入|补记|调整|改为|把|请|增加|显示|只在|保留|制作|设计|实现|接入|展开|优化|允许用户)",
    ) {
    return a
  }
  ""
}

///|
fn reply_text(text : String) -> String {
  let raw = text.trim().to_owned()
  let head = "<send_user_message_question_reply>"
  let tail = "</send_user_message_question_reply>"
  if raw.has_prefix(head) {
    if !raw.has_suffix(tail) || raw.length() > 48000 {
      return ""
    }
    let data = @json.parse(
      raw[head.length():raw.length() - tail.length()].to_owned(),
    ) catch {
      _ => return ""
    }
    guard data is Array(answers) else { return "" }
    if answers.length() > 12 {
      return ""
    }
    let lines : Array[String] = []
    for item in answers {
      let key = str(item, "questionItemId")
      if !key.has_prefix("[\"request_user_input_async\"") {
        continue
      }
      let action = picked_request(str(item, "answer"), str(item, "question"))
      if action != "" && !lines.contains(action) {
        lines.push(action)
      }
    }
    return lines.join("\n")
  }
  if raw.contains("\n") && rx(raw, "(?:^|\\n)\\s*>") {
    return raw
      .split("\n")
      .filter(fn(s) { !s.trim().has_prefix(">") })
      .map(fn(s) { s.to_owned() })
      .collect()
      .join("\n")
      .trim()
      .to_owned()
  }
  if raw.has_prefix(">") {
    return ""
  }
  raw
}

///|
fn detail_request(text : String) -> String {
  if text.length() > 98 ||
    rx(
      text, "举例|比如|如果|是不是|要不要|我只是|不要|不用|不想|为什么|会不会|有没有|是啥|什么意思|怎么知道|应该吗",
    ) {
    return ""
  }
  if rx(text, "待办|任务|事项") &&
    rx(text, "展开|详情|点开|点击") &&
    rx(text, "看到|显示|查看|展示|加上|列出") {
    let who = rx(
      text, "谁记|谁记录|记录人|记录者|记录来源|谁添加|添加人|谁写",
    )
    let when = rx(text, "什么时候|何时|时间|日期|几点|哪天")
    if who && when {
      return "展开待办显示记录人和时间"
    }
    if who {
      return "展开待办显示记录人"
    }
    if when {
      return "展开待办显示记录时间"
    }
  }
  ""
}

///|
/// Share the trailing noun in paired actions. Keep a confirmation requirement
/// attached to import, not as a third task without an object.
fn paired_actions(text : String) -> Array[String]? {
  if text.length() <= 100 {
    let request = sub(
      text.trim(chars=" 。！!").to_owned(),
      "^(?:我想要|想要|请|帮我|我希望|要|加上|增加|添加|新增|支持|实现|做|一个|同时|给我|可以)+",
      "",
    )
    let scopes = captures(
      request, "^(点了就催|(?:单条|单个|逐条|单项|一键|批量|整组)(?:待办)?(?:催办|提醒|删除|导出|勾选|完成)?)(?:按钮|功能)?[ ，,]*(?:和|与|以及|、|还有|同时)[ ]*(?:一个)?(点了就催|(?:单条|单个|逐条|单项|一键|批量|整组)(?:待办)?(?:催办|提醒|删除|导出|勾选|完成))(?:按钮|功能)?$",
    )
    if scopes.length() > 0 {
      let a = scopes[1].replace(old="点了就催", new="单条催办")
      let b = scopes[2].replace(old="点了就催", new="单条催办")
      let verb = captures(b, "(催办|提醒|删除|导出|勾选|完成)$")
      if verb.length() > 0 &&
        rx(a, "^(单条|单个|逐条|单项)") !=
        rx(b, "^(单条|单个|逐条|单项)") {
        let first = if rx(a, "(催办|提醒|删除|导出|勾选|完成)$") {
          a
        } else {
          a + verb[1]
        }
        return Some(["添加" + first, "添加" + b])
      }
    }
  }
  if text.length() > 100 {
    return None
  }
  let m = captures(
    text.trim().to_owned(),
    "^(?:请|帮我|麻烦|给我)*(?:增加|支持|新增|添加|做|实现)(一键)?(导出|导入)(?:与|和|以及|、)(?:一键)?(导入|导出)([\\p{L}0-9]{1,18}?)(?:[，,。；;\\s]+(?:一键)?导入(?:时|前)?(?:要|需要|请|先|必须|增加|有)*(弹窗确认|弹窗二次确认|二次确认|弹框确认))?[。！! ]*$",
  )
  if m.length() == 0 ||
    m[2] == m[3] ||
    rx(m[4], "不要|不需要|不用|吗$|可以吗|如果") {
    return None
  }
  fn name(action : String) -> String {
    m[1] +
    action +
    m[4] +
    (if m[5] != "" && action == "导入" { "（" + m[5] + "）" } else { "" })
  }
  Some([name(m[2]), name(m[3])])
}
