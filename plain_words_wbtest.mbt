///|
/// Plain words read by the local rules (rounds B and T): words that contain
/// 别 / 不要, the place or model first, lasting rules, polite tails, codes
/// inside a line, promises about listed work, corrections, files not to be
/// touched and 「不要出现 X」.

///|
fn pw_say(d : Desk, user : Bool, text : String) -> Unit {
  ignore(desk_send(d, user, text))
}

///|
fn shown(d : Desk) -> String {
  d.items
  .map(fn(i) { (if flag(i, "done") { "✔" } else { "○" }) + str(i, "title") })
  .join(" | ")
}

///|
fn talk(steps : Array[(Bool, String)]) -> String {
  let d = desk()
  for s in steps {
    pw_say(d, s.0, s.1)
  }
  shown(d)
}

///|
test "words that contain 别 or 不要, and place-first requests, give one task each" {
  let wrong : Array[String] = []
  for t in plain_one {
    let d = desk()
    pw_say(d, true, t)
    if d.items.length() != 1 {
      wrong.push(t + " → " + titles_of(d).join(" | "))
    }
  }
  inspect(wrong.join("\n"), content="")
}

///|
test "remarks with the same characters give no task" {
  let wrong : Array[String] = []
  for t in plain_none {
    let d = desk()
    pw_say(d, true, t)
    if d.items.length() > 0 {
      wrong.push(t + " → " + titles_of(d).join(" | "))
    }
  }
  inspect(wrong.join("\n"), content="")
}

///|
test "replies with those words tick only when they report the work done" {
  let wrong : Array[String] = []
  for p in plain_pairs {
    let (ask, reply, want) = p
    let d = desk()
    pw_say(d, true, ask)
    pw_say(d, false, reply)
    if (done_count(d) == 1 && d.items.length() == 1) != want {
      wrong.push(ask + " / " + reply + " → " + shown(d))
    }
  }
  inspect(wrong.join("\n"), content="")
}

///|
test "a lasting rule for the assistant is no task; a page that must not show something is" {
  inspect(
    talk([(true, "不准试图看我电脑里的任何东西和我的信息")]),
    content="",
  )
  inspect(
    talk([
      (
        true, "告诉我脚本的完整路径。只告诉我路径，不要执行、测试或修改任何东西。",
      ),
    ]),
    content="",
  )
  inspect(
    talk([(true, "以后不要改 README 把首页改成蓝色")]),
    content=(
      #|○把首页改成蓝色
    ),
  )
  inspect(
    talk([
      (true, "这个按钮怎么还是红的 不要出现任何红色按钮"),
    ]),
    content=(
      #|○不要出现任何红色按钮
    ),
  )
  inspect(
    talk([(true, "以后不要自动关闭窗口")]),
    content=(
      #|○以后不要自动关闭窗口
    ),
  )
}

///|
test "不要出现 X is ticked when the reply names X and says it is gone" {
  let out : Array[String] = []
  for
    reply in [
      "好的，现在网页里没有红色按钮了。", "记住了，以后网页里不会再出现红色按钮。",
      "我检查了一遍，网页上已经没有任何红色按钮。", "好的。",
      "还有两个红色按钮没改。",
    ] {
    out.push(
      reply +
      " " +
      talk([
        (true, "我的网页不要出现任何红色按钮"),
        (false, reply),
      ]),
    )
  }
  inspect(
    out.join("\n"),
    content=(
      #|好的，现在网页里没有红色按钮了。 ✔我的网页不要出现任何红色按钮
      #|记住了，以后网页里不会再出现红色按钮。 ✔我的网页不要出现任何红色按钮
      #|我检查了一遍，网页上已经没有任何红色按钮。 ✔我的网页不要出现任何红色按钮
      #|好的。 ○我的网页不要出现任何红色按钮
      #|还有两个红色按钮没改。 ○我的网页不要出现任何红色按钮
    ),
  )
}

