///|
/// Misjudgments seen while the window followed a real Claude Code session.

///|
fn status_after(title : String, reply : String) -> String {
  let r = advance({
    "role": "assistant",
    "text": Json::string(reply),
    "rows": [{ "id": "k", "title": Json::string(title), "follow": true }],
    "desktop": true,
  })
  str(array_field(r, "rows")[0], "status")
}

///|
test "已改用 X completes 改成 X, but a plan or a description does not" {
  inspect(
    status_after("改成短名字", "已改用短名字。"),
    content="done",
  )
  inspect(
    status_after("改成短名字", "分组标题已经改用了短名字。"),
    content="done",
  )
  inspect(
    status_after("把导出改成 CSV", "导出已经换成了 CSV。"),
    content="done",
  )
  inspect(
    status_after("改成短名字", "下一步改用短名字。"),
    content="open",
  )
  inspect(
    status_after(
      "改成短名字", "**改了什么**：浮窗分组标题里的来源改用短名字。",
    ),
    content="open",
  )
  inspect(
    status_after("改成短名字", "已改用长名字。"),
    content="open",
  )
}

///|
test "a finished action without an object is not a promise" {
  let plans = commitments(
    "小窗自检里关于托盘菜单的那项检查我也改了，现在检查的是菜单里只有「退出」这一项。",
    [],
    "",
  )
  inspect(plans.length(), content="0")
  let real = commitments(
    "标题我也改了。我会修复导出按钮。",
    [],
    "",
  )
  inspect(
    real.map(fn(p) { str(p, "title") }).join(","),
    content="修复导出按钮",
  )
}

///|
test "asking what something means is not a task, even when it quotes 改成" {
  let ask = desktop_capture({
    "text": "Claude 收工时只交最后一段话 → 改成读完整回复 这是啥？统一顺序又是啥",
    "words": [],
    "ignore": [],
  })
  inspect(array_field(ask, "rows").length(), content="0")
  for
    q in [
      "这个开关是干嘛的", "改成短名字是什么意思", "托盘那条指的是什么",
    ] {
    assert_true(plain_request(q, false) == "")
  }
  // A real request is still recorded.
  let keep = desktop_capture({
    "text": "把导出改成 CSV",
    "words": [],
    "ignore": [],
  })
  inspect(array_field(keep, "rows").length(), content="1")
}

///|
test "the exact title after 已完成： counts even if the title holds a question mark" {
  let title = "改成读完整回复 这是啥？统一顺序又是啥"
  inspect(
    status_after(title, "说明完了。\n\n已完成：" + title),
    content="done",
  )
  // Any other question-like completion stays unproven.
  inspect(
    status_after("改成鼠尾草绿", "已完成：改成鼠尾草绿？"),
    content="open",
  )
}

///|
test "a promise quoted as an example is not the assistant's own promise" {
  let quoted = commitments(
    "**没宾语的「改了」不再当成承诺**：「我也改了」不会再记成一条「改了」；「我会修复导出按钮」这种真承诺照样记。",
    [],
    "",
  )
  inspect(quoted.length(), content="0")
  let named = commitments("我会修复「导出」按钮。", [], "")
  inspect(named.length(), content="1")
}

///|
test "natural replies complete tasks without a 已完成 template" {
  inspect(
    status_after("给首页加一个搜索框", "搜索框已经加上了。"),
    content="done",
  )
  inspect(
    status_after(
      "给首页加一个搜索框", "已经加好了搜索框，放在右上角。",
    ),
    content="done",
  )
  inspect(
    status_after(
      "把标题改成蓝色", "做好了，标题已经是蓝色的了。",
    ),
    content="done",
  )
  inspect(
    status_after("把按钮改成圆角", "按钮现在是圆角了。"),
    content="done",
  )
  // Plans, other objects and other subjects stay open.
  inspect(
    status_after("给首页加一个搜索框", "准备加上搜索框。"),
    content="open",
  )
  inspect(
    status_after("给首页加一个搜索框", "筛选已经加上了。"),
    content="open",
  )
  inspect(
    status_after("把标题改成蓝色", "背景已经是蓝色的了。"),
    content="open",
  )
  inspect(
    status_after("把标题改成蓝色", "标题还不是蓝色。"),
    content="open",
  )
}

