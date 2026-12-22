///|
/// Read match positions from the same UTF-16 string as the host. The pattern is
/// defined by the module. Quoted examples never create list boundaries.
extern "js" fn spans(
  text : String,
  pattern : String,
) -> FixedArray[FixedArray[Int32]] =
  #| (s,p) => Array.from(s.matchAll(new RegExp(p,'giu')), m=>[m.index,m.index+m[0].length])

///|
extern "js" fn mask_quotes(text : String) -> String =
  #| s => s.replace(/“[^”\n]*”|「[^」\n]*」|"[^"\n]*"|‘[^’\n]*’|\x60[^\x60\n]*\x60/gu, m=>'_'.repeat(m.length))

///|
fn list_index(mark : String) -> Int32 {
  let digits = "零一二三四五六七八九十".to_array()
  let mut value = 0
  for c in mark {
    if c >= '0' && c <= '9' {
      value = value * 10 + (c.to_int() - 48)
    } else if c == '十' {
      value = if value == 0 { 10 } else { value * 10 }
    } else {
      for i, d in digits {
        if c == d {
          value += i
          break
        }
      }
    }
  }
  value
}

///|
fn numbered_items(text : String) -> Array[String]? {
  if text.length() > 48000 ||
    text.contains("\u0060\u0060\u0060") ||
    !rx(text, "[.．、)）]") {
    return None
  }
  let mask = mask_quotes(text)
  let matches = spans(
    mask, "(?<![0-9.．])(?:[（(][0-9一二三四五六七八九十]{1,2}[）)]|[0-9一二三四五六七八九十]{1,2}[.．、)）](?![0-9]))",
  )
  if matches.length() < 2 {
    return None
  }
  let prefix = mask[:matches[0][0]].to_owned()
  if prefix != "" &&
    !rx(
      prefix, "[\\s:：,，;；。]$|(?:要求|任务|待办|如下|几点|件事|修改|改动)$",
    ) {
    return None
  }
  if matches.length() > 60 ||
    prefix.length() > 100 ||
    rx(
      prefix, "举例|示例|比如|例如|格式|原文|原样|照抄|引用|选项|选择|哪个好|比较|区别|正文|文案|候选|如下内容|以下内容|只回复|只输出|请问|假如|如果|为什么|怎么|是否|不要|先别|不用|取消|仅讨论|已有|已完成|[？?]",
    ) ||
    rx(
      text, "选哪个|哪个好|二选一|三选一|哪一种|哪个更|会记吗|标出来的",
    ) {
    return Some([])
  }
  let parts : Array[String] = []
  let mut previous = -1
  for i, m in matches {
    let mark = list_index(mask[m[0]:m[1]].to_owned())
    if previous >= 0 && mark != previous + 1 {
      return None
    }
    previous = mark
    let end = if i + 1 < matches.length() {
      matches[i + 1][0]
    } else {
      text.length()
    }
    let p = text[m[1]:end].trim(chars=" \t\r\n，,。；;、").to_owned()
    if p == "" || p.length() > 300 || p.contains("://") {
      return Some([])
    }
    if rx(
        p, "[？?]$|^(?:怎么|为什么|是否|可以吗|仅供参考|先别|不用做|不要执行|不用执行|已完成|已取消|取消任务|忽略这条)|(?:吗|怎么办|是什么|不做了|不用做了)$",
      ) {
      continue
    }
    parts.push(p)
  }
  Some(parts)
}

///|
fn independent(text : String) -> Array[String] {
  if text.length() > 48000 || text.contains("\u0060\u0060\u0060") {
    return []
  }
  if numbered_items(text) is Some(parts) {
    return parts
  }
  if rx(
      text, "^(?:怎么|怎样|如何|为什么|是否|比如|例如|假如|如果|不要|不需要|不用|请问|能否解释|仅讨论|先别)|(?:^举例|^示例|只回复|只输出|原样|不要执行|照抄)",
    ) {
    return []
  }
  let ui = ui_parts(text)
  if ui.length() > 0 {
    return ui
  }
  let action = "(?:在[^，。；\\n]{1,25}?(?:新建|建个|创建|保存|写入|添加|放置|生成)|新建|创建|建一个|写入|写上|写个|写一|写到|输入|填入|插入|改名|重命名|移动|缩短|扩大|精简|保留|复制|粘贴|删除|删掉|移除|保存|导出|导入|增加|添加|加上|修改|改成|换成|取消|打开|关闭|读取|检查|测试|验证|修复|调整|整理|记录|查找|发送|生成|下载|上传|安装|更新|实现|支持|显示|隐藏|设置|补充|补上|给我|帮我|把|将|运行|执行|打印|输出|绘制|做一个|create\\b|add\\b|write\\b|save\\b|delete\\b|test\\b|check\\b|export\\b)"
  let join = "[\\r\\n；;。]+|(?:[，,、]\\s*|\\s+|(?:然后再|再帮我|然后|最后|并且|并将|顺便|接着|同时|再|并|以及|还有|另外|和)\\s*|\\s+and\\s+)(?=(?:再|先|然后|接着|最后|并且|还要|同时)*" +
    action +
    ")"
  let cuts = spans(mask_quotes(text), join)
  if cuts.length() == 0 || cuts.length() > 60 {
    return []
  }
  let out : Array[String] = []
  let mut start = 0
  for i in 0..<(cuts.length() + 1) {
    let end = if i == cuts.length() { text.length() } else { cuts[i][0] }
    let p = text[start:end].trim(chars=" ，,、\t：:").to_owned()
    if i < cuts.length() {
      start = cuts[i][1]
    }
    let line = sub(
      sub(
        p,
        "^(?:先|再|然后|最后|接着|并且|同时)(?=" + action + ")",
        "",
      ),
      "^(?:请|麻烦)?(?:帮我)?(?:完成以下任务|做两件事|测试功能|要求|任务)[:：]\\s*",
      "",
    )
    if line.length() < 2 {
      continue
    }
    if line.length() >= 300 ||
      !rx(
        line,
        "^(?:请你|请|麻烦|先|再|还要|同时|然后|最后|并且)*" +
        action,
      ) ||
      rx(line, "不需要|不用|不要|^取消|[?？]$|://") {
      return []
    }
    out.push(line)
  }
  if out.length() >= 2 {
    out
  } else {
    []
  }
}
