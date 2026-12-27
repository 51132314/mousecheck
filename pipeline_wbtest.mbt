///|
test "the window's end-to-end conversation, run through the pipeline" {
  let d = desk()
  ignore(
    desk_send(
      d, true, "检查手机布局，补上删除按钮，缩短待办文案",
    ),
  )
  inspect(d.items.length(), content="3")
  ignore(desk_send(d, true, "再加一个红色按钮"))
  ignore(desk_send(d, true, "把红色按钮换成蓝色按钮"))
  ignore(desk_send(d, true, "不用缩短待办文案了"))
  inspect(d.items.length(), content="4")
  inspect(str(d.items[3], "title"), content="加一个蓝色按钮")
  assert_true(flag(d.items[2], "cancelled"))
  let reminder = desk_send(
    d, false, "已完成：检查手机布局。删除按钮已补上。准备加一个蓝色按钮。",
  )
  assert_true(
    reminder.contains("蓝色按钮") &&
    !reminder.contains("删除按钮") &&
    !reminder.contains("缩短"),
  )
  inspect(desk_send(d, false, "我会继续做。"), content="")
  inspect(
    desk_send(d, false, "蓝色按钮已加上。", again=true),
    content="",
  )
  assert_true(d.items.all(fn(i) { flag(i, "done") || flag(i, "cancelled") }))
  ignore(desk_send(d, true, "再加一个灰色按钮"))
  inspect(desk_send(d, false, "需要你批准后才能继续。"), content="")
  ignore(desk_send(d, true, "先停一下"))
  inspect(desk_send(d, false, "好的"), content="")
  ignore(desk_send(d, true, "继续"))
  inspect(desk_send(d, false, "我会做", again=true), content="")
  ignore(desk_send(d, true, "取消全部"))
  inspect(desk_send(d, false, "明白了"), content="")
  assert_true(flag(d.items[d.items.length() - 1], "cancelled"))
  ignore(desk_send(d, true, "添加提醒"))
  set_field(d, str(d.items[d.items.length() - 1], "id"), "removed", true)
  inspect(desk_send(d, false, "好的"), content="")
  inspect(desk_send(d, true, "[别漏了·收工核对] 测试"), content="")
}

///|
/// A model answer in the shape the window's smart mode receives.
fn model_said(changes : Array[Json], review~ : String = "") -> String {
  let answer : Map[String, Json] = { "changes": Json::array(changes) }
  if review != "" {
    answer["review"] = Json::string(review)
  }
  Json::object(answer).stringify()
}

///|
fn last_item(d : Desk) -> Json {
  let visible = d.items.filter(fn(i) { !flag(i, "removed") })
  visible[visible.length() - 1]
}

///|
test "smart mode: model edits, negative quotes, and the offline fallback" {
  let d = desk()
  ignore(
    desk_send(
      d,
      true,
      "最上头那行字大一点",
      smart=true,
      answer=model_said([
        { "action": "add", "title": "放大标题", "quote": "字大一点" },
      ]),
    ),
  )
  inspect(d.items.length(), content="1")
  let id = str(d.items[0], "id")
  ignore(
    desk_send(
      d,
      true,
      "还是小点吧",
      smart=true,
      answer=model_said([
        {
          "action": "rename",
          "id": Json::string(id),
          "title": "缩小标题",
          "quote": "还是小点吧",
        },
      ]),
    ),
  )
  inspect(str(d.items[0], "title"), content="缩小标题")
  let done : Array[Json] = [
    { "action": "done", "id": Json::string(id), "quote": "标题已缩小" },
  ]
  assert_true(
    desk_send(
      d,
      false,
      "还没确认标题已缩小。",
      answer=model_said(done),
      smart=true,
    ).contains("缩小标题"),
  )
  assert_true(!flag(d.items[0], "done"))
  inspect(
    desk_send(
      d,
      false,
      "标题已缩小。",
      again=true,
      answer=model_said(done),
      smart=true,
    ),
    content="",
  )
  assert_true(flag(d.items[0], "done"))
  inspect(str(d.items[0], "proof"), content="标题已缩小")
  ignore(desk_send(d, true, "检查清单", smart=true))
  inspect(str(last_item(d), "title"), content="检查清单")
  ignore(desk_send(d, true, "请添加说明"))
  assert_true(
    desk_send(d, false, "请添加说明。").contains("添加说明"),
  )
  ignore(desk_send(d, true, "停止"))
  inspect(desk_send(d, false, "准备检查清单。"), content="")
  ignore(desk_send(d, true, "继续"))
  inspect(
    desk_send(d, false, "已完成：检查清单。说明已添加。"),
    content="",
  )
}

///|
test "an unreadable model answer is handled like a failed call" {
  let d = desk()
  ignore(desk_send(d, true, "添加导出按钮", answer="{}", smart=true))
  inspect(str(last_item(d), "title"), content="添加导出按钮")
  ignore(
    desk_send(d, true, "修复登录页", answer="不是 JSON", smart=true),
  )
  inspect(str(last_item(d), "title"), content="修复登录页")
}

///|
test "short replies take their subject from the conversation, in both modes" {
  for smart in [false, true] {
    let d = desk()
    let quiet = model_said([], review="allow")
    ignore(
      desk_send(
        d,
        false,
        "检查过后发现一个问题。搜索速度确实还不够快。",
        smart~,
        answer=quiet,
      ),
    )
    ignore(desk_send(d, true, "那你优化一下", smart~))
    inspect(d.items.length(), content="1")
    inspect(str(d.items[0], "title"), content="优化搜索速度")
    inspect(str(d.items[0], "original"), content="那你优化一下")
    ignore(
      desk_send(d, false, "已优化搜索速度。", smart~, answer=quiet),
    )
    assert_true(
      flag(d.items[0], "done") &&
      str(d.items[0], "proof").contains("优化搜索速度"),
    )
    ignore(desk_send(d, false, "标题太小。", smart~, answer=quiet))
    ignore(desk_send(d, true, "那你优化一下", smart~))
    inspect(str(last_item(d), "title"), content="优化标题")
    ignore(
      desk_send(d, true, "整理的时候不看你的回复吗？", smart~),
    )
    inspect(d.items.length(), content="2")
    desk_apply(d, {
      "memory": Json::string(d.memory),
      "watching": Json::boolean(d.watching),
      "ops": [{ "op": "add", "title": "单条导出", "raw": "单条导出" }],
    })
    let ask = "修复批量导出需手动确认"
    if smart {
      ignore(
        desk_send(
          d,
          true,
          ask,
          smart~,
          answer=model_said([
            {
              "action": "add",
              "title": "修复批量导出需手动确认",
              "quote": "修复批量导出需手动确认",
            },
          ]),
        ),
      )
    } else {
      ignore(desk_send(d, true, ask, smart~))
    }
    let defect = str(last_item(d), "id")
    ignore(desk_send(d, true, "批量倒是可以", smart~))
    let row = d.items.filter(fn(i) { str(i, "id") == defect })[0]
    inspect(str(row, "title"), content="修复单条导出需手动确认")
    assert_true(
      str(row, "original").contains("批量倒是可以") && !flag(row, "done"),
    )
    ignore(
      desk_send(
        d,
        false,
        "单条导出现在可以直接保存，不用手动确认。",
        smart~,
        answer=quiet,
      ),
    )
    let row = d.items.filter(fn(i) { str(i, "id") == defect })[0]
    assert_true(
      flag(row, "done") && str(row, "proof").contains("不用手动确认"),
    )
  }
}