///|
test "a polite tail gives the action in the title" {
  inspect(
    talk([
      (true, "我想要一座优雅的雪景庄园你能帮我做一个吗"),
    ]),
    content=(
      #|○做一座优雅的雪景庄园
    ),
  )
  inspect(
    talk([(true, "我想要一个导出按钮，你能帮我加一个吗")]),
    content=(
      #|○加一个导出按钮
    ),
  )
  inspect(
    talk([(true, "我想做一个记账小程序 你可以帮我写一个吗")]),
    content=(
      #|○做一个记账小程序
    ),
  )
}

///|
test "a code defined inside a line is known" {
  let text = "- **M 的代号怎么认**：只有我写了说明的，才算方案代号。现在 K1 记条目已经是这样做的。**M2**：判断「在等你批方案、不催」时，也用同样的办法认代号。"
  inspect(
    code_definitions(text).map(fn(x) { x.0 + "=" + x.1 }).join(" | "),
    content=(
      #|M=只有我写了说明的 | M2=判断「在等你批方案、不催」时
    ),
  )
}

///|
test "a promise about work already listed adds nothing" {
  inspect(
    talk([
      (true, "修复首页的五处排版问题"),
      (false, "我先查一下原因，查完接着改上面的几处。"),
      (false, "接下来我会改这几处。"),
      (false, "接下来我会把上面的按钮改成蓝色。"),
    ]),
    content=(
      #|○修复首页的五处排版问题 | ○查一下原因 | ○把上面的按钮改成蓝色
    ),
  )
}

///|
test "a correction after the reply in between, and the same correction again" {
  inspect(
    talk([
      (true, "你给出方案不算没做完吧？"),
      (false, "不算。"),
      (true, "也不是说不算没做完 就是不要催"),
      (true, "也不是说不算没做完 就是不要催"),
    ]),
    content=(
      #|○给出方案不要催
    ),
  )
}

///|
test "不要改那个文件 after the assistant changed it is undone" {
  inspect(
    talk([
      (true, "把 a.txt 里的错别字改掉"),
      (false, "我已经把 a.txt 里的错别字改掉了。"),
      (true, "你在干什么 不要改那个文件"),
      (false, "好的，a.txt 已经改回来了。"),
    ]),
    content=(
      #|✔把 a.txt 里的错别字改掉 | ✔撤回对 a.txt 的修改
    ),
  )
  inspect(
    talk([
      (true, "把 a.txt 里的错别字改掉"),
      (false, "我已经把 a.txt 里的错别字改掉了。"),
      (true, "不要改 a.txt"),
    ]),
    content=(
      #|✔把 a.txt 里的错别字改掉 | ○撤回对 a.txt 的修改
    ),
  )
  inspect(
    talk([
      (true, "清理一下旧图片"),
      (false, "我删掉了 old.png 和 logo-old.png。"),
      (true, "别删 old.png"),
      (false, "old.png 已经恢复了。"),
    ]),
    content=(
      #|○清理一下旧图片 | ✔恢复 old.png
    ),
  )
}

///|
test "不要改 said while handing a file over records nothing until it is changed" {
  inspect(
    talk([
      (true, "这是 b.txt 你看看 不要改这个文件"),
      (false, "好的，我先看一下 b.txt，不会改它。"),
    ]),
    content="",
  )
  inspect(
    talk([
      (true, "这是 b.txt 你看看"),
      (false, "好的，我先看一下。"),
      (true, "不要改那个文件"),
      (false, "好的。"),
    ]),
    content="",
  )
  inspect(
    talk([
      (true, "这是 config.json 不要改它"),
      (false, "好的。"),
      (true, "把端口换成 8080"),
      (false, "我把 config.json 里的端口改成了 8080。"),
    ]),
    content=(
      #|✔把端口换成 8080 | ○撤回对 config.json 的修改
    ),
  )
}