///|
test "everyday ways of saying done complete a named task" {
  for
    reply in [
      "统一顺序做完了。", "统一顺序全部做完了。", "「统一顺序」做完了。",
      "统一顺序弄好了。", "统一顺序弄完了。", "统一顺序搞定了。",
      "统一顺序处理完了。",
    ] {
    inspect(status_after("做统一顺序", reply), content="done")
  }
  for
    reply in [
      "搜索框加完了。", "搜索框写好了。", "搜索框写完了。",
      "搜索框搞定了。",
    ] {
    inspect(status_after("添加搜索框", reply), content="done")
  }
  inspect(status_after("修改说明", "说明改完了。"), content="done")
  // The proof keeps the assistant's own words.
  let r = advance({
    "role": "assistant",
    "text": "统一顺序搞定了。",
    "rows": [{ "id": "k", "title": "做统一顺序", "follow": true }],
    "desktop": true,
  })
  inspect(
    str(array_field(r, "rows")[0], "proof"),
    content="统一顺序搞定了",
  )
}

///|
test "not done, unsure, asked, or naming nothing stays open" {
  for
    reply in [
      "统一顺序还没做完。", "统一顺序做完了吗？", "统一顺序也许做完了。",
      "统一顺序没做完。",
    ] {
    inspect(status_after("做统一顺序", reply), content="open")
  }
  // With two tasks open, 「全部做完了」 names neither.
  for reply in ["全部做完了。", "都搞定了。"] {
    let r = advance({
      "role": "assistant",
      "text": Json::string(reply),
      "rows": [
        { "id": "a", "title": "做统一顺序", "follow": true },
        { "id": "b", "title": "添加搜索框", "follow": true },
      ],
      "desktop": true,
    })
    inspect(
      array_field(r, "rows").map(fn(x) { str(x, "status") }).join(","),
      content="open,open",
    )
  }
  inspect(
    status_after("添加搜索框", "搜索框还没加完。"),
    content="open",
  )
}

///|
test "也 between the subject and the verb does not hide the second task" {
  let r = advance({
    "role": "assistant",
    "text": "搜索框加好了，标题也改成蓝色了。",
    "rows": [
      { "id": "a", "title": "添加搜索框", "follow": true },
      { "id": "b", "title": "标题改成蓝色", "follow": true },
    ],
    "desktop": true,
  })
  inspect(
    array_field(r, "rows").map(fn(x) { str(x, "status") }).join(","),
    content="done,done",
  )
  inspect(status_after("修改说明", "说明也改完了。"), content="done")
  inspect(
    status_after("标题改成蓝色", "标题也没改。"),
    content="open",
  )
}

///|
test "more ways of saying done: 啦, 全部做好了, 已做好, and 我把 X 做好了" {
  for
    reply in [
      "统一顺序做好啦。", "统一顺序已做好。", "统一顺序全部做好了。",
      "统一顺序都做好了。", "我把统一顺序做好了。", "我把统一顺序做完了。",
    ] {
    inspect(status_after("做统一顺序", reply), content="done")
  }
  for
    reply in [
      "我把标题改成蓝色了。", "标题改成蓝色了。", "已经把标题改成蓝色了。",
    ] {
    inspect(status_after("标题改成蓝色", reply), content="done")
  }
  for
    reply in [
      "统一顺序做好。", "我会把统一顺序做好。", "统一顺序做好了吗",
    ] {
    inspect(status_after("做统一顺序", reply), content="open")
  }
  for
    reply in [
      "我们要把标题改成蓝色了。", "标题改成红色了。", "标题还没改成蓝色。",
    ] {
    inspect(status_after("标题改成蓝色", reply), content="open")
  }
  inspect(
    status_after("添加搜索框", "搜索框加好了吗"),
    content="open",
  )
}