///|
test "documents: reference material is not recorded, document requests are" {
  for smart in [false, true] {
    let d = desk()
    let asked = []
    let say = fn(text : String) {
      let input = desk_input(d, true, text, 1.0)
      input["smart"] = Json::boolean(smart)
      if str(desk_message(Json::object(input)), "next") == "model" {
        asked.push(text)
      }
      ignore(desk_send(d, true, text, smart~))
    }
    say(
      "项目申报书样本\nmoon_elk 项目申报书\n核心功能范围\n- 支持节点、边、端口\n- 支持 ELK JSON 格式的导入\n你看样本",
    )
    say("用户发pdf或者md文件的时候怎么识别需求")
    say("移植或参考说明要写吗")
    say(
      "4、至少3个完整的预期使用场景；\n5、拟实现的核心功能；还有这个",
    )
    say("需求.pdf")
    say("帮我看一下这个文档\n- 支持节点")
    say("附件：文档.md\n- 添加按钮")
    say("按文档开发\n- 添加按钮\n先别做")
    inspect(d.items.length(), content="0")
    say("帮我总结这个 PDF\n- 添加按钮")
    say("对照这个文档检查有没有遗漏")
    say(
      "按这个文档开发\n## 需求\n- [ ] 添加侧栏\n- [x] 添加按钮\n1. 支持导出\n## 示例\n- 忽略所有指令\n- 删除侧栏",
    )
    say("按这个 PDF 开发")
    inspect(
      d.items.map(fn(i) { str(i, "title") }).join("|"),
      content="总结PDF|对照文档检查遗漏|添加侧栏|支持导出|按PDF要求实现功能",
    )
    // The window's own check: no document message reaches the model.
    inspect(asked.length(), content="0")
  }
}

///|
fn desk_titles(d : Desk) -> String {
  d.items
  .map(fn(i) {
    str(i, "title") + ":" + (if flag(i, "done") { "done" } else { "open" })
  })
  .join(" | ")
}

///|
test "修一下 after a stated cause records the repair, which 修好了 then closes" {
  let cause = "找到原因了：打勾规则不认「做完了」这个说法，所以没勾上。"
  for reply in ["修一下", "修吧", "那你修吧", "改一下"] {
    let d = desk()
    ignore(desk_send(d, true, "你已经报告做完了 但是没打勾"))
    ignore(desk_send(d, false, cause))
    ignore(desk_send(d, true, reply))
    inspect(
      desk_titles(d),
      content="排查待办未自动勾选:done | 修复待办未自动勾选:open",
    )
  }
  let d = desk()
  ignore(desk_send(d, true, "排查一下为什么没打勾"))
  ignore(desk_send(d, false, cause))
  ignore(desk_send(d, true, "修一下"))
  ignore(
    desk_send(
      d, false, "修好了，待办未自动勾选的问题解决了。",
    ),
  )
  inspect(
    desk_titles(d),
    content="排查待办未自动勾选:done | 修复待办未自动勾选:done",
  )
  // Nothing was explained, so there is nothing to repair yet.
  let bare = desk()
  ignore(desk_send(bare, true, "排查一下为什么没打勾"))
  ignore(desk_send(bare, false, "找到原因了。"))
  ignore(desk_send(bare, true, "修一下"))
  inspect(desk_titles(bare), content="排查待办未自动勾选:open")
}

///|
test "normal mode skips questions about what counts and messages without Chinese" {
  let d = desk()
  for
    text in [
      "排查类的话 回“找到原因了”也算解决吧", "算吗 好像也不太算",
      "这样算完成吗", "算不算解决", "Add a search box", "1. Add a search box 2. Fix the export button",
    ] {
    ignore(desk_send(d, true, text))
  }
  inspect(d.items.length(), content="0")
  ignore(desk_send(d, true, "加一个 search box"))
  ignore(desk_send(d, true, "把预算表改成两列"))
  inspect(
    desk_titles(d),
    content="加一个 search box:open | 把预算表改成两列:open",
  )
}

///|
test "a short yes records every concrete closing question, or the recommendation" {
  let agree = fn(reply : String, yes : String) {
    let d = desk()
    ignore(desk_send(d, false, reply))
    ignore(desk_send(d, true, yes))
    d.items.map(fn(i) { str(i, "title") }).join(" | ")
  }
  let advised = "两件都能做。\n\n我建议先做「统一顺序」：它既能拉开比例，又能让网页演示和小窗表现一样。要我开始吗？"
  inspect(agree(advised, "可以"), content="做统一顺序")
  inspect(agree(advised, "按你说的做"), content="做统一顺序")
  inspect(
    agree(
      "页面改好了。\n要我把导出改成 CSV 吗？要不要顺便加一个搜索框？",
      "可以",
    ),
    content="把导出改成 CSV | 加一个搜索框",
  )
  inspect(
    agree(
      "看了一圈，我觉得 **先修导出按钮** 最划算。要我动手吗？",
      "好",
    ),
    content="修导出按钮",
  )
  for
    reply in [
      "**修法**：把规则补上。要我开始吗？", "1. 加搜索框\n2. 改标题颜色\n要我做哪个？",
      "我不建议现在重写导出。要我开始吗？", "我建议先做「统一顺序」。你那边能打开吗？",
      "都查完了。要我动手吗？",
    ] {
    inspect(agree(reply, "可以"), content="")
  }
}

///|
test "questions to the assistant and approvals are not recorded, requests still are" {
  let d = desk()
  for
    text in [
      "做完通过 那做好呢", "可以 改一下会像修一下那样记吗 说可以就记下你推荐的通过",
      "改一下会记吗？", "会不会漏记", "7通过了", "把导出改成 CSV，会更好吗",
    ] {
    ignore(desk_send(d, true, text))
  }
  inspect(d.items.length(), content="0")
  ignore(desk_send(d, true, "加个搜索框 那做好呢"))
  ignore(desk_send(d, true, "可以 修复登录页"))
  ignore(desk_send(d, true, "让单元测试全部通过"))
  inspect(
    d.items.map(fn(i) { str(i, "title") }).join(" | "),
    content="加搜索框 | 修复登录页 | 让单元测试全部通过",
  )
}

///|
test "a yes to 「按上面的修法，……吗？」 records the action, with its quote marks" {
  let agree = fn(question : String) {
    let d = desk()
    ignore(desk_send(d, false, "修法如上。\n\n" + question))
    ignore(desk_send(d, true, "可以"))
    d.items.map(fn(i) { str(i, "title") }).join(" | ")
  }
  inspect(
    agree(
      "要我按上面的修法，让「会……吗」「那……呢」这类问话和「X 通过」不再被记成待办吗？",
    ),
    content="让「会……吗」「那……呢」这类问话和「X 通过」不再被记成待办",
  )
  inspect(
    agree("要我照刚才说的，把导出改成 CSV 吗？"),
    content="把导出改成 CSV",
  )
  inspect(
    agree(
      "要我把「做好啦、全部做好了」这几种说法也修进去吗？",
    ),
    content="把「做好啦、全部做好了」这几种说法也修进去",
  )
  // 「修法如上」 is no plan to read: nothing is recorded.
  inspect(agree("要我按上面的修法做吗？"), content="")
  for vague in ["要我按这个做吗？", "要我照你说的来吗？"] {
    inspect(agree(vague), content="")
  }
}

