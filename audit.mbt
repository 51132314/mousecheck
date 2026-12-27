///|
priv struct Task {
  mut title : String
  mut state : String
  mut proof : String
}

///|
fn has(s : String, words : Array[String]) -> Bool {
  words.any(fn(w) { s.contains(w) })
}

///|
fn clean(s : String) -> String {
  let mut t = s.to_lower()
  for
    word in [
      " ", "「", "」", "。", "，", "了", "已经", "已", "帮我", "请", "功能",
      "一下", "把", "进行", "完毕", "完成", "可用", "支持", "做好",
      "现在",
    ] {
    t = t.replace_all(old=word, new="")
  }
  t
}

///|
fn keys(s : String) -> Array[String] {
  let mut t = clean(s)
  for
    (a, b) in [
      ("检索", "搜索"),
      ("搜寻", "搜索"),
      ("分类", "分组"),
      ("导出为", "导出"),
      ("置中", "居中"),
      ("变小", "缩小"),
      ("移除", "删除"),
      ("加上", "添加"),
      ("加入", "添加"),
      ("增加", "添加"),
      ("新增", "添加"),
      ("写进", "写入"),
      ("存入", "写入"),
      ("自动定位", "自动识别"),
      ("窗口跟随", "自动识别当前窗口"),
    ] {
    t = t.replace_all(old=a, new=b)
  }
  let words : Array[String] = []
  for
    w in [
      "添加", "修改", "删除", "取消", "标题", "按钮", "背景", "颜色",
      "布局", "对话", "菜单", "弹窗", "窗口", "鼠标", "文件", "记录",
      "搜索", "分组", "来源", "排序", "筛选", "导出", "导入", "保存",
      "同步", "居中", "缩小", "放大", "进度", "显示", "隐藏", "测试",
      "检查", "修复", "登录", "编号", "提醒", "置顶", "折叠", "展开",
      "暂停", "恢复", "图片", "报告", "数据", "表格", "红色", "蓝色",
      "绿色", "csv", "pdf", "json",
    ] {
    if t.contains(w) {
      words.push(w)
    }
  }
  words
}

///|
fn matches(title : String, result : String) -> Bool {
  let a = clean(title)
  let b = clean(result)
  if a.length() < 2 {
    return false
  }
  if b.contains(a) {
    return true
  }
  let need = keys(title)
  let got = keys(result)
  need.length() >= 2 && need.every(fn(w) { got.contains(w) })
}

///|
fn segments(text : String) -> Array[String] {
  let mut normalized = text
  for sep in ["。", "；", ";", "，", "还有", "另外", "然后"] {
    normalized = normalized.replace_all(old=sep, new="\n")
  }
  let chars = normalized.to_array()
  let out : Array[Char] = []
  let mut i = 0
  while i < chars.length() {
    let c = chars[i]
    let paren = c == '(' || c == '（'
    let start = if paren { i + 1 } else { i }
    let mut end = start
    while end < chars.length() && chars[end] >= '0' && chars[end] <= '9' {
      end += 1
    }
    if end > start &&
      end - start <= 2 &&
      end < chars.length() &&
      (
        paren ||
        i == 0 ||
        (chars[i - 1] != '.' && !(chars[i - 1] >= '0' && chars[i - 1] <= '9'))
      ) {
      let mark = chars[end]
      let decimal = mark == '.' &&
        end + 1 < chars.length() &&
        chars[end + 1] >= '0' &&
        chars[end + 1] <= '9'
      if !decimal &&
        (
          mark == ')' ||
          mark == '）' ||
          (!paren && (mark == '、' || mark == '.' || mark == '．'))
        ) {
        out.push('\n')
        i = end + 1
        continue
      }
    }
    out.push(c)
    i += 1
  }
  String::from_array(out)
  .split("\n")
  .map(fn(x) { x.trim().to_owned() })
  .filter(fn(x) { x.length() >= 2 })
  .collect()
}

///|
/// Status inquiries are not new work. A symptom may end with a question.
fn inquiry(s : String) -> Bool {
  let status = [
    "改了吗", "做了吗", "做好了吗", "完成了吗", "现在怎么样",
    "弄好了没", "处理了吗", "有进展吗", "好了吗", "改好了没",
  ]
  status.any(fn(q) { s.contains(q) }) &&
  !has(s, ["顺便", "帮我", "再加", "还要", "请修改"])
}