///|
test "我说的是 X names what the last message pointed at" {
  inspect(
    talk([
      (true, "把 a.txt 里的错别字改掉"),
      (false, "我已经把 a.txt 里的错别字改掉了。"),
      (true, "这是 b.txt 你看看"),
      (false, "好的，我先看一下 b.txt。"),
      (true, "不要改那个文件"),
      (false, "好的，我不会改 b.txt。"),
      (true, "我说的是文件a"),
      (false, "明白，a.txt 已经恢复原样了。"),
    ]),
    content=(
      #|✔把 a.txt 里的错别字改掉 | ✔撤回对 a.txt 的修改
    ),
  )
  inspect(
    talk([
      (true, "把那个按钮改成蓝色"),
      (true, "我说的是登录按钮"),
    ]),
    content=(
      #|○把登录按钮改成蓝色
    ),
  )
}

///|
let plain_one : Array[String] = [
  "把 a.txt 里的错别字改掉", "参考别人的写法改一下首页", "把别的页面也改成蓝色",
  "给按钮加一个别名", "把性别选项改成下拉框", "把级别显示在标题旁边",
  "把不同的按钮改成一样的颜色", "修复不久前加的那个按钮",
  "把不少地方的字改大一点", "加一个差不多的按钮", "把对不起那句话删掉",
  "把没收到的消息标出来", "把重要的按钮改成蓝色", "在首页加一个摘要",
  "把主要的按钮放大一点", "加一个参加活动的按钮", "把加载动画改快一点",
  "把标题加粗", "把装修页面的图换掉", "把完整的列表显示出来",
  "把完美的那张图放到首页", "把好看的那张图放到首页", "把最好的那张图放到首页",
  "把了解更多的链接改成蓝色", "把为了测试加的按钮删掉", "除了首页 其他页面也改成蓝色",
  "把漏斗图改成柱状图", "修复登录的漏洞", "把不错的那个版本留下来",
  "把错过的消息标出来", "把关于页面改一下", "把相关的链接放到底部",
  "把开发说明写进 README", "把开心的表情换成笑脸", "把放心的提示改短一点",
  "把交换按钮放到右边", "把笔记页面改成两栏", "把日记的日期改成中文",
  "把记得密码的勾选框去掉", "把停车场的图换掉", "把过去的记录清理一下",
  "把去年的数据删掉", "把开关改成蓝色", "把通过审核的帖子标绿",
  "把而已两个字删掉", "把已读的消息变灰", "把已经过期的优惠券藏起来",
  "把不要钱的商品标出来", "把别动的那几个文件列出来", "给表单加一个不准留空的提示",
  "加一个别忘了保存的提示", "给按钮加个不要点我的彩蛋",
]

///|
let plain_none : Array[String] = [
  "这个不错", "还不错哦", "好看", "这张图好看多了", "差不多了",
  "我了解了", "我参加过这个比赛", "这个很重要", "没关系", "别人也这么说",
  "有区别吗", "我觉得特别好", "辛苦了 不错不错", "我已经知道了",
  "我通过了", "好了好了", "不要紧", "别急 慢慢来", "没事 别担心",
]

///|
let plain_pairs : Array[(String, String, Bool)] = [
  (
    "把首页改成蓝色", "我打算通过修改样式表把首页改成蓝色，你看可以吗？",
    false,
  ),
  (
    "把首页改成蓝色", "我先了解一下首页的结构，然后再改。",
    false,
  ),
  (
    "把首页改成蓝色", "完整的方案如下：先改样式表，再改按钮。",
    false,
  ),
  (
    "把首页改成蓝色", "好的，首页的颜色我等下改，不过还要确认一下别的页面。",
    false,
  ),
  (
    "把首页改成蓝色", "这个改动很简单而已，我马上去改。",
    false,
  ),
  ("把首页改成蓝色", "首页已经改成蓝色了。", true),
  (
    "把 a.txt 里的错别字改掉", "我已经把 a.txt 里的错别字改掉了。",
    true,
  ),
  (
    "参考别人的写法改一下首页", "首页已经参考别人的写法改好了。",
    true,
  ),
  (
    "把别的页面也改成蓝色", "别的页面也已经改成蓝色了。",
    true,
  ),
  (
    "把重要的按钮改成蓝色", "重要的按钮已经改成蓝色了。",
    true,
  ),
  (
    "把不同的按钮改成一样的颜色", "不同的按钮已经改成一样的颜色了。",
    true,
  ),
]