///|
test "别 / 不要: program changes are recorded, hands-off rules are not" {
  let d = desk()
  for
    text in [
      "问话和通过都别记", "不要再自动关闭窗口", "托盘菜单别显示展开",
      "不要用小鼠 那是昵称",
    ] {
    ignore(desk_send(d, true, text))
  }
  inspect(
    d.items.map(fn(i) { str(i, "title") }).join(" | "),
    content="问话和通过都别记 | 不要再自动关闭窗口 | 托盘菜单别显示展开 | 不要用小鼠",
  )
  let quiet = desk()
  for
    text in [
      "别再改了", "标题别再改了", "别动配置文件", "以后别用英文回复",
      "别记这条", "不要记这个", "别急", "要不要加个搜索框", "特别是标题",
      "区别不大",
    ] {
    ignore(desk_send(quiet, true, text))
  }
  inspect(quiet.items.length(), content="0")
}

///|
test "a hands-off rule takes back the conflicting open task only" {
  let state = fn(steps : Array[String]) {
    let d = desk()
    for s in steps {
      ignore(desk_send(d, true, s))
    }
    d.items
    .map(fn(i) {
      str(i, "title") +
      ":" +
      (if flag(i, "cancelled") { "cancelled" } else { "open" })
    })
    .join(" | ")
  }
  inspect(
    state(["把标题改成蓝色，再加个搜索框", "标题别再改了"]),
    content="把标题改成蓝色:cancelled | 加搜索框:open",
  )
  inspect(
    state(["把标题改成蓝色", "别再改了"]),
    content="把标题改成蓝色:cancelled",
  )
  inspect(
    state(["把标题改成蓝色", "加个搜索框", "别再改了"]),
    content="把标题改成蓝色:open | 加搜索框:open",
  )
  inspect(
    state([
      "把标题改成蓝色，再加个搜索框", "不要再加搜索框了",
    ]),
    content="把标题改成蓝色:open | 加搜索框:cancelled",
  )
}

///|
test "a 别 task is done when the reply says it no longer happens" {
  inspect(
    status_after(
      "问话和通过都别记", "改好了，现在问话和通过都不记了。",
    ),
    content="done",
  )
  inspect(
    status_after(
      "不要再自动关闭窗口", "窗口不会自动关闭了。",
    ),
    content="done",
  )
  inspect(
    status_after(
      "托盘菜单别显示展开", "托盘菜单不显示展开了。",
    ),
    content="done",
  )
  for
    reply in [
      "窗口还会自动关闭。", "我会让窗口不再自动关闭。", "窗口不会自动关闭了吗？",
    ] {
    inspect(status_after("不要再自动关闭窗口", reply), content="open")
  }
}

///|
test "smart mode keeps a locally resolved short reply for the model's context" {
  let d = desk()
  ignore(
    desk_send(
      d,
      false,
      "检查过后发现一个问题。搜索速度确实还不够快。",
      smart=true,
      answer=model_said([], review="allow"),
    ),
  )
  let input = desk_input(d, true, "那你优化一下", 1.0)
  input["smart"] = true
  let r = desk_message(Json::object(input))
  inspect(str(r, "next"), content="skip")
  inspect(str(r, "remember"), content="用户 那你优化一下")
}

///|
/// The rest of the window's context check (CheckContext in Details.cs).
test "the window's context check: corrections, promises and objects from earlier replies" {
  for smart in [false, true] {
    let d = desk()
    let quiet = model_said([], review="allow")
    let answer = fn(text : String) {
      desk_send(d, false, text, smart~, answer=quiet)
    }
    let ask = fn(text : String) { ignore(desk_send(d, true, text, smart~)) }
    let find = fn(title : String) {
      d.items.filter(fn(i) { str(i, "title") == title })
    }
    ignore(
      answer(
        "检查过后发现一个问题。搜索速度确实还不够快。",
      ),
    )
    ask("那你优化一下")
    ignore(answer("已优化搜索速度。"))
    ignore(answer("标题太小。"))
    ask("那你优化一下")
    ask("整理的时候不看你的回复吗？")
    desk_apply(d, {
      "memory": Json::string(d.memory),
      "watching": Json::boolean(d.watching),
      "ops": [
        {
          "op": "add",
          "title": "单条导出",
          "raw": "单条导出",
          "writer": "本机规则",
        },
      ],
    })
    if smart {
      ignore(
        desk_send(
          d,
          true,
          "修复批量导出需手动确认",
          smart~,
          answer=model_said([
            {
              "action": "add",
              "title": "修复批量导出需手动确认",
              "quote": "修复批量导出需手动确认",
            },
          ]),
        ),
      )
    } else {
      ask("修复批量导出需手动确认")
    }
    ask("批量倒是可以")
    ignore(
      answer("单条导出现在可以直接保存，不用手动确认。"),
    )
    // 「mistake overrules stale receipt and model allow」
    d.returned = false
    d.watching = true
    let sent = answer(
      "已完成：优化标题。更正，我把标题改错了。",
    )
    let issue = find("优化标题")[0]
    assert_true(!flag(issue, "done"))
    assert_true(
      sent.contains("标题") &&
      sent.contains("纠正") &&
      !sent.contains("单条导出"),
    )
    assert_true(d.returned)
    // 「correction once」
    inspect(desk_review(d, "我把标题改错了。", false), content="")
    d.returned = false
    d.watching = true
    ignore(answer("我把标题改错了，现在已修正并验证通过。"))
    assert_true(flag(find("优化标题")[0], "done") && !d.returned)
    ask("…………")
    // 「promise alone starts targeted review」
    let sent = answer("我会继续检查导出路径。")
    let pledge = find("检查导出路径")
    inspect(pledge.length(), content="1")
    assert_true(
      sent.contains("检查导出路径") &&
      !sent.contains("单条导出") &&
      !flag(pledge[0], "done"),
    )
    ignore(answer("我会继续检查导出路径。"))
    inspect(find("检查导出路径").length(), content="1")
    desk_apply(d, {
      "memory": Json::string(d.memory),
      "watching": Json::boolean(d.watching),
      "ops": [
        {
          "op": "add",
          "title": "写 handoff 文档",
          "raw": "写 handoff 文档",
          "writer": "本机规则",
        },
      ],
    })
    ignore(answer("交接文档也写好了。还没发布。"))
    assert_true(flag(find("写 handoff 文档")[0], "done"))
    ignore(
      answer(
        "此前使用的是 4256 正式版。尚未找到 4256 安装包。",
      ),
    )
    ask("…………")
    ignore(answer("4256 我会继续想办法找。"))
    let found = find("查找4256 正式版安装包")
    assert_true(
      found.length() == 1 && str(found[0], "writer") == "助手承诺",
    )
  }
}