///|
test "a stated cause finishes an investigation, never a repair" {
  let found = [
    "找到原因了：打勾规则不认「做完了」这个说法。", "找到原因了。程序记下了这一条，但它不认「做完了」这个说法。",
    "没打勾是因为打勾规则不认这个说法。",
  ]
  for reply in found {
    inspect(status_after("排查待办未自动勾选", reply), content="done")
    inspect(status_after("修复没打勾的问题", reply), content="open")
  }
  for
    reply in [
      "找到原因了。", "找到原因了。我马上修。", "原因可能是打勾规则不认「做完了」。",
      "还没找到原因。",
    ] {
    inspect(status_after("排查待办未自动勾选", reply), content="open")
  }
  // Two open investigations and a reply naming neither: no guess.
  let r = advance({
    "role": "assistant",
    "text": "找到原因了：配置文件写错了一行。",
    "rows": [
      { "id": "a", "title": "排查待办未自动勾选", "follow": true },
      { "id": "b", "title": "排查导出失败", "follow": true },
    ],
    "desktop": true,
  })
  inspect(
    array_field(r, "rows").map(fn(x) { str(x, "status") }).join(","),
    content="open,open",
  )
}

///|
test "after a bare 修好了 the clause naming the task decides" {
  inspect(
    status_after(
      "修复待办未自动勾选", "修好了，待办未自动勾选的问题解决了。",
    ),
    content="done",
  )
  inspect(
    status_after("修复待办未自动勾选", "修好了。"),
    content="open",
  )
  inspect(
    status_after("修复待办未自动勾选", "修好了，你再试试。"),
    content="open",
  )
}

///|
test "a model's tick for an investigation needs the cause stated, as in normal mode" {
  let ticked = fn(title : String, reply : String) {
    let r = advance({
      "role": "assistant",
      "text": Json::string(reply),
      "rows": [{ "id": "a", "title": Json::string(title), "follow": true }],
      "desktop": true,
      "hints": [
        { "id": "a", "proof": Json::string(reply.trim(chars="。").to_owned()) },
      ],
    })
    str(array_field(r, "rows")[0], "status")
  }
  inspect(
    ticked("排查待办未自动勾选", "找到原因了。"),
    content="open",
  )
  inspect(
    ticked(
      "排查待办未自动勾选", "找到原因了：打勾规则不认「做完了」这个说法。",
    ),
    content="done",
  )
  inspect(
    ticked(
      "修复没打勾的问题", "找到原因了：规则不认做完了。",
    ),
    content="open",
  )
}

///|
test "the smart prompt carries today's rules" {
  for
    rule in [
      "问程序会怎样", "问话和通过都别记", "排查类要说出具体原因",
      "该现象已不再发生",
    ] {
    assert_true(default_guide.contains(rule))
  }
}

///|
test "a leading 再 / 另外 / 顺便 comes off a new title, 还原 keeps its 还" {
  let title = fn(t : String) {
    str(
      admit({ "title": Json::string(t), "raw": Json::string(t), "existing": [] }),
      "title",
    )
  }
  inspect(title("再把导出改成 CSV"), content="把导出改成 CSV")
  inspect(title("顺便加一个搜索框"), content="加一个搜索框")
  inspect(title("另外加一个导出按钮"), content="加一个导出按钮")
  inspect(title("再生成一次报告"), content="生成一次报告")
  inspect(title("还原设置"), content="还原设置")
}