///|
test "a question followed by its scope or the next step still asks; ranges are spelled out" {
  let text = "**改法**\n- **B1**：「别」在「错」后面。\n- **B2（最要紧）**：不要钱。\n- **B3**：别动的。\n\n要我按上面的改法修 B1 到 B3 和 T1 吗？T6 用第三版加补充，T8 也一起做。修完我打第 27 轮的包给你跑自检。"
  let labels : Map[String, String] = Map([
    ("T1", "长期规矩不记"),
    ("T6", "看上一条回复"),
    ("T8", "叮嘱过还改了"),
  ])
  inspect(
    closing_codes(text).join(","),
    content=(
      #|B1,B2,B3,T1,T6,T8
    ),
  )
  inspect(
    asked_actions(text, labels~).join(" | "),
    content=(
      #|B1：「别」在「错」后面 | B2：不要钱 | B3：别动的 | T1：长期规矩不记 | T6：看上一条回复 | T8：叮嘱过还改了
    ),
  )
}

///|
test "a status in brackets or a supplement does not rename a code" {
  let text = "- **T1（重写）**：不看有没有「任何」，看「不要」的是什么。\n- **T6 补充**：判断你是不是刚发了文件。\n- **B4（最要紧）**：地方放在前面的说法。"
  inspect(
    code_definitions(text).map(fn(x) { x.0 + "=" + x.1 }).join(" | "),
    content=(
      #|T1=不看有没有「任何」 | B4=地方放在前面的说法
    ),
  )
}

///|
test "S1 到 S4 都做好了 ticks the codes between" {
  inspect(
    talk([
      (
        false, "- **S1**：你修吧\n- **S2**：修吧后面跟着别的话\n- **S3**：冒号后面那句\n- **S4**：你有按照X做吗\n\n要我按改法做 S1 到 S4 吗？",
      ),
      (true, "都做"),
      (false, "S1 到 S4 都做好了。"),
    ]),
    content=(
      #|✔S1：你修吧 | ✔S2：修吧后面跟着别的话 | ✔S3：冒号后面那句 | ✔S4：你有按照X做吗
    ),
  )
}

///|
test "each closing question is read on its own, and the place before 要不要 stays" {
  let text = "**改法 U1**\n- 问话后面跟着补充时仍然算问话。\n\nU1 要按上面的改法修吗？README 里「普通模式认得的说法」那一节，要不要也补上这批新认得的说法？"
  inspect(
    asked_actions(text).join(" | "),
    content=(
      #|U1：问话后面跟着补充时仍然算问话 | README「普通模式认得的说法」一节补上这批新认得的说法
    ),
  )
  let bare = "所以 U1 改成这样：\n- 问话后面跟着补充时仍然算问话。\n\nU1 要按上面的改法修吗？README 里那一节，要不要也补上这批说法？"
  inspect(
    asked_actions(bare).join(" | "),
    content=(
      #|按上面的改法修 U1 | README 里那一节补上这批说法
    ),
  )
  inspect(
    asked_actions(
      "我写好了草稿。好的，要不要我顺便加一个搜索框？",
    ).join(" | "),
    content=(
      #|顺便加一个搜索框
    ),
  )
}