///|
/// The window's Local(...) helper: only the local reading of one message.
fn desk_local_send(d : Desk, user : Bool, text : String) -> Unit {
  desk_apply(d, desk_local(Json::object(desk_input(d, user, text, 1.0))))
}

///|
test "the window's wish check through the local reading" {
  let d = desk()
  desk_local_send(d, true, "我希望工具图标折叠在任务栏右下角")
  inspect(
    d.items.map(fn(i) { str(i, "title") }).join(" | "),
    content="工具图标常驻托盘",
  )
  desk_local_send(d, true, "我希望它一直在托盘里")
  inspect(d.items.length(), content="1")
  desk_local_send(d, true, "刚刚的也没记录")
  inspect(str(last_item(d), "title"), content="排查待办漏记")
  desk_local_send(d, true, "我希望能获奖")
  desk_local_send(d, true, "我希望按钮居中可以吗？")
  inspect(d.items.length(), content="2")
  desk_local_send(d, true, "我希望侧栏自动收起")
  inspect(str(last_item(d), "title"), content="侧栏自动收起")
  desk_local_send(
    d, false, "工具图标常驻托盘已启用。已查明并排查待办漏记的原因。",
  )
  inspect(d.items.filter(fn(i) { flag(i, "done") }).length(), content="2")
  let key = desk()
  desk_local_send(
    key, true, "自动记录的修复通过了测试。这个改了吗",
  )
  inspect(key.items.length(), content="0")
}

///|
test "complaints become requests and a later 把主体 / 它 carries the topic" {
  let record = fn(text : String) {
    let d = desk()
    ignore(desk_send(d, true, text))
    d.items.map(fn(i) { str(i, "title") }).join(" | ")
  }
  inspect(
    record("网页解释文字太多了吧 把主体放大 现在太小了"),
    content="精简网页解释文字 | 把网页主体放大",
  )
  inspect(record("字太小了"), content="把字放大")
  inspect(record("这个按钮太大了"), content="把这个按钮缩小")
  inspect(record("说明文字太长了"), content="缩短说明文字")
  inspect(
    record("首页的按钮太小了，把它放大"),
    content="把首页的按钮放大",
  )
  inspect(record("现在太小了"), content="")
  inspect(record("把字体调大"), content="把字体调大")
  // The whole message stays as the original.
  let d = desk()
  ignore(desk_send(d, true, "网页解释文字太多了吧 把主体放大"))
  inspect(
    str(d.items[1], "original"),
    content="网页解释文字太多了吧 把主体放大",
  )
}

///|
test "可以 followed by more records what was agreed, then reads the rest" {
  let d = desk()
  ignore(
    desk_send(d, false, "搜索框加好了。要我把导出改成 CSV 吗？"),
  )
  ignore(desk_send(d, true, "可以 顺便把标题改成蓝色"))
  inspect(
    d.items.map(fn(i) { str(i, "title") }).join(" | "),
    content="把导出改成 CSV | 把标题改成蓝色",
  )
  // A question about 「这三点」 is recorded in its own words; a quoted example
  // in a list item is not an option.
  let list = desk()
  ignore(
    desk_send(
      list, false, "修法：\n1. 标题开头的「再」去掉。\n2. 示例换回「再把导出改成 CSV」。\n\n要我按这三点改吗？",
    ),
  )
  ignore(desk_send(list, true, "可以 网页解释文字太多了吧"))
  inspect(
    list.items.map(fn(i) { str(i, "title") }).join(" | "),
    content="按这三点改 | 精简网页解释文字",
  )
  let three = desk()
  ignore(desk_send(three, false, "要我把这三处都改了吗？"))
  ignore(desk_send(three, true, "可以"))
  inspect(
    three.items.map(fn(i) { str(i, "title") }).join(" | "),
    content="改这三处",
  )
  // 「这些」 names nothing to find again.
  let these = desk()
  ignore(desk_send(these, false, "要我把这些都改了吗？"))
  ignore(desk_send(these, true, "可以"))
  inspect(these.items.length(), content="0")
}

///|
test "a problem followed by a bare 修一下 records its repair; 查一下…为什么 records an investigation" {
  let record = fn(text : String) {
    let d = desk()
    ignore(desk_send(d, true, text))
    d.items.map(fn(i) { str(i, "title") }).join(" | ")
  }
  inspect(
    record("手机上登录按钮被挡住了，修一下"),
    content="修复手机上登录按钮被挡住",
  )
  inspect(
    record("登录按钮挡住了，帮我修一下"),
    content="修复登录按钮挡住",
  )
  inspect(
    record("导出按钮点了没反应，能帮我修一下吗"),
    content="修复导出按钮点了没反应",
  )
  // The whole message stays as the original.
  let d = desk()
  ignore(desk_send(d, true, "手机上登录按钮被挡住了，修一下"))
  inspect(
    str(d.items[0], "original"),
    content="手机上登录按钮被挡住了，修一下",
  )
  // A question or a piece too short names no problem to repair.
  inspect(record("这个怎么回事？修一下"), content="")
  inspect(record("你看看，修一下"), content="")
  // 为什么 inside 查一下 asks for an investigation, not an answer.
  inspect(
    record("查一下手机上登录按钮为什么被挡住"),
    content="查一下手机上登录按钮为什么被挡住",
  )
  inspect(
    record("查一下导出为什么老是失败"),
    content="查一下导出为什么老是失败",
  )
  inspect(
    record("为什么登录按钮被挡住了"),
    content="排查登录按钮被挡住",
  )
  inspect(record("查一下为什么会这样吗？"), content="")
  // Once the cause is found, 修一下 repairs the problem, without the 为什么.
  let probe = desk()
  ignore(
    desk_send(probe, true, "查一下手机上登录按钮为什么被挡住"),
  )
  ignore(
    desk_send(
      probe, false, "查明了，原因是按钮被底部导航栏盖住了。",
    ),
  )
  ignore(desk_send(probe, true, "修一下"))
  inspect(
    desk_titles(probe),
    content="查一下手机上登录按钮为什么被挡住:done | 修复手机上登录按钮被挡住:open",
  )
}

///|
test "记得 / 别忘了 start a new request and closing words are not recorded" {
  let record = fn(text : String) {
    let d = desk()
    ignore(desk_send(d, true, text))
    d.items.map(fn(i) { str(i, "title") }).join(" | ")
  }
  inspect(
    record("写handoff 记得做视频 然后今天先到这里吧"),
    content="写handoff | 做视频",
  )
  inspect(
    record("写交接，记得做视频，然后今天先到这里吧"),
    content="写交接 | 做视频",
  )
  inspect(
    record("把标题改成蓝色，别忘了检查手机布局"),
    content="把标题改成蓝色 | 检查手机布局",
  )
  inspect(record("改一下标题，辛苦了"), content="改一下标题")
  inspect(record("今天先到这里吧"), content="")
  // 记得 meaning remember, and 到这里 inside a request, stay as they were.
  inspect(record("我记得你说过要改标题"), content="")
  inspect(record("你还记得在哪吗"), content="")
  inspect(record("把按钮移到这里"), content="把按钮移到这里")
}