///|
test "我先 / 我也 + action + 了 reports work done, not a promise" {
  let promised = fn(t : String) {
    commitments(t, [], "").map(fn(p) { str(p, "title") }).join(" | ")
  }
  inspect(
    promised(
      "我先核对了一遍标题的样式，现在的颜色是灰色。",
    ),
    content="",
  )
  inspect(promised("我也改了一下标题。"), content="")
  inspect(
    promised("我先看了一下代码，再改标题。"),
    content="改标题",
  )
  inspect(
    promised("我马上检查导出路径。"),
    content="检查导出路径",
  )
}

///|
test "我会把 X 改成 Y and 我马上把 X 加上 are promises" {
  let promised = fn(t : String) {
    commitments(t, [], "").map(fn(p) { str(p, "title") }).join(" | ")
  }
  inspect(
    promised("我会把标题改成蓝色。"),
    content="把标题改成蓝色",
  )
  inspect(
    promised("我马上把搜索框加上。"),
    content="把搜索框加上",
  )
  inspect(promised("我把标题改错了。"), content="")
  inspect(promised("如果需要，我会把导出改成 CSV。"), content="")
  inspect(promised("我会把标题改成蓝色吗？"), content="")
}

///|
test "把 X 放大 / 精简 X are done when the reply says X changed that way" {
  inspect(
    status_after("把网页主体放大", "网页主体放大了。"),
    content="done",
  )
  inspect(status_after("把字放大", "字已经调大了。"), content="done")
  inspect(
    status_after(
      "精简网页解释文字", "**网页**：\n- 解释文字去掉了，只剩标题。",
    ),
    content="done",
  )
  inspect(
    status_after(
      "精简网页解释文字", "解释文字去掉了，只剩标题。",
    ),
    content="open",
  )
  inspect(status_after("把字放大", "字还没放大。"), content="open")
  inspect(status_after("把字放大", "我会把字放大。"), content="open")
  inspect(
    status_after("把网页主体放大", "终端和小窗都放大了。"),
    content="open",
  )
}

///|
test "the task's verb with 好了 / 完了 / 成功了 after the whole thing finishes it" {
  inspect(
    status_after(
      "把页脚的年份改成 2026", "页脚年份改好了，现在显示 2026。",
    ),
    content="done",
  )
  inspect(
    status_after(
      "把页脚的年份改成 2026", "我把页脚的年份改完了。",
    ),
    content="done",
  )
  inspect(
    status_after("发布 v0.9.3", "v0.9.3 发布好了。"),
    content="done",
  )
  inspect(
    status_after("发布 v0.9.3", "v0.9.3 发布成功了。"),
    content="done",
  )
  let r = advance({
    "role": "assistant",
    "text": "页脚年份改好了，标题也改好了。",
    "rows": [
      { "id": "a", "title": "把页脚的年份改成 2026", "follow": true },
      { "id": "b", "title": "把标题改成蓝色", "follow": true },
    ],
    "desktop": true,
  })
  inspect(
    array_field(r, "rows").map(fn(x) { str(x, "status") }).join(","),
    content="done,done",
  )
  // Not finished, asked, planned, guessed, or about another thing.
  for
    reply in [
      "页脚年份还没改好。", "页脚年份改好了吗？", "页脚年份改好了就告诉你。",
      "等下页脚年份就改好了。", "页脚年份也许改好了。", "年份改好了。",
    ] {
    inspect(
      status_after("把页脚的年份改成 2026", reply),
      content="open",
    )
  }
  inspect(
    status_after("把标题改成蓝色", "副标题改好了。"),
    content="open",
  )
  inspect(
    status_after("发布 v0.9.3", "v0.9.3 没发布成功。"),
    content="open",
  )
}

