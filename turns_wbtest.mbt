///|
/// A tiny stand-in for the Windows list: it applies the engine's changes the
/// way C# does, so whole conversations can be replayed here.
priv struct Chat {
  rows : Array[Json]
  mut memory : String
  mut watching : Bool
  mut next : Int32
  mut clock : Double
}

///|
fn chat() -> Chat {
  { rows: [], memory: "{}", watching: false, next: 0, clock: 1000000.0, }
}

///|
fn titles(c : Chat) -> Array[String] {
  c.rows.filter(fn(r) { !flag(r, "removed") }).map(fn(r) { str(r, "title") })
}

///|
fn apply(c : Chat, result : Json) -> Unit {
  c.memory = str(result, "memory")
  for op in array_field(result, "ops") {
    if str(op, "op") == "add" {
      let raw = str(op, "raw")
      let verdict = admit({
        "title": prop(op, "title"),
        "raw": Json::string(raw),
        "existing": Json::array(
          c.rows.map(fn(r) -> Json {
            {
              "id": prop(r, "id"),
              "title": prop(r, "title"),
              "original": prop(r, "original"),
              "signature": prop(r, "signature"),
              "removed": prop(r, "removed"),
              "manual": prop(r, "manual"),
              "held": prop(r, "held"),
              "closed": Json::boolean(flag(r, "done") || flag(r, "cancelled")),
            }
          }),
        ),
      })
      if str(verdict, "action") == "insert" {
        c.next += 1
        let original = if prop(op, "original") is String(o) { o } else { raw }
        c.rows.push({
          "id": Json::string("t" + c.next.to_string()),
          "title": prop(verdict, "title"),
          "original": Json::string(original),
          "signature": prop(verdict, "sign"),
          "follow": true,
        })
      }
      continue
    }
    for i, r in c.rows {
      if str(r, "id") == str(op, "id") && r is Object(m) {
        for key in ["title", "original", "sign"] {
          if prop(op, key) is String(v) {
            m[if key == "sign" { "signature" } else { key }] = Json::string(v)
          }
        }
        c.rows[i] = Json::object(m)
      }
    }
  }
  match str(result, "watching") {
    "add" => c.watching = true
    "remove" => c.watching = false
    _ => ()
  }
}

///|
fn say(
  c : Chat,
  user : Bool,
  text : String,
  smart~ : Bool = false,
  feature~ : Bool = false,
) -> Json {
  c.clock += 1000.0
  let result = turn({
    "user": Json::boolean(user),
    "text": Json::string(text),
    "feature": Json::boolean(feature),
    "now": Json::number(c.clock),
    "memory": Json::string(c.memory),
    "items": Json::array(c.rows),
    "smart": Json::boolean(smart),
    "active": Json::boolean(c.watching),
  })
  apply(c, result)
  result
}

///|
test "a bare imperative takes the assistant's last offer, or nothing" {
  for smart in [false, true] {
    let c = chat()
    let r = say(c, true, "做啊", smart~)
    assert_true(str(r, "path") == "short" && c.rows.is_empty())
    ignore(
      say(
        c,
        false,
        "我觉得还应该做一个**通用接入入口**，让其他编程工具也能把对话内容交给 mousecheck。",
        smart~,
      ),
    )
    let other = chat()
    ignore(say(other, true, "加一个", smart~))
    assert_true(other.rows.is_empty())
    ignore(say(c, true, "做啊", smart~))
    inspect(titles(c).join(","), content="做一个通用接入入口")
    ignore(
      say(
        c,
        false,
        "我建议添加搜索框。也可以增加筛选。",
        smart~,
      ),
    )
    ignore(say(c, true, "那你现在加", smart~))
    ignore(say(c, false, "我可以修复标题。", smart~))
    ignore(say(c, true, "为什么", smart~))
    ignore(say(c, true, "修吧", smart~))
    inspect(titles(c).length(), content="1")
  }
}

///|
test "context survives a reaction, and status reports keep follow-up" {
  for smart in [false, true] {
    let c = chat()
    ignore(say(c, false, "我建议把工具栏迁移到新版。", smart~))
    ignore(say(c, true, "。。。。。。", smart~))
    ignore(say(c, false, "对不起，我错了。", smart~))
    ignore(say(c, true, "你倒是做啊？", smart~))
    inspect(titles(c).join(","), content="把工具栏迁移到新版")
    assert_true(c.watching)
    let status = say(c, true, "保存了", smart~)
    assert_true(flag(status, "returned"))
    inspect(titles(c).length(), content="1")
    assert_true(c.watching)
    ignore(say(c, true, "刚才又没记也没催", smart~))
    ignore(
      say(c, true, "一项都不勾，也把保存了误记为待办", smart~),
    )
    inspect(titles(c).length(), content="5")
    assert_true(c.watching)
  }
}

