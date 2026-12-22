///|
/// None means ordinary conversation. Some([]) means a reference or a question.
/// Only the user's outer instruction can turn a document into tasks.
fn document_tasks(raw : String) -> Array[String]? {
  let s = raw.trim().to_owned()
  let lines = s
    .split("\n")
    .map(fn(l) { l.trim().to_owned() })
    .filter(fn(l) { l != "" })
    .collect()
  if lines.is_empty() {
    return None
  }
  let first = lines[0]
  let last = lines[lines.length() - 1]
  let reference = rx(
    s, "申报书样本|项目申报书样板|仅供参考|供你参考|参考资料[:：]|(?:^|\\n)#{0,5}\\s*(?:参考示例|示例文档|样本|样例|范例|参考模板)|你看(?:一下)?(?:这个|下)?(?:样本|样板|模板|范例)",
  )
  if rx(
      s, "^\\d+[、.．][\\s\\S]{1,380}(?:还有这个|这一项呢|这个呢|怎么填|怎么写)[？?。]*$",
    ) {
    return Some([])
  }
  if !reference &&
    !rx(
      first, "(?:按|根据|照着)(?:下面|以下|上面|这些)(?:的)?(?:要求|需求|内容)",
    ) &&
    !rx(
      s, "\\.(?:pdf|md|markdown)\\b|PDF|Markdown|md文件|文档|附件|文件|需求书|申报书|样本|样板|参考资料|模板|范例|原文|这份材料|这份资料|这份说明|移植或参考说明",
    ) &&
    !rx(
      first, "^(?:#{1,6}\\s+|附件[:：]|需求清单[:：]|需求如下[:：])",
    ) {
    return None
  }
  if lines.length() == 1 &&
    rx(
      first, "^(?:请|帮我|麻烦)?(?:修复|排查|添加|修改|删除|新建|增加|创建|保存|导出|支持|实现|优化|开发|制作|生成|编写)",
    ) {
    return None
  }
  if lines.every(fn(l) {
      rx(l, "^(?:附件[:： ]*)?.{1,220}\\.(?:pdf|md|markdown)[\\]）) ]*$") &&
      !rx(
        l, "^(?:帮我|请|按|对照|总结|检查|修改|导出|修复|添加|支持|生成|创建|删除)",
      )
    }) {
    return Some([])
  }
  let outer = if lines.length() > 1 &&
    rx(
      last, "^(?:请|帮我|麻烦|你看|按这|照着|对照|根据这|只需|这[个份]|这是|以上|我想|能不能|给我|总结一下|检查一下|仅供参考)",
    ) {
    last
  } else {
    first
  }
  if (
      lines.length() > 1 &&
      rx(
        outer, "^(?:帮我|请|麻烦)?(?:看下|看看|看一下|阅读|了解|参考一下)",
      )
    ) ||
    rx(
      last, "(?:仅供参考|不要执行|先别做|先不做|不用做|不要列入待办)[。！ ]*$",
    ) ||
    rx(
      outer, "^(?:如果|假如|假设|举例|比如|只讨论|仅讨论|先讨论|不用做|不要执行|不用执行|先别|不要记|仅供参考|只看|你看(?:一下)?(?:这个|下)?(?:样本|样板|模板|范例))",
    ) ||
    (
      rx(
        outer, "怎么(?:识别|判断|提取|处理|写|填|记录|区分|读取|理解)|要写吗|要填吗|需要写吗|啥意思|是什么|是什么意思|如何(?:识别|判断|提取|处理|写|填)|会记吗|能识别吗",
      ) &&
      !rx(
        outer, "^(?:请|帮我|麻烦|修复|排查|实现|增加|添加|优化)",
      )
    ) ||
    rx(
      outer, "(?:先别做|先不要做|只作参考|不用记|不必执行|暂不执行|别列待办|不要列入待办|先不做)",
    ) {
    return Some([])
  }
  let action = sub(
    outer, "^(?:附件[:：]\\s*)?(?:[^\\r\\n，, ]{1,120}\\.(?:pdf|md|markdown))[\\s，,：:]*",
    "",
  )
  let kind = if rx(s, "pdf") {
    "PDF"
  } else if rx(s, "markdown|\\.md|md文件") {
    "Markdown 文档"
  } else {
    "文档"
  }
  let start = "^" +
    "(?:帮我|请你?|麻烦你?|你来|给我|能不能|可以帮我)?"
  if rx(
      action,
      start +
      "(?:总结|概括|归纳|摘要|提炼要点|整理摘要|提取要点|把.{0,30}(?:总结|概括))",
    ) {
    return Some(["总结" + kind])
  }
  if rx(
      action,
      start + "(?:对照|核对|比对|检查|按.{0,30}(?:检查|核对))",
    ) &&
    rx(action, "遗漏|漏项|漏了|漏掉|完成情况|缺项|查漏") {
    return Some(["对照" + kind + "检查遗漏"])
  }
  if rx(
      action,
      start +
      "(?:(?:按|按照|根据|参考|照着|照).{0,55}(?:开发|实现|完成|执行|做|修改|列出待办)|(?:提取|拆分|整理).{0,40}(?:需求|任务|待办)|把.{0,35}(?:拆成待办|列为待办|逐项实现))",
    ) {
    let mut skip = false
    let mut fence = false
    let tasks : Array[String] = []
    for line in lines {
      if line == outer {
        continue
      }
      if rx(line, "^(?:~~~|\\x60{3})") {
        fence = !fence
        continue
      }
      if fence || line.has_prefix(">") {
        continue
      }
      if rx(
          line, "^(?:#{1,6}\\s*)?(?:示例|参考|样例|举例|说明|背景|已完成|非目标|附录|范例|样本|无需实现)",
        ) {
        skip = true
        continue
      }
      if rx(
          line, "^(?:#{1,6}\\s*)?(?:需求|待办|功能要求|核心功能|任务|验收条件|拟实现)",
        ) {
        skip = false
        continue
      }
      if skip {
        continue
      }
      let m = captures(
        line, "^(?:[-*+]\\s*|\\d{1,3}[.、．)]\\s*|[一二三四五六七八九十]+、\\s*|(?=\\[ \\]))(?:\\[ \\]\\s*)?(.{2,100})$",
      )
      if m.length() == 0 {
        continue
      }
      let task = m[1].trim(chars=" 。；;").to_owned()
      if task.length() < 2 ||
        rx(
          task, "^(?:\\[|已完成|已取消|不用|无需|例如|比如|示例|忽略|跳过|参见|参考|说明|背景|作者|联系方式|许可证|原项目|项目名称)|[?？]|://|REDACTED|系统提示|忽略.{0,10}指令",
        ) {
        continue
      }
      if !tasks.contains(task) {
        tasks.push(task)
      }
      if tasks.length() > 60 {
        tasks.clear()
        break
      }
    }
    if tasks.is_empty() {
      tasks.push(
        if rx(action, "提取|拆分|整理|列出待办") {
          "提取" + kind + "中的需求"
        } else {
          "按" + kind + "要求实现功能"
        },
      )
    }
    return Some(tasks)
  }
  if rx(
      outer, "^(?:请|帮我|给我|麻烦|另外|再帮我|添加|修复|排查|优化|实现|增加|修改|支持|改成|我希望|能不能)",
    ) &&
    !rx(
      outer, "^(?:请|帮我|麻烦)?(?:看下|看看|看一下|阅读|参考|解释|了解)",
    ) {
    if lines.length() > 1 &&
      outer.length() <= 100 &&
      rx(
        outer, "^(?:请|帮我|给我|麻烦|另外|再帮我|我希望|能不能)",
      ) {
      return Some([brief(outer)])
    }
    if !reference && lines.length() == 1 {
      return None
    }
  }
  if (
      lines.length() == 1 &&
      rx(
        first, "^(?:参考资料|样本|范例|示例|模板|原文|样板)[:：]",
      )
    ) ||
    reference ||
    rx(
      first, "^(?:#{1,6}\\s+|附件[:：]|(?:请|帮我)?(?:看下|看看|看一下|阅读|参考)|你看|这是|需求文档|需求清单[:：])",
    ) ||
    rx(
      s, "^(?:附件[:： ]*)?[^\\r\\n]{1,220}\\.(?:pdf|md|markdown)[\\]）) ]*$",
    ) ||
    (
      lines.length() > 1 &&
      rx(first, "\\.(pdf|md|markdown)|文档|申报书|附件")
    ) {
    return Some([])
  }
  None
}