///|
test "a check is done when the reply names it, says it was made and gives the result" {
  for
    reply in [
      "手机布局检查过了，没有问题。", "手机布局也看过了，没有错位。",
      "检查了一下手机布局，一切正常。",
    ] {
    inspect(status_after("检查一下手机布局", reply), content="done")
  }
  inspect(
    status_after(
      "测试一下导出功能", "导出功能测过了，一切正常。",
    ),
    content="done",
  )
  for
    reply in [
      "手机布局还没检查。", "手机布局检查过了，有一处错位。",
      "手机布局检查过了，但按钮有点挤。", "手机布局检查过了。",
      "手机布局应该没问题。", "我没有检查手机布局，没有问题的话再说。",
      "导出检查过了，没有问题。",
    ] {
    inspect(status_after("检查一下手机布局", reply), content="open")
  }
  // An investigation still needs its cause.
  inspect(
    status_after(
      "排查手机布局错位", "手机布局检查过了，没有问题。",
    ),
    content="open",
  )
}

///|
test "a repair is done when the reply says it was fixed and names the problem" {
  let title = "修复手机上登录按钮被挡住的问题"
  for
    reply in [
      "登录按钮被挡住的问题解决了，我给登录页加了底部留白。",
      "修好了：登录按钮被底部导航栏挡住了，现在加了留白。",
    ] {
    inspect(status_after(title, reply), content="done")
  }
  inspect(
    status_after(
      "修复导出按钮点了没反应的问题", "导出按钮点了没反应的问题修好了。",
    ),
    content="done",
  )
  for
    reply in [
      "登录按钮被挡住的问题还没解决。", "登录按钮被挡住的问题解决了吗？",
      "修好了一部分，登录按钮还是被挡住。", "修好了，现在手机上按钮能完整显示了。",
      "导出修好了。",
    ] {
    inspect(status_after(title, reply), content="open")
  }
  inspect(
    status_after(
      "修复导出按钮点了没反应的问题", "导出按钮点了没反应的问题还没修好。",
    ),
    content="open",
  )
}

///|
test "a bare 做好了 finishes the one task left, never one of two" {
  for
    reply in [
      "做好了。", "全部做完了。", "都搞定了。", "搞定了，你看看。",
    ] {
    inspect(status_after("做统一顺序", reply), content="done")
  }
  inspect(status_after("添加搜索框", "加好了。"), content="done")
  // The verb must fit, 好了 alone may mean "OK", and anything else said decides.
  for
    reply in [
      "改好了。", "好了。", "做好了。不过样式还没调。",
    ] {
    inspect(status_after("添加搜索框", reply), content="open")
  }
  // Checks need the result, investigations the cause, repairs the problem.
  inspect(
    status_after("检查一下手机布局", "做好了。"),
    content="open",
  )
  inspect(status_after("排查导出失败", "做好了。"), content="open")
  inspect(status_after("修复导出异常", "修好了。"), content="open")
}

///|
test "a described result finishes 给 P 加一个 O; X 做好了 finishes the task about X" {
  for
    reply in [
      "做好了。现在首页上方有一个搜索框。", "首页多了一个搜索框。",
      "做好了，现在首页有搜索框了。", "搜索框做好了。", "搜索框弄好了。",
      "搜索框搞定了。",
    ] {
    inspect(status_after("给首页加一个搜索框", reply), content="done")
  }
  inspect(
    status_after("把标题改成蓝色", "标题弄好了。"),
    content="done",
  )
  inspect(
    status_after("写说明文档", "说明文档搞定了。"),
    content="done",
  )
  for
    reply in [
      "现在设置页有一个搜索框。", "首页还没有搜索框。", "首页有搜索框吗？",
      "等下首页会有一个搜索框。", "首页可以有一个搜索框。",
      "按钮做好了。", "搜索框还没做好。",
    ] {
    inspect(status_after("给首页加一个搜索框", reply), content="open")
  }
  inspect(
    status_after("把标题改成蓝色", "副标题弄好了。"),
    content="open",
  )
  // Two tasks: the described one is done and the reminder names the other.
  let r = advance({
    "role": "assistant",
    "text": "做好了。现在首页上方有一个搜索框。",
    "rows": [
      { "id": "a", "title": "给首页加一个搜索框", "follow": true },
      { "id": "b", "title": "把导出改成 CSV", "follow": true },
    ],
    "desktop": true,
  })
  inspect(
    array_field(r, "rows").map(fn(x) { str(x, "status") }).join(","),
    content="done,open",
  )
}