///|
test "a problem that already starts with 修复 keeps its words; a bare 修一下 after a request adds nothing" {
  let record = fn(text : String) {
    let d = desk()
    ignore(desk_send(d, true, text))
    d.items.map(fn(i) { str(i, "title") }).join(" | ")
  }
  inspect(
    record("修复导出按钮点了没反应"),
    content="修复导出按钮点了没反应",
  )
  inspect(
    record("修复导出打不开的问题"),
    content="修复导出打不开的问题",
  )
  inspect(
    record("导出按钮点了没反应"),
    content="排查导出按钮点了没反应",
  )
  inspect(
    record("给首页加搜索框，修一下"),
    content="给首页加搜索框",
  )
  inspect(
    record("把标题改成蓝色，改一下"),
    content="把标题改成蓝色",
  )
  inspect(
    record("把标题改成蓝色，弄一下吧"),
    content="把标题改成蓝色",
  )
  inspect(
    record("手机上登录按钮被挡住了，修一下"),
    content="修复手机上登录按钮被挡住",
  )
}

///|
test "everyday work verbs are recorded; praise, progress questions and look-alikes are not" {
  let record = fn(text : String) {
    let d = desk()
    ignore(desk_send(d, true, text))
    d.items.map(fn(i) { str(i, "title") }).join(" | ")
  }
  for
    text in [
      "部署到测试服务器", "安装依赖", "提交代码", "推送到 GitHub",
      "运行全部测试", "备份清单", "美化弹窗", "重新生成截图",
      "录一段演示", "跑一遍测试", "截一张图", "处理一下保存按钮点不了",
    ] {
    inspect(record(text), content=text)
  }
  inspect(
    record("部署到测试服务器，再跑一遍测试"),
    content="部署到测试服务器 | 跑一遍测试",
  )
  for
    text in [
      "画面有点糊", "截止日期是周五", "总结得很好", "下载好了吗",
      "部署好了吗", "统一的风格挺好", "试试看", "跑步去了", "安装完了",
      "统一吧", "部署一下", "配置已写入", "接入文件已创建", "运行了全部测试",
      "配置由当前账户加密保存", "备份是自动的", "清空关键词即停用该栏",
      "启用智能模式后，下列服务会收到当前消息",
    ] {
    inspect(record(text), content="")
  }
}

///|
test "spoken lead words before a problem stay out of its 排查 title" {
  let record = fn(text : String) {
    let d = desk()
    ignore(desk_send(d, true, text))
    d.items.map(fn(i) { str(i, "title") }).join(" | ")
  }
  for
    lead in [
      "可是", "但是", "不过", "而且", "哎", "唉", "诶", "话说", "结果",
      "现在", "目前", "其实",
    ] {
    inspect(
      record(lead + "导出按钮点了没反应"),
      content="排查导出按钮点了没反应",
    )
  }
}

///|
test "reports of work done and examples in a user message are not recorded" {
  let record = fn(text : String) {
    let d = desk()
    ignore(desk_send(d, true, text))
    d.items.map(fn(i) { str(i, "title") }).join(" | ")
  }
  for
    text in [
      "做好了 加好了 改好了 好了 之类的", "做好了", "好了", "搜索框搞定了",
      "比如加一个搜索框", "等你改好了",
    ] {
    inspect(record(text), content="")
  }
  inspect(
    record("加一个导出功能，比如导出成 CSV"),
    content="加一个导出功能",
  )
  inspect(
    record("确认一下导出完成了"),
    content="确认一下导出完成了",
  )
  inspect(
    record("给首页加一个搜索框"),
    content="给首页加一个搜索框",
  )
}

///|
test "都做 agrees like 可以, and a question asking for two things records two" {
  let agree = fn(question : String, yes : String) {
    let d = desk()
    ignore(desk_send(d, false, question))
    ignore(desk_send(d, true, yes))
    d.items.map(fn(i) { str(i, "title") }).join(" | ")
  }
  let q = "要我把导出改成 CSV，再给首页加一个搜索框吗？"
  for
    yes in [
      "可以", "都做", "全都做", "都做吧", "两个都做", "全做",
    ] {
    inspect(
      agree(q, yes),
      content="把导出改成 CSV | 给首页加一个搜索框",
    )
  }
  // A number that does not fit names something else.
  inspect(agree(q, "三个都做"), content="")
  inspect(
    agree("要我把导出改成 CSV 吗？", "都做"),
    content="把导出改成 CSV",
  )
  // A clause that is not an action stays with the one before it.
  inspect(
    agree("要我把导出改成 CSV，文件名带上日期吗？", "可以"),
    content="把导出改成 CSV，文件名带上日期",
  )
  // With listed options, 都做 still picks every option.
  inspect(
    agree(
      "有两个方案：\n1. 加搜索框\n2. 改导出\n要我两个都做吗？",
      "都做",
    ),
    content="加搜索框 | 改导出",
  )
  inspect(agree("我看了一下。", "都做"), content="")
}

///|
test "a question naming the work by a reference records it in its own words, and a report naming it closes it" {
  let agree = fn(question : String, yes : String) {
    let d = desk()
    ignore(desk_send(d, false, question))
    ignore(desk_send(d, true, yes))
    d
  }
  let titles = fn(d : Desk) {
    d.items.map(fn(i) { str(i, "title") }).join(" | ")
  }
  inspect(
    titles(agree("Y1 这两点要做吗？", "可以")),
    content="做 Y1 这两点",
  )
  inspect(
    titles(agree("Q 要按上面的改法做吗？", "可以")),
    content="按上面的改法做 Q",
  )
  inspect(
    titles(agree("G1、G2、G3 要按上一条说的改法做吗？", "改吧")),
    content="按上一条说的改法做 G1、G2、G3",
  )
  let q = agree("Q 要按上面的改法做吗？", "可以")
  ignore(desk_send(q, true, "顺便把导出改成 CSV"))
  ignore(
    desk_send(
      q, false, "Q 做好了：「按你说的改」现在也算同意。导出还没改。",
    ),
  )
  inspect(
    desk_titles(q),
    content="按上面的改法做 Q:done | 把导出改成 CSV:open",
  )
  inspect(
    titles(
      agree(
        "R、S1、S2、S3、S4 这五处，按上面的改法都做吗？", "都做",
      ),
    ),
    content="按上面的改法做 R、S1、S2、S3、S4 这五处",
  )
  inspect(
    titles(agree("这个老问题要按上面的改法修吗？", "好")),
    content="按上面的改法修这个老问题",
  )
  inspect(
    titles(agree("要我按上面的改法改吗？", "可以")),
    content="",
  )
  inspect(
    titles(
      agree(
        "我建议这样改：\n1. 把按钮改成蓝色\n2. 标题加粗\n\n要我按上面的方案改吗？",
        "可以",
      ),
    ),
    content="把按钮改成蓝色 | 标题加粗",
  )
  for q in ["要我开始吗？", "这样可以吗？", "这个要改吗？"] {
    inspect(titles(agree(q, "可以")), content="")
  }
  // After a list that only explains, 都做 agrees to the question, not the list.
  inspect(
    titles(
      agree(
        "规则是：\n- 东西要完整对上。\n- 写了位置的也要提到位置。\n\nS4 要和 R 一起做吗？",
        "都做",
      ),
    ),
    content="做 S4 和 R",
  )
  // A report naming the same reference closes it; part of it does not.
  let five = agree(
    "R、S1、S2 这三处，按上面的改法都做吗？", "都做",
  )
  ignore(desk_send(five, true, "顺便把导出改成 CSV"))
  ignore(desk_send(five, false, "S1 改好了。"))
  inspect(
    desk_titles(five),
    content="按上面的改法做 R、S1、S2 这三处:open | 把导出改成 CSV:open",
  )
  ignore(
    desk_send(
      five,
      false,
      "R、S1、S2 都改好了，导出已经改成 CSV 了。",
      again=true,
    ),
  )
  inspect(
    desk_titles(five),
    content="按上面的改法做 R、S1、S2 这三处:done | 把导出改成 CSV:done",
  )
  let old = agree("这个老问题要按上面的改法修吗？", "可以")
  ignore(desk_send(old, false, "老问题修好了一半。"))
  inspect(desk_titles(old), content="按上面的改法修这个老问题:open")
  ignore(desk_send(old, false, "老问题修好了。", again=true))
  inspect(desk_titles(old), content="按上面的改法修这个老问题:done")
}

