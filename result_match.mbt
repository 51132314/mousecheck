///|
/// Match changed word order, keeping both the operation and the full object.
/// This pass is deliberately exact after normalization, not a bag of keywords.
fn result_phrase(raw : String) -> String {
  let mut s = raw.to_lower().trim(chars=" 。！!").to_owned()
  for
    (from, to) in [
      ("**", ""),
      (" ", ""),
      ("已经", ""),
      ("已", ""),
      ("了", ""),
      ("的", ""),
      ("我把", ""),
      ("我将", ""),
      ("我给", ""),
      ("现已", ""),
      ("现在", ""),
      ("加好", "添加"),
      ("加上", "添加"),
      ("新增", "添加"),
      ("增加", "添加"),
      ("提交成功", "提交"),
      ("成功提交", "提交"),
      ("保存成功", "保存"),
      ("可以自动", "自动"),
      ("能自动", "自动"),
      ("自动定位", "自动识别"),
      ("前台窗口", "当前窗口"),
      ("实现自动", "自动"),
      ("支持自动", "自动"),
      ("写进", "写入"),
      ("记入", "写入"),
      ("存入", "写入"),
      ("这条要求", ""),
      ("当前要求", ""),
      ("这条规则", ""),
    ] {
    s = s.replace_all(old=from, new=to)
  }
  for prefix in ["我", "把", "将", "请", "帮我", "再", "给"] {
    if s.has_prefix(prefix) {
      s = s.replace(old=prefix, new="")
    }
  }
  s
}

///|
fn bug_phrase(raw : String) -> String {
  let mut s = result_phrase(raw)
  for
    (from, to) in [
      ("排查", ""),
      ("原因", ""),
      ("问题", ""),
      ("故障", ""),
      ("没自动勾选", "漏勾"),
      ("未自动勾选", "漏勾"),
      ("没有自动勾选", "漏勾"),
      ("未自动划掉", "漏勾"),
      ("没自动划掉", "漏勾"),
      ("未自动催办", "漏催"),
      ("没自动催办", "漏催"),
      ("没有自动催办", "漏催"),
      ("漏记待办", "待办漏记"),
      ("漏勾待办", "待办漏勾"),
      ("漏催待办", "待办漏催"),
    ] {
    s = s.replace_all(old=from, new=to)
  }
  if ["漏勾", "漏记", "漏催"].contains(s) {
    "待办" + s
  } else {
    s
  }
}

///|
fn outcome_matches(title : String, line : String) -> Bool {
  if line.length() > 160 ||
    has(line, [
      "准备", "待确认", "用户", "还需", "如果", "计划", "未能", "先不",
      "即将", "尝试", "失败", "部分", "回滚", "尚未", "未完成", "还没",
      "还未", "？", "?", "示例", "引用", "建议", "以后", "提醒你",
      "说过", "只是", "撤销", "暂未", "稍后", "我会", "等你", "授权",
      "批准", "；", "，", ",",
    ]) {
    return false
  }
  if title.has_prefix("排查") {
    let problem = bug_phrase(title)
    if problem.length() < 3 {
      return false
    }
    let result = result_phrase(line)
    for
      verb in [
        "查明", "查清", "定位到", "找到", "修复", "修好", "解决",
        "修正",
      ] {
      if result.has_prefix(verb) &&
        (
          has(line, ["已", "了"]) ||
          has(verb, ["查明", "查清", "定位到"])
        ) &&
        bug_phrase(result.replace(old=verb, new="")) == problem {
        return true
      }
      if result.has_suffix(verb) &&
        has(line, ["已", "了"]) &&
        bug_phrase(result.replace(old=verb, new="")) == problem {
        return true
      }
    }
    return false
  }
  if !safe_result(line) ||
    !has(line, [
      "已", "好了", "加上了", "添加了", "提交成功", "提交了", "保存成功",
      "写入了", "写进了", "实现了", "支持了", "恢复了", "删除了",
    ]) {
    return false
  }
  let task = result_phrase(title)
  let reply = result_phrase(line)
  for
    op in [
      "添加", "修改", "自动识别", "写入", "提交", "保存", "导出",
      "导入", "删除", "恢复", "启用", "安装", "修复", "更新", "发布",
      "上传", "下载", "隐藏", "显示", "关闭", "打开", "优化", "改进",
    ] {
    if !task.has_prefix(op) && !task.has_suffix(op) {
      continue
    }
    let object = task.replace(old=op, new="")
    if object.length() < 2 {
      continue
    }
    if reply == object + op || reply == op + object {
      return true
    }
  }
  false
}