///|
test "a miss made good in the same sentence is done" {
  inspect(
    status_after(
      "把导出改成 CSV", "导出刚才漏了，现在已经改成 CSV 了。",
    ),
    content="done",
  )
  inspect(
    status_after(
      "给首页加一个搜索框", "搜索框刚才忘了加，现在已经加上了。",
    ),
    content="done",
  )
  for
    reply in [
      "导出刚才漏了。", "导出刚才漏了，现在还没改。", "导出刚才漏了，我现在去改成 CSV。",
    ] {
    inspect(status_after("把导出改成 CSV", reply), content="open")
  }
  inspect(
    status_after(
      "给首页加一个搜索框", "搜索框刚才忘了加，现在去加。",
    ),
    content="open",
  )
}

///|
test "an investigation is done when a why is answered or a cause is given with 因为" {
  let title = "排查待办漏记"
  for
    reply in [
      "**你那句「可以」为什么又没记**\n- 我问的是「Q 要按上面的改法做吗？」，代号「Q」只有一个字母。\n- 我做 P 的时候要求代号至少两个字，结果单字母的漏掉了。",
      "为什么没划掉？「排查」这类待办要说出原因才勾，程序只认几种说法。",
      "没记上是因为单字母代号被漏掉了。", "这条没记，是由于程序不认「按你说的改」。",
    ] {
    inspect(status_after(title, reply), content="done")
  }
  for
    reply in [
      "可能是因为单字母代号被漏掉了。", "为什么没记？我还在查。",
      "要不要我查查为什么？", "因为你说了可以，所以我先改了。",
      "为什么没记？下一步我会去看代码。",
    ] {
    inspect(status_after(title, reply), content="open")
  }
}

///|
test "X 做好了 finishes the one open task about what X is" {
  let statuses = fn(titles : Array[String], reply : String) {
    let r = advance({
      "role": "assistant",
      "text": Json::string(reply),
      "rows": Json::array(
        titles.mapi(fn(i, t) -> Json {
          {
            "id": Json::string("k" + i.to_string()),
            "title": Json::string(t),
            "follow": true,
          }
        }),
      ),
      "desktop": true,
    })
    array_field(r, "rows").map(fn(x) { str(x, "status") }).join(",")
  }
  inspect(
    statuses(
      ["做视频画面", "把导出改成 CSV"],
      "演示视频做好了：\n- 视频：out/demo.mp4",
    ),
    content="done,open",
  )
  // Two tasks name it: neither. Not done, or another thing (副标题): no.
  inspect(
    statuses(["做视频画面", "做视频封面"], "演示视频做好了。"),
    content="open,open",
  )
  inspect(
    statuses(["做视频画面"], "演示视频还没做好。"),
    content="open",
  )
  inspect(
    statuses(
      ["把标题改成蓝色", "把导出改成 CSV"],
      "副标题弄好了。",
    ),
    content="open,open",
  )
}