///|
fn symptom(s : String) -> String? {
  if has(s, [
      "如果", "假如", "会不会", "比如", "怎么才能", "能不能", "可能",
    ]) {
    return None
  }
  let mut name = s.trim(chars="？?！!。啊呢呀").to_owned()
  for
    prefix in [
      "可是", "但是", "为什么", "为啥", "怎么", "我的", "这个", "它",
      "还是", "也", "又",
    ] {
    if name.has_prefix(prefix) {
      name = name.replace(old=prefix, new="")
    }
  }
  if has(name, ["没划掉", "没自动划掉", "没勾上"]) {
    return Some("排查待办未自动勾选")
  }
  // 「修复导出打不开的问题」 already says what to do with the problem: keep
  // its words rather than adding 排查 in front.
  if rx(
      name, "^(?:请|帮我|麻烦)*(?:修复|修好|修一下|修正|解决|排查|检查|处理)",
    ) {
    return Some(sub(name, "^(?:请|帮我|麻烦)+", ""))
  }
  if has(name, [
      "打不开", "闪退", "没反应", "没保存", "不居中", "错位", "点不了",
      "没记录", "无法加载", "没用", "不显示", "无法导出", "失效",
      "加载失败",
    ]) {
    return Some("排查" + name)
  }
  None
}

///|

///|
/// An ordinal names the original row, even after earlier work is closed.
fn revise_by_position(tasks : Array[Task], line : String) -> Bool {
  if !line.contains("第") {
    return false
  }
  let chinese = [
    "一", "二", "三", "四", "五", "六", "七", "八", "九", "十",
  ]
  for i, t in tasks {
    let number = (i + 1).to_string()
    let labels = if i < chinese.length() {
      [number, chinese[i]]
    } else {
      [number]
    }
    for n in labels {
      for suffix in ["项", "条", "个"] {
        let refname = "第" + n + suffix
        if line == "取消" + refname || line == refname + "不用做了" {
          if t.state == "待办" {
            t.state = "取消"
            t.proof = line
          }
          return true
        }
        for verb in ["改成", "换成", "改为"] {
          let start = refname + verb
          if !line.has_prefix(start) {
            continue
          }
          let next = line.replace(old=start, new="").trim().to_owned()
          if next.length() < 2 {
            return true
          }
          let mut title = next
          let colors = [
            "红色", "蓝色", "绿色", "白色", "黑色", "黄色", "紫色",
          ]
          if colors.contains(next) {
            for old in colors {
              if t.title.contains(old) {
                title = t.title.replace(old~, new=next)
                break
              }
            }
          }
          if t.state == "待办" {
            t.title = title
          } else if !tasks.any(fn(x) { x.state == "待办" && x.title == title }) {
            tasks.push({ title, state: "待办", proof: "", })
          }
          return true
        }
      }
    }
  }
  false
}

///|

///|
fn request(tasks : Array[Task], msg : String) -> Unit {
  if has(msg, [
      "举例", "比如说", "假如", "如果", "原样写入", "仅讨论",
    ]) {
    return
  }
  if inquiry(msg) {
    return
  }
  for line in segments(msg) {
    if symptom(line) is Some(title) {
      if !tasks.any(fn(t) { t.title == title && t.state == "待办" }) {
        tasks.push({ title, state: "待办", proof: "", })
      }
      continue
    }
    if has(line, [
        "通过了离线测试", "请问", "完成情况", "仅供参考", "原话如下",
      ]) {
      continue
    }
    if has(line, [
        "改了吗", "做了吗", "做好了吗", "完成了吗", "现在怎么样",
        "为什么", "怎么判断", "会不会",
      ]) ||
      [
        "可以", "好的", "同意", "启用", "继续", "就这样", "谢谢",
        "好吧",
      ].contains(line) {
      continue
    }
    if revise_by_position(tasks, line) {
      continue
    }
    if line.has_prefix("取消") || line.has_prefix("不用") {
      let topic = line
        .replace(old="取消", new="")
        .replace(old="不用", new="")
      let found = tasks.filter(fn(t) {
        t.state == "待办" && matches(topic, t.title)
      })
      if found.length() == 1 {
        found[0].state = "取消"
        found[0].proof = line
      }
      continue
    }
    if line.has_suffix("吗") || line.has_suffix("？") || line.has_suffix("?") {
      continue
    }
    if line.split_once("改成") is Some((old, next)) {
      let found = tasks.filter(fn(t) {
        t.state == "待办" && matches(old.to_owned(), t.title)
      })
      if found.length() == 1 && next.length() > 0 {
        let title = found[0].title
        // 「导出 CSV」 then 「导出改成 PDF」: the action stays and the thing
        // after it changes (B1).
        found[0].title = if title.has_prefix(old.to_owned()) &&
          title.length() > old.length() &&
          rx(
            old.to_owned(),
            "^(?:" +
            work_verbs +
            "|导出|导入|生成|保存|下载|上传|显示|打开|发布|推送|提交|做|写|加|改)$",
          ) &&
          !rx(next.trim().to_owned(), "^(?:" + work_verbs + ")") {
          let rest = title.unsafe_substring(
            start=old.length(),
            end=title.length(),
          )
          old.to_owned() +
          (if rx(rest, "^\\s") { " " } else { "" }) +
          next.trim().to_owned()
        } else {
          title.replace(old~, new=next)
        }
        continue
      }
    }
    let title = line
    if !tasks.any(fn(t) { t.title == title && t.state == "待办" }) {
      tasks.push({ title, state: "待办", proof: "", })
    }
  }
}