///|
test "remembered offers expire after ten minutes" {
  let c = chat()
  ignore(say(c, false, "我觉得还应该做一个**通用接入入口**。"))
  c.clock += memory_life
  ignore(say(c, true, "做啊"))
  assert_true(c.rows.is_empty())
}

///|
test "a feature request is recorded, then refined by 默认开启 and nothing else" {
  let phrase = "我觉得应该增加自由选择是否自动跟进该待办的功能"
  let c = chat()
  let r = say(c, true, phrase, feature=true)
  inspect(str(r, "path"), content="feature")
  inspect(
    titles(c).join(","),
    content="每条待办可单独开关自动跟进",
  )
  assert_true(c.watching)
  let lonely = chat()
  ignore(say(lonely, true, "默认关闭", feature=true))
  assert_true(lonely.rows.is_empty())
  ignore(say(c, true, "默认开启", feature=true))
  inspect(
    titles(c).join(","),
    content="每条待办可单独开关自动跟进（默认开启）",
  )
  assert_true(str(c.rows[0], "original").contains(phrase))
  // The refinement can be changed again while it is fresh.
  ignore(say(c, true, "默认关闭", feature=true))
  inspect(
    titles(c).join(","),
    content="每条待办可单独开关自动跟进（默认关闭）",
  )
  assert_false(str(c.rows[0], "original").contains("默认开启"))
}

///|
test "a missing record is a repair task in either mode" {
  for smart in [false, true] {
    let c = chat()
    ignore(
      say(
        c,
        true,
        "普通模式不记那条 优化一下",
        smart~,
        feature=true,
      ),
    )
    ignore(
      say(
        c,
        true,
        "普通模式不记那条 优化一下",
        smart~,
        feature=true,
      ),
    )
    inspect(
      titles(c).join(","),
      content="修复普通模式漏记需求的问题",
    )
  }
}

///|
test "custom rules and ignore words leave short replies alone" {
  let c = chat()
  ignore(say(c, false, "我可以修复标题。"))
  let custom = turn({
    "user": true,
    "text": "修吧",
    "edited": true,
    "now": 1.0,
    "items": [],
  })
  assert_false(flag(custom, "handled"))
  let ignored = turn({
    "user": true,
    "text": "随口一说 修吧",
    "ignore": ["随口一说"],
    "now": 1.0,
    "items": [],
  })
  assert_true(flag(ignored, "handled"))
  inspect(str(ignored, "watching"), content="remove")
  assert_true(prop(ignored, "subject") == Json::null())
}

///|
test "a new single task becomes what a later correction refers to" {
  let r = remember_edit({
    "before": ["a旧任务"],
    "now": 5.0,
    "memory": "{}",
    "items": [
      { "id": "a", "title": "旧任务" },
      { "id": "b", "title": "新任务" },
      { "id": "c", "title": "手动", "manual": true },
    ],
  })
  inspect(strings(r, "aimIds").join(","), content="b")
  assert_true(str(r, "memory").contains("\"fault\""))
  let two = remember_edit({
    "before": [],
    "now": 5.0,
    "memory": "{\"fault\":{\"v\":\"x\",\"at\":1}}",
    "items": [
      { "id": "a", "title": "一" },
      { "id": "b", "title": "二" },
      { "id": "c", "title": "三" },
    ],
  })
  inspect(strings(two, "aimIds").length(), content="2")
  assert_false(str(two, "memory").contains("fault"))
  assert_true(
    is_bare_action("那你赶紧改一下吧！") &&
    !is_bare_action("做一个搜索框"),
  )
}