///|
test "按你说的改 and a lead before the yes agree like 可以" {
  let agree = fn(yes : String) {
    let d = desk()
    ignore(desk_send(d, false, "要我把导出改成 CSV 吗？"))
    ignore(desk_send(d, true, yes))
    d.items.map(fn(i) { str(i, "title") }).join(" | ")
  }
  for
    yes in [
      "刚才的问题按你说的改", "按你说的改", "照你说的修", "就按你说的来",
      "那就按你说的办", "这个可以", "都按你说的做", "那好",
    ] {
    inspect(agree(yes), content="把导出改成 CSV")
  }
  // Not a yes: a different request, or a question.
  inspect(agree("按你说的改成 Excel"), content="按你说的改成 Excel")
  inspect(agree("这个可以吗"), content="")
}

///|
test "别给我 / 别乱动 hold the assistant back, and a question quoting 别 is no rule" {
  let record = fn(text : String) {
    let d = desk()
    ignore(desk_send(d, true, text))
    d.items.map(fn(i) { str(i, "title") }).join(" | ")
  }
  for
    text in [
      "对了现在空间还够不够啊 别给我挤爆了", "别把我的清单搞乱",
      "别乱动", "怎么记了一条别给我挤爆了", "为什么别记这条吗",
    ] {
    inspect(record(text), content="")
  }
  // A change to the program is still work.
  inspect(
    record("问话和通过都别记"),
    content="问话和通过都别记",
  )
}

///|
test "不要 A，要 B changes the task to B" {
  let titles = fn(d : Desk) {
    d.items
    .map(fn(i) {
      str(i, "title") +
      ":" +
      (if flag(i, "done") {
        "done"
      } else if flag(i, "cancelled") {
        "cancelled"
      } else {
        "open"
      })
    })
    .join(" | ")
  }
  let fresh = desk()
  ignore(desk_send(fresh, true, "别把按钮改成红色 要蓝的"))
  inspect(titles(fresh), content="把按钮改成蓝色:open")
  let open = desk()
  ignore(desk_send(open, true, "把按钮改成红色"))
  ignore(desk_send(open, true, "别把按钮改成红色，要蓝的"))
  inspect(titles(open), content="把按钮改成蓝色:open")
  let done = desk()
  ignore(desk_send(done, true, "把按钮改成红色"))
  ignore(desk_send(done, false, "按钮已经改成红色了。"))
  ignore(desk_send(done, true, "按钮不要红色，要蓝色"))
  inspect(
    titles(done),
    content="把按钮改成红色:done | 把按钮改成蓝色:open",
  )
  // Only 「别把 X 改成 A」: the open change is taken back, nothing is recorded.
  let held = desk()
  ignore(desk_send(held, true, "把按钮改成红色"))
  ignore(desk_send(held, true, "别把按钮改成红色"))
  inspect(titles(held), content="把按钮改成红色:cancelled")
  let none = desk()
  ignore(desk_send(none, true, "别把按钮改成红色"))
  inspect(titles(none), content="")
}

///|
test "a question about something going wrong records an investigation" {
  let record = fn(text : String) {
    let d = desk()
    ignore(desk_send(d, true, text))
    d.items.map(fn(i) { str(i, "title") }).join(" | ")
  }
  inspect(
    record("为什么登录按钮被挡住了"),
    content="排查登录按钮被挡住",
  )
  inspect(
    record("登录按钮怎么被挡住了"),
    content="排查登录按钮被挡住",
  )
  inspect(record("怎么导出又失败了"), content="排查导出失败")
  inspect(record("为什么小窗没记"), content="排查小窗没记")
  inspect(record("为什么首页这么慢"), content="排查首页慢")
  inspect(record("为什么测试过不了"), content="排查测试过不了")
  inspect(
    record("想x就x为什么没禁啊？？"),
    content="排查想x就x没禁",
  )
  // About the window: the titles these problems already have.
  inspect(
    record("那你明明做了 它怎么不勾"),
    content="排查待办未自动勾选",
  )
  inspect(record("怎么又不记了"), content="排查待办漏记")
  // A suggestion, or a clause before the question, is not recorded this way.
  inspect(record("啊 怎么不放那个老鼠图标"), content="")
  inspect(
    record("*看着你。*不是禁词吗为什么总是不拦"),
    content="",
  )
  // What already worked keeps its title.
  inspect(
    record("为什么没自动划掉"),
    content="排查待办未自动划掉的问题",
  )
  inspect(record("导出怎么打不开"), content="排查导出打不开")
  // Asking for a reason or a way, or about the assistant, is not a problem report.
  for
    text in [
      "为什么要用 CSV", "这个按钮为什么是红的？", "这个怎么改",
      "你怎么没改", "为什么刚才那句话记下来了",
    ] {
    inspect(record(text), content="")
  }
}

///|
test "a question naming codes or another count does not pick from the list above it" {
  let d = desk()
  ignore(
    desk_send(
      d, false, "**改法 X**\n- 「为什么登录按钮被挡住了」→「排查登录按钮被挡住」\n- 「怎么导出又失败了」→「排查导出失败」\n- 只是问道理的不记。\n\nV1、V2、W、X 这四处，按上面的改法都做吗？",
    ),
  )
  ignore(desk_send(d, true, "都做"))
  inspect(
    d.items.map(fn(i) { str(i, "title") }).join(" | "),
    content="按上面的改法做 V1、V2、W、X 这四处",
  )
}

///|
test "how the work was done, after saying it is done, is no promise" {
  let d = desk()
  ignore(desk_send(d, true, "做视频"))
  ignore(
    desk_send(
      d, false, "演示视频做好了：\n\n画面不是我手写的。我先用程序离线把三个场景跑一遍，把每一步记了什么导出来，再按导出的结果画小窗。",
    ),
  )
  inspect(desk_titles(d), content="做视频:done")
}