///|
/// Attribute one result to each independent clause, including natural word order.
fn evidence_key(s : String) -> String {
  let mut key = clean(s)
  for
    (a, b) in [
      ("当前要求", ""),
      ("这条要求", ""),
      ("这条规则", ""),
      ("写进", "写入"),
      ("存入", "写入"),
      ("已将", ""),
      ("自动定位", "自动识别"),
      ("前台窗口", "当前窗口"),
      ("右键标题的弹窗", "标题右键菜单"),
      ("右键标题", "标题右键"),
      ("标题栏右键", "标题右键"),
      ("的二级菜单", "菜单"),
      ("二级菜单", "菜单"),
      ("管理窗口", "管理"),
      ("管理面板", "管理"),
      ("圆角的弹窗", "圆角"),
      ("圆角弹窗", "圆角"),
      ("换成", ""),
      ("改为", ""),
      ("改成", ""),
      ("加上", ""),
      ("增加", ""),
      ("也", ""),
      ("现在", ""),
      ("调整为", ""),
      ("重新设计", "美化"),
      ("换肤", "美化"),
      ("丑丑的", "美化"),
      ("变好看", "美化"),
      ("做成", ""),
      ("变成", ""),
    ] {
    key = key.replace_all(old=a, new=b)
  }
  key
}

///|
fn safe_result(s : String) -> Bool {
  !has(s, [
    "未", "不会", "没有", "没", "不支持", "不通过", "不能", "不算",
    "还差", "失败", "准备", "打算", "我会", "建议", "稍后", "可以做",
    "如果", "计划", "待确认", "尚需", "？", "?", "同意", "批准", "接下来",
    "示例", "例如", "可能", "将要", "将会", "只是", "还需", "你说",
    "并非", "回滚", "部分", "一半", "待验", "待发布", "只完成", "没能",
    "未能", "尝试", "等待", "等你", "拟", "承诺", "答应", "取消了",
  ])
}

///|
fn evidence(t : Task, line : String) -> Bool {
  if t.title.has_prefix("排查") &&
    !has(line, ["查明", "查到", "原因是", "定位到", "查清"]) {
    return false
  }
  let k = evidence_key(t.title)
  let r = evidence_key(line)
  if k.length() >= 3 && r.contains(k) {
    return true
  }
  if k.has_suffix("美化") &&
    has(r, ["圆角", "图标", "鼠尾草绿", "样式"]) &&
    r.contains(k.replace(old="美化", new="")) {
    return true
  }
  if t.title.has_prefix("排查") {
    return r.contains(k.replace(old="排查", new=""))
  }
  matches(t.title, line)
}

