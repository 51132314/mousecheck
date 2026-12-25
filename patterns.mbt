///|
/// Static regular expressions only. User-defined keywords are compared literally.
/// The JS target exposes Unicode character classes and lookarounds via RegExp.
extern "js" fn rx(s : String, pattern : String) -> Bool =
  #| (s, pattern) => new RegExp(pattern,'iu').test(s)

///|
extern "js" fn sub(
  s : String,
  pattern : String,
  replacement : String,
) -> String =
  #| (s, pattern, replacement) => s.replace(new RegExp(pattern,'giu'),replacement)

///|
extern "js" fn captures(s : String, pattern : String) -> FixedArray[String] =
  #| (s, pattern) => (s.match(new RegExp(pattern,'iu')) || []).map(v=>v||'')

///|
extern "js" fn divide(s : String, pattern : String) -> FixedArray[String] =
  #| (s, pattern) => s.split(new RegExp(pattern,'iu'))

///|
fn flat_key(s : String) -> String {
  sub(s, "[\\p{P}\\s]", "").to_lower()
}

///|
fn object_key(s : String) -> String {
  sub(
    flat_key(s),
    "^(?:请|把|帮我|再|加上|增加|添加|加个|加一个|加|补上|做一个|做个|做|设置|检查|测试|改成|换成|更新|修改|支持|实现|写|修复|新的|一个|个)+",
    "",
  )
}

///|
fn ui_key(raw : String) -> String {
  if raw.length() > 65 {
    return ""
  }
  let s = sub(
    raw.trim().to_owned(),
    "^(?:[-*•]\\s*|[0-9]+[.、]\\s*)|\\*\\*|[「」]|[。：:]+$",
    "",
  )
  if rx(
      s, "没|不|失败|尚未|待验证|暂|计划|可能|建议|准备|未实现|未启用|需确认|还要|假设|示例|预计|以后|打算|将|[？?]",
    ) {
    return ""
  }
  let m = captures(
    s, "^(?:点击|点开)(.{1,12}?)(?:之后|后|会|即可)?(?:弹出|打开)(?:独立|新)?(窗口|弹窗|面板|对话框)$",
  )
  if m.length() > 0 {
    return "open/" + m[1] + "/" + m[2]
  }
  let g = captures(
    s, "^(?:可以|支持|可)?(?:按|根据)(.{1,8}?)(分组|分类|筛选|排序)(?:对话|会话|列表|内容)?$",
  )
  if g.length() > 0 {
    return "by/" + g[1] + "/" + g[2].replace(old="分类", new="分组")
  }
  let h = captures(
    s, "^(顶部|顶上|底部|下方)(?:有|添加|增加)?(?:搜索栏|搜索框)?(?:可以|支持|可)?搜索(?:对话|会话)?(.{1,8})$",
  )
  if h.length() > 0 {
    return "find/" + h[1].replace(old="顶上", new="顶部") + "/" + h[2]
  }
  ""
}

///|
fn ui_parts(text : String) -> Array[String] {
  if text.length() > 500 ||
    rx(
      text, "[?？「」“”]|示例|假设|如果|不要|请问|怎么|为什么|例如|取消|不用|是否|只是|不需要|原样|^比如",
    ) {
    return []
  }
  let parts = divide(
    text, "(?:\\s+|[，,；;。]\\s*)(?=(?:点击|点开|按|根据|顶部|顶上|底部|下方|可以按|支持按|可按|可以根据|支持根据))",
  )
  if parts.length() < 2 || parts.length() > 12 {
    return []
  }
  let out : Array[String] = []
  for p in parts {
    if ui_key(p) == "" {
      return []
    }
    out.push(p)
  }
  out
}

///|
/// Every match of a static pattern.
extern "js" fn all_matches(s : String, pattern : String) -> FixedArray[String] =
  #| (s, pattern) => s.match(new RegExp(pattern,'giu')) || []

///|
/// The text before and after the first literal occurrence of a name, case
/// ignored; [] when it is not there.
extern "js" fn around(s : String, needle : String) -> FixedArray[String] =
  #| (s, needle) => { const i = s.toLowerCase().indexOf(needle.toLowerCase()); return i < 0 || !needle ? [] : [s.slice(0, i), s.slice(i + needle.length)] }

///|
/// 「B1 到 B4」「B1–B4」「T1~T9」 as 「B1、B2、B3、B4」; 「A 到 E」 as
/// 「A、B、C、D、E」.
extern "js" fn expand_code_ranges(s : String) -> String =
  #| (s) => s.replace(/(?<![A-Za-z0-9])([A-Z])\s*(?:到|至|-|–|—|~|～)\s*([A-Z])(?![A-Za-z0-9])/gu, (all, a, b) => { const x = a.charCodeAt(0), y = b.charCodeAt(0); if (!(y > x) || y - x > 12) return all; const out = []; for (let i = x; i <= y; i++) out.push(String.fromCharCode(i)); return out.join('、') }).replace(/(?<![A-Za-z0-9])([A-Z])([0-9]{1,2})\s*(?:到|至|-|–|—|~|～)\s*\1?([0-9]{1,2})(?![0-9])/gu, (all, l, a, b) => { const x = +a, y = +b; if (!(y > x) || y - x > 20) return all; const out = []; for (let i = x; i <= y; i++) out.push(l + i); return out.join('、') })