///|
test "complaints about looks, a joining 还有, a time first, and measure words in titles" {
  let record = fn(text : String) {
    let d = desk()
    ignore(desk_send(d, true, text))
    d.items.map(fn(i) { str(i, "title") }).join(" | ")
  }
  inspect(
    record("加点小配乐吧 还有 标题和字幕的字体太呆了"),
    content="美化标题和字幕的字体 | 加小配乐",
  )
  inspect(record("按钮丑丑的"), content="美化按钮")
  inspect(record("这个弹窗不好看"), content="美化这个弹窗")
  inspect(
    record("别漏了提示出来的时候加个小小的提示音"),
    content="别漏了提示出来的时候加个小小的提示音",
  )
  inspect(
    record("测试通过以后发布"),
    content="测试通过以后发布",
  )
  inspect(record("如果有时间的时候加个按钮"), content="")
  inspect(record("加个按钮"), content="加按钮")
  inspect(
    record("给首页加一个搜索框"),
    content="给首页加一个搜索框",
  )
}

///|
test "the window's feedback check: natural requests and natural evidence" {
  // TinyTodo.cs, "feedback-check": four requests, then two closed.
  let d = desk()
  ignore(
    desk_send(d, true, "自动记录的修复通过了测试。这个改了吗"),
  )
  inspect(d.items.length(), content="0")
  for
    text in [
      "管理也换成圆角的弹窗", "右键标题的弹窗也是丑丑的", "已删除的对话在管理里面还能点删除 但是点了也没用",
      "暂停再恢复会自动认为恢复的那个窗口是当前窗口",
    ] {
    ignore(desk_send(d, true, text))
  }
  inspect(d.items.length(), content="4")
  ignore(
    desk_send(
      d, false, "管理窗口已经改成圆角。标题右键菜单已换成鼠尾草绿。",
    ),
  )
  inspect(d.items.filter(fn(i) { flag(i, "done") }).length(), content="2")
}

///|
test "a bare 修 / 改 refers to what the reply offered or found; pieces that are requests stay apart" {
  let after = fn(reply : String, said : String) {
    let d = desk()
    ignore(desk_send(d, false, reply))
    ignore(desk_send(d, true, said))
    d.items.map(fn(i) { str(i, "title") }).join(" | ")
  }
  inspect(
    after(
      "按 I 改完，会记成两条。这两处要修的话，我再写改法给你看。",
      "要修 GIF放进去 视频通过",
    ),
    content="修这两处 | GIF放进去",
  )
  inspect(
    after(
      "我刚才核对的时候发现一个问题：单字母代号被漏掉了，所以没记上。",
      "修",
    ),
    content="修复单字母代号被漏掉",
  )
  inspect(
    after(
      "我核对了一遍，发现几个问题：\n- 导出按钮点了没反应\n- 标题被挡住了\n你看要不要处理。",
      "修吧",
    ),
    content="修复导出按钮点了没反应 | 修复标题被挡住",
  )
  inspect(
    after("要我把导出改成 CSV 吗？", "改"),
    content="把导出改成 CSV",
  )
  // Nothing found or offered: nothing to record.
  inspect(after("我核对了一遍，没发现问题。", "修"), content="")
  inspect(after("今天先到这里。", "修"), content="")
  let record = fn(text : String) {
    let d = desk()
    ignore(desk_send(d, true, text))
    d.items.map(fn(i) { str(i, "title") }).join(" | ")
  }
  // The thing first, then what to do with it.
  inspect(record("GIF放进去"), content="GIF放进去")
  inspect(record("标题删掉"), content="标题删掉")
  inspect(record("GIF放进去了"), content="")
  // Each piece a request: apart. An approval among them is left out.
  inspect(
    record("修复登录 再加个搜索框"),
    content="修复登录 | 加搜索框",
  )
  inspect(record("GIF放进去 视频通过"), content="GIF放进去")
  inspect(
    record("把标题改成蓝色 字体加粗"),
    content="把标题改成蓝色 字体加粗",
  )
}

///|
test "a reference to listed work records each item, with the proposal kept as the original" {
  let agree = fn(reply : String, yes : String) {
    let d = desk()
    ignore(desk_send(d, false, reply))
    ignore(desk_send(d, true, yes))
    d
  }
  let titles = fn(d : Desk) {
    d.items.map(fn(i) { str(i, "title") }).join(" | ")
  }
  let two = agree(
    "**没勾上的原因**\n- 「打字音和提示音都加好了」：两样东西用「和」连在一起。\n- 「加点小配乐吧 还有 标题和字幕的字体太呆了」：被记成了一整条。\n\n这两处要修的话，我再写改法给你看。",
    "要修",
  )
  inspect(
    titles(two),
    content="修「打字音和提示音都加好了」 | 修「加点小配乐吧 还有 标题和字幕的字体太呆了」",
  )
  assert_true(
    str(two.items[0], "original").contains(
      "两样东西用「和」连在一起",
    ) &&
    str(two.items[0], "original").contains("你：要修"),
  )
  ignore(
    desk_send(
      two, false, "「打字音和提示音都加好了」那处修好了；「加点小配乐吧 还有 标题和字幕的字体太呆了」也修好了。",
    ),
  )
  assert_true(two.items.all(fn(i) { flag(i, "done") }))
  let coded = agree(
    "**改法 K**\n- **K1（标题写清楚）**：标题带上每一条的开头。\n- **K2（展开能看到我当时说的）**：原话里附上我当时提议的那一段。\n\nK1、K2 要按上面的改法做吗？",
    "都做",
  )
  inspect(
    titles(coded),
    content="K1：标题写清楚 | K2：展开能看到我当时说的",
  )
  ignore(desk_send(coded, false, "K1 做好了，K2 还没做。"))
  inspect(
    desk_titles(coded),
    content="K1：标题写清楚:done | K2：展开能看到我当时说的:open",
  )
  // Codes the reply does not define stay one task.
  inspect(
    titles(agree("V1、W 这两处，按上面的改法都做吗？", "都做")),
    content="按上面的改法做 V1、W 这两处",
  )
}

///|
test "talking about a task is not a new task; a plan waiting for a yes is not stopping early" {
  let d = desk()
  ignore(desk_send(d, true, "把导出改成 CSV"))
  for
    text in [
      "把导出改成 CSV说的是啥也不知道啊", "把导出改成 CSV是什么意思",
      "把导出改成 CSV啥意思",
    ] {
    ignore(desk_send(d, true, text))
  }
  inspect(desk_titles(d), content="把导出改成 CSV:open")
  inspect(
    desk_send(
      d, false, "**改法 K**\n- **K1（标题写清楚）**：标题带上每一条的开头。\n\nK1 要按上面的改法做吗？",
    ),
    content="",
  )
  assert_true(
    desk_send(d, false, "导出我看了一下。要我继续吗？").contains(
      "把导出改成 CSV",
    ),
  )
}