///|
test "live captures and plans become explicit changes that spare user tasks" {
  let rows : Json = [
    { "id": "a", "title": "添加搜索按钮" },
    { "id": "b", "title": "导出 CSV", "manual": true },
  ]
  let added = capture({
    "text": "1. 添加保存按钮 2. 修改标题颜色",
    "rows": rows,
  })
  assert_true(flag(added, "changed"))
  let ops = array_field(added, "ops")
  inspect(
    ops.map(fn(o) { str(o, "title") }).join(","),
    content="添加保存按钮,修改标题颜色",
  )
  assert_true(
    ops.all(fn(o) {
      str(o, "op") == "add" &&
      str(o, "original") == "1. 添加保存按钮 2. 修改标题颜色"
    }),
  )
  let renamed = array_field(
    capture({ "text": "第一项改成添加红色搜索按钮", "rows": rows }),
    "ops",
  )
  inspect(str(renamed[0], "title"), content="添加红色搜索按钮")
  inspect(str(renamed[0], "id"), content="a")
  // A manual task is never renamed by a capture.
  let spared = capture({ "text": "第二项改成导出 PDF", "rows": rows })
  assert_true(array_field(spared, "ops").all(fn(o) { str(o, "id") != "b" }))
  let quiet = capture({ "text": "好的", "rows": rows })
  assert_false(flag(quiet, "changed"))
  let plan = plan_ops({
    "rows": rows,
    "writer": "智能模型",
    "plan": [
      { "action": "add", "title": "加说明", "source": "请加说明" },
      {
        "action": "rename",
        "id": "a",
        "title": "添加蓝色搜索按钮",
        "source": "搜索按钮改成蓝色",
      },
      { "action": "cancel", "id": "b" },
      { "action": "cancel", "id": "missing" },
    ],
  })
  let ops = array_field(plan, "ops")
  inspect(ops.length(), content="2")
  inspect(str(ops[0], "writer"), content="智能模型")
  inspect(str(ops[0], "raw"), content="请加说明")
  inspect(str(ops[1], "title"), content="添加蓝色搜索按钮")
  inspect(str(ops[1], "sign"), content=flat_key("搜索按钮改成蓝色"))
}

///|
test "follow-up survives a restart only where there is still work" {
  let r = kept_watch({
    "watching": ["a", "b", "c", "d", "e"],
    "blocked": ["d"],
    "items": [
      { "sid": "a", "follow": true },
      { "sid": "b", "done": true },
      { "sid": "c", "follow": false },
      { "sid": "d" },
      { "sid": "e", "held": true },
      { "sid": "f" },
    ],
  })
  inspect(strings(r, "keep").join(","), content="a")
}

///|
test "the options an assistant reply ends with are remembered" {
  let ask_two =
    #|还有两件等你定：
    #|- **右键标题改来源和标题**（新功能）：要不要加？
    #|- **连接程序改走 Claude Code 专用入口**（加上以后我们这个对话会显示「Claude Code」）：要不要改？
  inspect(
    listed_options(ask_two).join(" / "),
    content="右键标题改来源和标题 / 连接程序改走 Claude Code 专用入口",
  )
  let numbered =
    #|这次做了什么
    #|1. 已经把提示词挪到 MoonBit
    #|2. 已经补了测试
    #|
    #|两件事要你定：
    #|1. 要我把这 6 次提交上传到你的 GitHub 公开仓库吗？
    #|2. 「听懂那两件」照上条说的做法做，可以吗？
  inspect(
    listed_options(numbered).join(" / "),
    content="把这 6 次提交上传到你的 GitHub 公开仓库 / 听懂那两件照上条说的做法做",
  )
  // A report without a question offers nothing to pick.
  inspect(
    listed_options("做好了：\n1. 改标题\n2. 加按钮").length(),
    content="0",
  )
  // One item is a single offer, not options.
  inspect(listed_options("要不要：\n- 改标题？").length(), content="0")
}

///|
test "a reply picks all, some or none of the remembered options, and never guesses" {
  let two = [
    "右键标题改来源和标题", "连接程序改走 Claude Code 入口",
  ]
  let three = ["改标题", "加按钮", "导出 CSV"]
  let pick = fn(t : String, o : Array[String]) -> String {
    match pick_options(t, o) {
      Some(p) => "[" + p.join(",") + "]"
      None => "none"
    }
  }
  inspect(
    pick("刚才你问我那两件都做", two),
    content="[右键标题改来源和标题,连接程序改走 Claude Code 入口]",
  )
  inspect(
    pick("都要", two),
    content="[右键标题改来源和标题,连接程序改走 Claude Code 入口]",
  )
  inspect(pick("按第二个", three), content="[加按钮]")
  inspect(
    pick("第一个和第三个吧", three),
    content="[改标题,导出 CSV]",
  )
  inspect(pick("最后一个", three), content="[导出 CSV]")
  inspect(pick("都不要", three), content="[]")
  inspect(pick("三件都做", two), content="none")
  inspect(pick("第四个", three), content="none")
  inspect(pick("都可以", two), content="none")
  inspect(pick("第二个问题是什么意思", three), content="none")
  inspect(pick("先放着", three), content="none")
  inspect(pick("每次都要简洁", three), content="none")
  inspect(
    pick("两个都要吧！", two),
    content="[右键标题改来源和标题,连接程序改走 Claude Code 入口]",
  )
  inspect(pick("都做", ["只有一项"]), content="none")
}