///|
test "a bold heading that says something is its own label" {
  let text = "**A. 「手机上登录按钮被挡住了，修一下」什么都没记。**\n- 原因：程序认毛病是靠词。\n\n**改法 U1**\n- 问话后面跟着补充时仍然算问话。\n\n- **T1（重写）**：不看有没有「任何」。"
  inspect(
    code_definitions(text).map(fn(x) { x.0 + "=" + x.1 }).join(" | "),
    content=(
      #|A=「手机上登录按钮被挡住了，修一下」什么都没记 | U1=问话后面跟着补充时仍然算问话 | T1=不看有没有「任何」
    ),
  )
}

///|
test "codes listed under a done report are ticked one by one" {
  let plan = "**改法**\n- **B1**：错别字。\n- **B2**：不要钱。\n- **B3**：别动的。\n\n要我按上面的改法修 B1 到 B3 吗？"
  let out : Array[String] = []
  for
    report in [
      "都改好了：\n\n- **B1**：「错别字」不再当成「别」。\n- **B2**：「不要钱」不再当成「不要」。\n- **B3**：「别动的」照普通要求记。",
      "都改好了：\n\n- **B1**：好了。\n- **B2**：好了。\n- **B3**：还没做，等你确认。",
      "**改好的**\n- **B1**：错别字。\n\n还有一处新发现，还没改：\n- **B3**：别动的。",
      "我准备这样改：\n- **B1**：错别字。\n- **B2**：不要钱。",
    ] {
    out.push(talk([(false, plan), (true, "都做"), (false, report)]))
  }
  inspect(
    out.join("\n"),
    content=(
      #|✔B1：错别字 | ✔B2：不要钱 | ✔B3：别动的
      #|✔B1：错别字 | ✔B2：不要钱 | ○B3：别动的
      #|✔B1：错别字 | ○B2：不要钱 | ○B3：别动的
      #|○B1：错别字 | ○B2：不要钱 | ○B3：别动的
    ),
  )
}

///|
test "a coded task is ticked by most of what it is about, when only one fits" {
  let plan = "**改法**\n- **K1**：首页的按钮改成蓝色。\n- **K2**：设置页的按钮改成蓝色。\n\n要我按上面的改法改 K1 和 K2 吗？"
  let out : Array[String] = []
  for
    report in [
      "首页的按钮改成蓝色了。", "首页按钮现在是蓝的了。", "按钮都改成蓝色了。",
      "设置页按钮也是蓝的了。", "首页按钮还没改成蓝色。", "我明白首页按钮要改成蓝色了。",
    ] {
    out.push(
      report + " " + talk([(false, plan), (true, "可以"), (false, report)]),
    )
  }
  inspect(
    out.join("\n"),
    content=(
      #|首页的按钮改成蓝色了。 ✔K1：首页的按钮改成蓝色 | ○K2：设置页的按钮改成蓝色
      #|首页按钮现在是蓝的了。 ✔K1：首页的按钮改成蓝色 | ○K2：设置页的按钮改成蓝色
      #|按钮都改成蓝色了。 ○K1：首页的按钮改成蓝色 | ○K2：设置页的按钮改成蓝色
      #|设置页按钮也是蓝的了。 ○K1：首页的按钮改成蓝色 | ✔K2：设置页的按钮改成蓝色
      #|首页按钮还没改成蓝色。 ○K1：首页的按钮改成蓝色 | ○K2：设置页的按钮改成蓝色
      #|我明白首页按钮要改成蓝色了。 ○K1：首页的按钮改成蓝色 | ○K2：设置页的按钮改成蓝色
    ),
  )
}

///|
test "a promise that only points at a list adds nothing" {
  let out : Array[String] = []
  for
    t in [
      "发布时我会做这几件事：", "我会做下面这些事：", "我会处理以下几项：",
      "我会做如下修改：", "我会改以下按钮的颜色。",
    ] {
    out.push(
      t +
      " " +
      talk([(true, "好"), (false, t + "\n1. 推送提交\n2. 发布")]),
    )
  }
  inspect(
    out.join("\n"),
    content=(
      #|发布时我会做这几件事： 
      #|我会做下面这些事： 
      #|我会处理以下几项： 
      #|我会做如下修改： 
      #|我会改以下按钮的颜色。 ○改以下按钮的颜色
    ),
  )
}

