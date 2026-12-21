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
        found[0].title = found[0].title.replace(old~, new=next)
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
fn reconcile(tasks : Array[Task], reply : String) -> Unit {
  for line in segments(reply) {
    if has(line, [
        "未", "不会", "没有", "没", "不支持", "不能", "失败", "准备",
        "打算", "我会", "建议", "稍后", "可以做", "如果", "计划",
        "待确认", "尚需", "？", "?", "同意", "批准", "接下来",
      ]) {
      continue
    }
    if !has(line, [
        "已", "完成", "做好了", "加上了", "添加了", "通过", "修好了",
        "改好了", "恢复了", "实现了", "生效了",
      ]) {
      continue
    }
    let found = tasks.filter(fn(t) {
      t.state == "待办" && matches(t.title, line)
    })
    if found.length() == 1 {
      found[0].state = "完成"
      found[0].proof = line
    }
  }
}

///|
/// Preserve multiline messages while isolating untrusted blocks of code.
fn replay(transcript : String) -> Array[Task] {
  let tasks : Array[Task] = []
  let mut speaker = ""
  let mut lines : Array[String] = []
  let mut fenced = false
  let flush = fn() {
    match speaker {
      "user" => request(tasks, lines.join("\n"))
      "assistant" => reconcile(tasks, lines.join("\n"))
      _ => ()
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