///|
test "A 和 B 都加好了 reports each; 美化 X and 加 X close by what changed" {
  let statuses = fn(titles : Array[String], reply : String) {
    let r = advance({
      "role": "assistant",
      "text": Json::string(reply),
      "rows": Json::array(
        titles.mapi(fn(i, t) -> Json {
          {
            "id": Json::string("k" + i.to_string()),
            "title": Json::string(t),
            "follow": true,
          }
        }),
      ),
      "desktop": true,
    })
    array_field(r, "rows").map(fn(x) { str(x, "status") }).join(",")
  }
  inspect(
    statuses(
      ["加打字音", "加小小的提示音"],
      "打字音和提示音都加好了，审片页已经更新。",
    ),
    content="done,done",
  )
  inspect(
    statuses(
      ["加打字音", "把导出改成 CSV"],
      "打字音和导出都还没做。",
    ),
    content="open,open",
  )
  inspect(
    statuses(
      ["美化标题和字幕的字体", "加小配乐"],
      "加了配乐：我自己合成的小曲。标题和字幕换成了得意黑。",
    ),
    content="done,done",
  )
  inspect(
    statuses(
      ["别漏了提示出来的时候加个小小的提示音"],
      "提示音也加好了。",
    ),
    content="done",
  )
  // Two tasks ending the same way: neither. Not done: no.
  inspect(
    statuses(["加红按钮", "加蓝按钮"], "加了按钮。"),
    content="open,open",
  )
  inspect(statuses(["美化按钮"], "按钮还没换。"), content="open")
  // 和 inside one item of a 、 list stays there, and parts are read strictly.
  inspect(
    statuses(
      ["把标题挤到只剩一个字了", "写交接"],
      "- 旧审核那几招、来源显示「未知」、右键改来源和标题、重开后继续跟进，都做好了；",
    ),
    content="open,open",
  )
}

///|
test "done words inside quotes are someone's words, not a report" {
  inspect(
    status_after(
      "修，GIF放进去", "按 I 改完，「要修 GIF放进去 视频通过」会记成两条：「修这两处」「GIF放进去」，「视频通过」不记。",
    ),
    content="open",
  )
  // A quote that is exactly the task's title names it.
  inspect(
    status_after(
      "让测试全部通过", "「让测试全部通过」做好了。",
    ),
    content="done",
  )
  inspect(
    status_after(
      "把导出改成 CSV", "「把导出改成 CSV」已经做好了。",
    ),
    content="done",
  )
}

///|
test "the proof shows the assistant's words in full, quoted done words included" {
  let r = advance({
    "role": "assistant",
    "text": "「改成短名字」为什么没打勾：那条写着「已完成：改成短名字」的回复，小窗是认得的。原因是连接程序拿到的是旧内容。",
    "rows": [
      { "id": "k", "title": "排查待办未自动勾选", "follow": true },
    ],
    "desktop": true,
  })
  let row = array_field(r, "rows")[0]
  inspect(str(row, "status"), content="done")
  assert_true(str(row, "proof").contains("「已完成：改成短名字」"))
}

///|
test "「改完我会……」 before a question asking to go ahead is not a promise" {
  let promised = fn(t : String) {
    commitments(t, [], "").map(fn(p) { str(p, "title") }).join(" | ")
  }
  let reply =
    #|接下来是改仓库。还是之前那几项，都还没动：
    #|
    #|- **M2**：编译器版本证据。
    #|- **R1**：README 简化。
    #|
    #|改完我会先跑测试，再把新 README 发给你看。你看过说可以，我再推送、发布。
    #|
    #|要不要我按 M2、R1 改 mousecheck 仓库，跑完测试把新 README 给你看？O1、R2 做不做，也告诉我。
  inspect(promised(reply), content="")
  inspect(
    promised(
      "修好后我会检查导出路径。\n\n要我顺便改颜色吗？",
    ),
    content="",
  )
  // No question: still a promise. 「改完了」 is work done; 我会 alone stays.
  inspect(
    promised("改完我会再检查导出路径。"),
    content="检查导出路径",
  )
  inspect(
    promised(
      "改完了我会再检查导出路径。\n\n要我顺便改颜色吗？",
    ),
    content="检查导出路径",
  )
  inspect(
    promised("我会修复导出按钮。\n\n要不要顺便改颜色？"),
    content="修复导出按钮",
  )
  inspect(
    promised("然后我会修复导出按钮。\n\n要不要顺便改颜色？"),
    content="修复导出按钮",
  )
}