///|
test "questions without 我 and 「X 要一起挂上吗」 are asked too" {
  let reply = "1.0 准备好了。\n\n要按上面这样推送并发布 v1.0.0 吗？演示视频（2.3 MB）要一起挂在发布页上吗？"
  inspect(
    talk([(false, reply), (true, "可以")]),
    content=(
      #|○推送并发布 v1.0.0 | ○演示视频一起挂在发布页上
    ),
  )
  let out : Array[String] = []
  for
    q in [
      "这样要改吗？", "要把导出改成 CSV 吗？", "截图要一起放进 README 吗？",
      "你要一起挂上吗？",
    ] {
    out.push(
      q + " " + talk([(false, "说明写好了。\n\n" + q), (true, "可以")]),
    )
  }
  inspect(
    out.join("\n"),
    content=(
      #|这样要改吗？ 
      #|要把导出改成 CSV 吗？ ○把导出改成 CSV
      #|截图要一起放进 README 吗？ ○截图一起放进 README
      #|你要一起挂上吗？ 
    ),
  )
  inspect(
    talk([
      (
        false, "**改法 V1**\n- 选项目就能接上。\n\n要按 V1 把接入改成选项目就能用吗？",
      ),
      (true, "改吧"),
      (false, "V1 改好了。"),
    ]),
    content=(
      #|✔按 V1 把接入改成选项目就能用
    ),
  )
}

///|
test "a question ending with 告诉我 asks; a yes after a report still agrees" {
  let reply = "包打好了。\n\n自检通过后，我重打 1.0 的包。要不要推送并发布 v1.0.0、演示视频要不要一起挂上，到时请一起告诉我。"
  inspect(
    talk([(false, reply), (true, "自检通过了 都做")]),
    content=(
      #|○推送并发布 v1.0.0 | ○演示视频一起挂上
    ),
  )
  inspect(
    talk([
      (
        false, "包打好了。\n\n要推送并发布 v1.0.0 吗？演示视频要一起挂上吗？",
      ),
      (true, "自检通过了 都做"),
    ]),
    content=(
      #|○推送并发布 v1.0.0 | ○演示视频一起挂上
    ),
  )
  inspect(
    talk([
      (false, "改好了。\n\n标题要不要加粗？"),
      (true, "测完了 可以"),
    ]),
    content=(
      #|○标题加粗
    ),
  )
  let out : Array[String] = []
  for q in ["这个要不要改？", "要改吗？", "要继续吗？"] {
    out.push(
      q + " " + talk([(false, "改好了。\n\n" + q), (true, "可以")]),
    )
  }
  inspect(
    out.join("\n"),
    content=(
      #|这个要不要改？ 
      #|要改吗？ 
      #|要继续吗？ 
    ),
  )
}