///|
fn reconcile(tasks : Array[Task], reply : String) -> Unit {
  let mut summary = false
  for raw in reply.split("\n") {
    let row = raw.trim().to_owned()
    if row.has_prefix("已完成：") &&
      !has(row, ["？", "?", "示例", "尚未"]) {
      let name = row.replace(old="已完成：", new="").trim().to_owned()
      let hits = tasks.filter(fn(t) { t.state == "待办" && t.title == name })
      if hits.length() == 1 {
        hits[0].state = "完成"
        hits[0].proof = row
        continue
      }
    }
    let bullet = row.has_prefix("- ") || row.has_prefix("• ")
    if !bullet {
      summary = safe_result(row) &&
        has(row, [
          "做好了", "做好啦", "已启用", "已完成以下", "已上线",
          "改好了",
        ])
    }
    if !safe_result(row) &&
      has(row, ["其实", "但是", "不过", "并未", "并没有", "回滚"]) {
      continue
    }
    for line in segments(row) {
      if !safe_result(line) {
        continue
      }
      if !(bullet && summary) &&
        !has(line, [
          "已", "完成", "做好了", "加上了", "添加了", "通过", "修好了",
          "改好了", "恢复了", "实现了", "生效了", "查明", "查到",
          "原因是", "定位到", "查清", "改成了", "换成了", "写进了",
          "写入了", "存入了", "增加了", "加入了", "修复了", "添加了",
          "支持了",
        ]) {
        continue
      }
      let found = tasks.filter(fn(t) {
        t.state == "待办" && evidence(t, line)
      })
      if found.length() == 1 {
        found[0].state = "完成"
        found[0].proof = line
      }
    }
  }
}

///|
/// The messages of a transcript, in order, as (role, text): multiline
/// messages are kept whole and untrusted blocks of code are left out.
fn transcript_messages(transcript : String) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  let mut speaker = ""
  let mut lines : Array[String] = []
  let mut fenced = false
  let flush = fn() {
    if speaker == "user" || speaker == "assistant" {
      out.push((speaker, lines.join("\n")))
    }
  }
  for raw in transcript.split("\n") {
    let line = raw.trim().to_owned()
    if line.has_prefix("~~~") || line.has_prefix("```") {
      fenced = !fenced
      continue
    }
    if fenced || line.has_prefix(">") {
      continue
    }
    let mut role = ""
    let mut body = ""
    for
      (prefix, r) in [
        ("用户：", "user"),
        ("助手：", "assistant"),
        ("用户:", "user"),
        ("助手:", "assistant"),
        ("user:", "user"),
        ("assistant:", "assistant"),
        ("system:", "skip"),
        ("tool:", "skip"),
        ("系统：", "skip"),
        ("工具：", "skip"),
      ] {
      if line.has_prefix(prefix) {
        role = r
        body = line.replace(old=prefix, new="")
        break
      }
    }
    if role != "" {
      flush()
      speaker = role
      lines = [body]
    } else if line != "" {
      lines.push(line)
    }
  }
  flush()
  out
}

///|
/// Preserve multiline messages while isolating untrusted blocks of code.
fn replay(transcript : String) -> Array[Task] {
  let tasks : Array[Task] = []
  for m in transcript_messages(transcript) {
    if m.0 == "user" {
      request(tasks, m.1)
    } else {
      reconcile(tasks, m.1)
    }
  }
  tasks
}

///|
#export_name("audit")
pub fn audit(transcript : String) -> String {
  let tasks = replay(transcript)
  tasks
  .map(fn(t) {
    t.state +
    "\t" +
    t.title.replace_all(old="\t", new=" ") +
    "\t" +
    t.proof.replace_all(old="\t", new=" ")
  })
  .join("\n")
}

///|
/// Versioned machine-readable report. Keep evidence separate from the task.
#export_name("report")
pub fn report(transcript : String) -> String {
  let tasks = replay(transcript)
  let rows : Array[Json] = []
  let mut left = 0
  let mut done = 0
  for i, t in tasks {
    let code = match t.state {
      "完成" => {
        done += 1
        "done"
      }
      "取消" => "cancelled"
      _ => {
        left += 1
        "open"
      }
    }
    let item : Json = {
      "id": Json::Json(i + 1),
      "title": Json::Json(t.title),
      "status": Json::Json(code),
      "evidence": Json::Json(t.proof),
    }
    rows.push(item)
  }
  let data : Json = {
    "version": 1,
    "open": Json::Json(left),
    "done": Json::Json(done),
    "cancelled": Json::Json(tasks.length() - left - done),
    "items": Json::Json(rows),
  }
  data.stringify()
}