///|
test "options from one reply are recorded when the next message picks them" {
  let c = chat()
  ignore(
    say(
      c, false, "还有两件等你定：\n- **右键标题改来源和标题**：要不要加？\n- **连接程序改走 Claude Code 入口**：要不要改？",
    ),
  )
  let r = say(
    c,
    true,
    "对了 现在还有这个问题吗 刚才你问我那两件都做",
    feature=true,
  )
  inspect(
    titles(c).join(","),
    content="右键标题改来源和标题,连接程序改走 Claude Code 入口",
  )
  assert_true(c.watching)
  // The rest of the message is still read by the usual rules.
  assert_false(flag(r, "handled"))
  // Options are used once and are forgotten after the next reply.
  let again = chat()
  ignore(say(again, false, "要不要：\n1. 改标题？\n2. 加按钮？"))
  ignore(say(again, false, "好的，我先等你决定。"))
  ignore(say(again, true, "都做"))
  assert_true(again.rows.is_empty())
  let late = chat()
  ignore(say(late, false, "要不要：\n1. 改标题？\n2. 加按钮？"))
  late.clock += memory_life
  ignore(say(late, true, "都做"))
  assert_true(late.rows.is_empty())
}

///|
test "a short yes to a concrete question records what was asked" {
  inspect(
    asked_actions("改好了。\n\n要我把导出改成 CSV 吗？").join("\n"),
    content="把导出改成 CSV",
  )
  inspect(
    asked_actions("要不要加一个深色模式？").join("\n"),
    content="加一个深色模式",
  )
  // A question naming the work only by 「这个改法」 reads the plan above it;
  // with none, nothing is recorded.
  inspect(
    asked_actions("要我照这个改法做吗？").join("\n"),
    content="",
  )
  inspect(
    asked_actions(
      "改法：导出改成 CSV。\n\n要我照这个改法做吗？",
    ).join("\n"),
    content="导出改成 CSV",
  )
  inspect(asked_actions("要我继续吗？").join("\n"), content="")
  inspect(
    asked_actions(
      "要我把导出改成 CSV 吗？\n\n另外，标题我也看过了。",
    ).join("\n"),
    content="",
  )
  let c = chat()
  ignore(
    say(c, false, "页面改好了。要我顺便把导出改成 CSV 吗？"),
  )
  ignore(say(c, true, "按你说的做"))
  inspect(titles(c).join(","), content="把导出改成 CSV")
  let other = chat()
  ignore(say(other, false, "要我把导出改成 CSV 吗？"))
  ignore(say(other, true, "先不用"))
  assert_true(other.rows.is_empty())
}

///|
test "a space before a request opening separates two requests" {
  let r = desktop_capture({
    "text": "检查手机布局 补上删除按钮",
    "words": [],
    "ignore": [],
  })
  inspect(
    array_field(r, "rows").map(fn(o) { str(o, "title") }).join(" | "),
    content="检查手机布局 | 补上删除按钮",
  )
  let explain = desktop_capture({
    "text": "我是说 它怎么没自动划掉待办 这一条",
    "words": [],
    "ignore": [],
  })
  inspect(array_field(explain, "rows").length(), content="0")
}

///|
test "a polite question with spaces stays one request instead of two halves" {
  let q = desktop_capture({
    "text": "能不能在我说可以 按你说的做 这类话的时候 把你刚刚说的当成待办记下来？",
    "words": [],
    "ignore": [],
  })
  let rows = array_field(q, "rows")
  inspect(rows.length(), content="1")
  assert_true(
    str(rows[0], "title").contains("按你说的做") &&
    str(rows[0], "title").contains("当成待办"),
  )
  let mixed = desktop_capture({
    "text": "检查手机布局 补上删除按钮",
    "words": [],
    "ignore": [],
  })
  inspect(array_field(mixed, "rows").length(), content="2")
}