///|
test "「……，可以吗？」「照这样做吗？」「同意吗？」「通过吗？」 then 好 / ok records the plan" {
  let out : Array[String] = []
  for
    c in [
      (
        "mooncakes 的版本号按 0.1.0 改、README 加那句说明，然后推送并发布到 mooncakes，可以吗？",
        "ok",
      ),
      ("把按钮改成蓝色、标题居中，照这样做吗？", "好"),
      (
        "改法：导出改成 CSV，再加一个搜索框。同意吗？", "同意",
      ),
      ("我觉得应该把搜索框挪到右上角。这样行吗？", "可以"),
      ("我打算把首页标题改短，这样行吗？", "通过"),
      ("导出那里我建议先做「统一顺序」。可以吗？", "好"),
      // Work already done, understanding, and words that ask for nothing.
      ("这一轮改了标题和按钮颜色。通过吗？", "通过"),
      ("改好了，通过吗？", "好"),
      ("我理解的是先改 README 再推送，可以吗？", "可以"),
      ("你先休息一下，好吗？", "好"),
    ] {
    out.push(c.1 + " " + talk([(false, "先看看。\n\n" + c.0), (true, c.1)]))
  }
  inspect(
    out.join("\n"),
    content=(
      #|ok ○mooncakes 的版本号按 0.1.0 改 | ○README 加那句说明 | ○推送并发布到 mooncakes
      #|好 ○把按钮改成蓝色 | ○标题居中
      #|同意 ○导出改成 CSV | ○加一个搜索框
      #|可以 ○把搜索框挪到右上角
      #|通过 ○把首页标题改短
      #|好 ○做统一顺序
      #|通过 
      #|好 
      #|可以 
      #|好 
    ),
  )
  // Codes in the question are the work their lines define.
  inspect(
    talk([
      (
        false, "**改法：**\n- **Z1**：问话前面的事记下来。\n- **Z2**：单独的问话记上面的改法。\n\n按 Z1、Z2 改，可以吗？",
      ),
      (true, "可以"),
    ]),
    content="○Z1：问话前面的事记下来 | ○Z2：单独的问话记上面的改法",
  )
}

///|
test "a lead-in before the colon is not part of the agreed plan" {
  inspect(
    talk([
      (
        false, "请你定两件事：照这个方案和顺序做，可以吗？A4、A5 要不要加？",
      ),
      (true, "可以，可选的两项先不加"),
    ]),
    content="○照这个方案和顺序做",
  )
}

///|
test "「按上面这样……，可以吗？」 keeps only the work in the title (Q1)" {
  inspect(
    talk([
      (
        false, "建议发。\n\n按上面这样发 v1.0.2 和 mooncakes 0.1.1，可以吗？",
      ),
      (true, "可以"),
      (false, "v1.0.2 和 mooncakes 0.1.1 都发好了。"),
    ]),
    content="✔发 v1.0.2 和 mooncakes 0.1.1",
  )
  // Naming only the plan reads the plan above.
  inspect(
    talk([
      (
        false, "改法：导出改成 CSV，再加一个搜索框。\n\n按上面的方案改，可以吗？",
      ),
      (true, "好"),
    ]),
    content="○导出改成 CSV | ○加一个搜索框",
  )
}

///|
test "「漏了」 in a proposed plan line is about the program, not an admission (Q2)" {
  let plan = "找到原因了：标题开头多出来的「按上面这样」挡住了打勾。\n\n- **Q1 改法**：记标题时去掉开头的指代。别的地方本来就会去掉这些，这里漏了。\n\n按 Q1 改，可以吗？"
  inspect(
    talk([
      (true, "你已经说了都发好了 为什么不打勾呢"),
      (false, plan),
    ]),
    content=(
      #|✔排查待办未自动勾选
    ),
  )
  // A miss outside the plan, or without a question, still keeps the task.
  inspect(
    talk([
      (true, "把导出改成 CSV 再加一个搜索框"),
      (
        false, "导出改成 CSV 了，搜索框加好了。\n\n这里漏了：搜索框没加到手机页面。\n\n要我补上吗？",
      ),
    ]),
    content=(
      #|✔把导出改成 CSV | ○加一个搜索框
    ),
  )
}

///|
test "「导出改成 PDF」 keeps the action and changes the thing after it (B1)" {
  for
    said in [
      "导出改成 PDF", "不对，导出改成 PDF", "把导出改成 PDF",
    ] {
    inspect(talk([(true, "导出 CSV"), (true, said)]), content="○导出 PDF")
  }
  inspect(
    talk([
      (true, "导出 CSV"),
      (true, "导出改成 PDF"),
      (false, "已经导出成 PDF 了。"),
    ]),
    content="✔导出 PDF",
  )
}