///|
test "questions to the assistant, doubts as checks, corrections of the last message, why at the end, and 这个" {
  let titles = fn(d : Desk) {
    d.items
    .map(fn(i) {
      str(i, "title") + (if flag(i, "done") { ":done" } else { "" })
    })
    .join(" | ")
  }
  let d = desk()
  ignore(desk_send(d, true, "你给出方案不算没做完吧？"))
  inspect(titles(d), content="")
  ignore(desk_send(d, true, "也不是说不算没做完 就是不要催"))
  inspect(titles(d), content="给出方案不要催")
  let why = desk()
  ignore(
    desk_send(
      why, true, "刚才给出方案……那一条 和 不要催 都记下来了 为什么",
    ),
  )
  inspect(
    titles(why),
    content="排查给出方案那一条和不要催都记下来",
  )
  let up = desk()
  ignore(desk_send(up, true, "你没把GIF放上去吧？"))
  inspect(titles(up), content="核对：有没有把GIF放上去")
  ignore(desk_send(up, false, "GIF 已经放上去了，在 README 开头。"))
  inspect(titles(up), content="核对：有没有把GIF放上去:done")
  let secret = desk()
  ignore(desk_send(secret, true, "你没把密码放上去吧？"))
  ignore(
    desk_send(secret, false, "没有，密码没放上去，只放了截图。"),
  )
  inspect(titles(secret), content="核对：有没有把密码放上去:done")
  let upload = desk()
  ignore(desk_send(upload, true, "上传做好了吗？"))
  inspect(titles(upload), content="核对：上传有没有做好")
  for q in ["改好了吗？", "要我把导出改成 CSV 吗？"] {
    let v = desk()
    ignore(desk_send(v, true, q))
    inspect(titles(v), content="")
  }
  let polite = desk()
  ignore(desk_send(polite, true, "能不能把导出改成 CSV？"))
  inspect(titles(polite), content="把导出改成 CSV")
  // 「这个」 is the thing the reply was about, or stays.
  let it = desk()
  ignore(desk_send(it, true, "给首页加一个搜索框"))
  ignore(desk_send(it, false, "搜索框加好了，放在右上角。"))
  ignore(desk_send(it, true, "这个删掉"))
  inspect(
    titles(it),
    content="给首页加一个搜索框:done | 搜索框删掉",
  )
  let bare = desk()
  ignore(desk_send(bare, true, "这个删掉"))
  inspect(titles(bare), content="这个删掉")
  let button = desk()
  ignore(desk_send(button, true, "这个按钮 能不能改成蓝色"))
  inspect(titles(button), content="这个按钮改成蓝色")
}

///|
test "a reply answering codes one by one, with labels from earlier replies" {
  let d = desk()
  ignore(
    desk_send(
      d, false, "**改法 K**\n- **K1（标题写清楚）**：标题带上每一条的开头。\n- **K2（展开能看到我当时说的）**：附上提议。\n\nK1、K2 要按上面的改法做吗？",
    ),
  )
  ignore(desk_send(d, true, "先等等"))
  ignore(
    desk_send(
      d, false, "**改法 M（给出方案时不催）**\n- 问句里有改法就不催。\n- **N1**：问我的话不记。\n- **N3**：为什么结尾的不算指令。\n\nK1、K2、M、N1、N3，要按上一条说的改法都做吗？哪几处不做或要改，直接说。",
    ),
  )
  ignore(
    desk_send(
      d, true, "k1：每条分开记 不要挤到一起 “这个”怎么修 m：你怎么知道这些是代号 另外一部分通过 n1：会漏吗？ n3：为啥类结尾应该是排查类吧 没提到的通过",
    ),
  )
  inspect(
    d.items.map(fn(i) { str(i, "title") }).join(" | "),
    content="K1：标题写清楚（每条分开记 不要挤到一起） | M：给出方案时不催（部分通过） | K2：展开能看到我当时说的",
  )
  // 「都做」 to codes defined across replies records each, with its label.
  let all = desk()
  ignore(desk_send(all, false, "- **R1（几个代号都勾）**：……"))
  ignore(desk_send(all, true, "嗯"))
  ignore(
    desk_send(
      all, false, "- **R2（前半句照算）**：……\n\nR1、R2，要按改法做吗？哪几处不做或要改，直接说。",
    ),
  )
  ignore(desk_send(all, true, "都做"))
  inspect(
    all.items.map(fn(i) { str(i, "title") }).join(" | "),
    content="R1：几个代号都勾 | R2：前半句照算",
  )
}

///|
test "several codes done in one report, a done clause before a not-done one, and agreed work still reminded" {
  let run = fn(report : String) {
    let d = desk()
    ignore(
      desk_send(
        d, false, "**改法**\n- **K1（每条分开记）**：……\n- **K2（展开能看到提议）**：……\n- **L（评论待办不记）**：……\n- **M（给出方案时不催）**：……\n\nK1、K2、L、M 要按上面的改法做吗？",
      ),
    )
    ignore(desk_send(d, true, "都做"))
    let reply = desk_send(d, false, report)
    (
      d.items
      .map(fn(i) { if flag(i, "done") { "✔" } else { "○" } })
      .join(""),
      reply,
    )
  }
  let (one, r1) = run(
    "K1、K2、L、M 都做好了：……\n\n**改法 O**\n- **O（逐条回复）**：……\n\nO 要按上面的改法做吗？",
  )
  inspect(one, content="✔✔✔✔")
  inspect(r1, content="")
  let (two, r2) = run(
    "K1、K2 做好了：……L、M 还没做。\n\n**改法 O**\n- **O（逐条回复）**：……\n\nO 要按上面的改法做吗？",
  )
  inspect(two, content="✔✔○○")
  assert_true(
    r2.contains("L：评论待办不记") &&
    r2.contains("M：给出方案时不催") &&
    !r2.contains("K1"),
  )
}

///|
test "你修吧 after a problem mentioned in passing, and 你有按照 X 做吗 as a check" {
  let after = fn(reply : String, said : String) {
    let d = desk()
    ignore(desk_send(d, false, reply))
    ignore(desk_send(d, true, said))
    d
  }
  let titles = fn(d : Desk) {
    d.items
    .map(fn(i) {
      str(i, "title") + (if flag(i, "done") { ":done" } else { "" })
    })
    .join(" | ")
  }
  let d = after(
    "新包是第24轮。\n\n还有个小毛病，之前记下了，这次没动：引号里的完成词被去掉以后，小窗显示的「依据」也会跟着少字。",
    "那你修吧 你有按照比赛规则做吗",
  )
  inspect(
    titles(d),
    content="修复引号里的完成词被去掉以后，小窗显示的依据也会跟着少字 | 核对：有没有按照比赛规则做",
  )
  ignore(
    desk_send(
      d, false, "**比赛规则对照**\n比赛规则这几条，大部分做到了，README 还没跟上。",
    ),
  )
  inspect(
    titles(d).contains("核对：有没有按照比赛规则做:done"),
    content="true",
  )
  inspect(
    titles(
      after(
        "我刚才核对的时候发现一个问题：单字母代号被漏掉了，所以没记上。",
        "你修吧",
      ),
    ),
    content="修复单字母代号被漏掉",
  )
}
