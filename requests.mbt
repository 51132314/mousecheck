///|
fn brief(text : String) -> String {
  let original = text.trim().to_owned()
  let simple = sub(
      sub(original, "\\s+", " "),
      "^(?:麻烦你|请你|请帮我|帮我|顺便|记得|麻烦|请再|我想要|我还想|能不能帮我|还有就是|另外再|另外|然后再|再帮我)+",
      "",
    )
    .trim(chars=" ，,。！!？?")
    .to_owned()
  let name = sub(
    sub(
      simple, "^(?:我想要|我想|我们可以|能不能|能否|麻烦|再|也|还|请|你再|你|另外|顺手|帮忙|同时|希望|记得|就|需要|然后|给我|请你|要|帮我)+",
      "",
    ),
    "(?:可以吗|好吗|行吗|吧|一下|一下子)$",
    "",
  )
  // 「我想要一座优雅的雪景庄园你能帮我做一个吗」: the polite tail says what to
  // do with the thing; the title is 「做一座优雅的雪景庄园」.
  let polite = captures(
    name, "^(.{2,40}?)[，, ]*(?:你|您)?(?:能|可以|能不能|可不可以|能否)?(?:帮我|给我|替我)(做|写|弄|画|建|搭|加|生成|设计|搞|开发)(?:一个|一座|一份|一套|一张|一下|个|座|份|套|张)?(?:吗|嘛|么|吧|呀|好吗|可以吗)?$",
  )
  let name = if polite.length() > 2 &&
    !rx(
      polite[1].trim(chars=" ，,").to_owned(),
      "^(?:你|您|我)?(?:能|可以|能不能|可不可以|能否|也|再|还)*$",
    ) {
    let head = polite[1].trim(chars=" ，,").to_owned()
    if rx(
        head, "^(?:做|写|弄|画|建|搭|加|生成|设计|搞|开发|添加|增加|改|修)",
      ) {
      head
    } else {
      polite[2] + head
    }
  } else {
    name
  }
  if name.length() >= 2 {
    name
  } else if simple != "" {
    simple
  } else {
    original
  }
}

///|
fn list_request(raw : String) -> String {
  if raw.length() > 128 ||
    rx(
      raw, "比如|举例|假如|如果|是否|会不会|只问|怎么判断|[？?]|不用|不需要|别把|说过|不要|不能|不应该|不会|不想|未必|不一定|也许|可能|[「」“”]",
    ) {
    return ""
  }
  let s = sub(
    sub(
      raw.trim().to_owned(),
      "[，,。 \\t]*(?:(?:这|那)(?:一)?(?:条|句)(?:也|还|又)?(?:没|没有)(?:进待办|记入待办|记上|记录|记下)(?:啊|呀|了)?)?[。！! ]*$",
      "",
    ),
    "^(?:我觉得|我想要|我希望|我认为|我建议|我看|能不能|请|麻烦)[，, ]*",
    "",
  )
  let m = captures(
    s, "^(?:把|将)?([^，。；,\\n]{2,28}?)(?:也|还|都|也都)?(?:需要|应该|要|得|必须|应当|可以)(?:自动)?(?:算进|放进|加进|列入|纳入|加入|记入|记到|添加到|记录到|算入)(?:到)?(?:待办(?:事项)?|任务清单|待办清单|清单)(?:里|中)?(?:吧|啊|呀)?$",
  )
  if m.length() == 0 ||
    rx(
      m[1],
      "^(?:这个|那个|这条|那条|这句|它|你|我|为什么|为啥|怎么|啥|什么|哪些|哪种)|不$",
    ) {
    return ""
  }
  "把" + m[1].trim().to_owned() + "列入待办"
}

///|
fn context_request(s : String) -> String {
  if s.length() > 180 ||
    rx(
      s, "如果|比如|例如|只问|假如|不要改|先别|原样|示例|不需要|是否",
    ) {
    return ""
  }
  let m = captures(
    s, "^(?:为什么|怎么)?((?:这个|那个)?[\\u4e00-\\u9fa5A-Za-z0-9]{0,18}?(?:弹窗|弹框|对话框|窗口|按钮|菜单|标题栏|图标|列表|页面|搜索框|提示框|面板))(?:看起来|显得|长得|这么|那么|有点|太|很|真|不好看|难看|丑|显眼|突兀|奇怪|大|小|了|啊|呢|的)*[，,。？?！! \\t]+(?:请|帮我|把它|能不能)*(?:改成|改为|换成|调整为)([^。；;？?\\n]{2,40})[。！!？?]?$",
  )
  if m.length() == 0 {
    return ""
  }
  let object = sub(
    m[1],
    "的(?=(?:弹窗|弹框|窗口|按钮|菜单|图标|对话框|面板)$)",
    "",
  )
  let goal = m[2].trim().to_owned()
  if rx(
      goal, "^(和|与|跟)(整体|整套|其它|其他)(ui|界面|页面|设计)(风格)?(相匹配|匹配|相同|一样|一致|统一)(的)?$",
    ) {
    object + "与整体界面风格一致"
  } else {
    object + "改成" + goal
  }
}

///|
fn miss_request(s : String) -> String {
  if s.length() > 150 {
    return ""
  }
  let m = captures(
    s, "^(?:刚才|刚刚|之前|那个|这个)?(普通|智能)(?:版|模式)(?:里|下)?(?:刚才|刚刚|这条|那条|它|又|也|总是|还是|一直|根本|都|没有|不太)*(?:不记|漏记|没记|没记录|不记录|没记上|没识别|没提取|没有记录)(?:上|下|录|下来|了|我的|那一条|这一条|那条|这条|需求|要求|待办|事项|问题|啊|呀|[，,。！! ])*(?:帮我|请|你|再|给我|赶紧|得|要)*(?:优化|改进|修复|修好|改|修|处理|排查)(?:一下|下|好)?[吧呀啊，,。！! ]*$",
  )
  if m.length() > 0 {
    "修复" + m[1] + "模式漏记需求的问题"
  } else {
    ""
  }
}

///|
fn feature_request(raw : String) -> String {
  let s = raw.trim(chars=" 。！!？?吧啊呀呢吗").to_owned()
  if !rx(
      s, "^(?:我觉得|我认为|我建议|我想要|我希望|我们应该|咱们应该|可不可以|能不能|是否可以|应该|最好)",
    ) ||
    s.length() > 132 ||
    rx(
      s, "\\r|\\n|比如|举例|如果|要是|不应该|不用|先别|能否做到|能做到|是否可行|好不好|怎么做|为什么|不需要|不希望|[「」]|://",
    ) ||
    rx(s, "^(?:要不要|是否应该)|还有|另外|同时|[；;]") {
    return ""
  }
  let m = captures(
    s, "^(?:(?:我觉得|我认为|我建议|我想要|我希望|我们|咱们|可以|可不可以|能不能|是否可以|应该|需要|要不要|最好|还|也|要|再|加上一个|请)[，, ]*)+(增加|加上|加|新增|添加|提供|设置|支持|允许|让|实现|修改|优化|改成|改为)(?:一项|一个|个)?(.+)$",
  )
  if m.length() == 0 {
    return ""
  }
  let obj = sub(m[2], "(?:这个|这项|的)?功能$", "").trim().to_owned()
  if obj.length() < 2 ||
    obj.length() > 54 ||
    rx(
      obj, "^(?:这个|那个|什么|这些|那些|一下|它|一点|一些|其他|更多|怎么样)$",
    ) {
    return ""
  }
  if rx(obj, "自动跟进|自动催办|自动追踪") &&
    rx(obj, "待办|任务|每条|单独|逐项") &&
    rx(obj, "选择|开关|是否|控制|设置|单独|关闭|开启") {
    return "每条待办可单独开关自动跟进" +
      (if s.contains("默认开启") {
        "（默认开启）"
      } else if s.contains("默认关闭") {
        "（默认关闭）"
      } else {
        ""
      })
  }
  if rx(
      obj, "按钮|界面|菜单|窗口|弹窗|工具栏|图标|开关|导出|导入|搜索|排序|分组|筛选|提示词|关键词|快捷键|清单|待办|提醒|通知|跟进|标题|记录|模式|设置|对话|文件|布局|配色|字体|选项|切换|自定义|自己选|自由选择",
    ) {
    m[1] + obj
  } else {
    ""
  }
}

///|
fn status_only(s : String) -> Bool {
  status_report(s) ||
  (
    s.length() < 320 &&
    rx(
      s, "(?:改|改好|处理|修好|完成|提交|做|做好|启用|上线|安装|弄好|更新|解决)(?:了没|了吗|了么|了没有|了嘛)[啊呢！!？?。 ]*$",
    ) &&
    !rx(s, "另外|顺便|还要|再帮|再加")
  )
}

///|
fn followup_title(text : String) -> String {
  if text.length() > 95 ||
    rx(
      text, "比如|如果|假如|不需要|不用|先别|不要|怎么才能|能不能|会不会|是否|[？?]|例如|举例|原样|[「」]",
    ) {
    return ""
  }
  let s = text.trim(chars=" 啊呀呢。！!").to_owned()
  if rx(
      s, "^(?:可是|但是|怎么|为什么|咋)?(?:它|小窗|小鼠)?(?:还|又|还是|也|都)*(?:没|没有)(?:自动)?(?:划掉|勾上|打勾)(?:待办)?$",
    ) {
    return "排查待办未自动划掉的问题"
  }
  if rx(
      s, "(?:暂停|恢复|继续记录).{0,22}(?:恢复|继续|自动).{0,24}(?:当前|选中)",
    ) {
    return "恢复记录时保留当前对话"
  }
  if rx(s, "已删除.{0,18}(?:还能|仍然|还可以).{0,8}删除") {
    return "已删除的对话隐藏删除入口"
  }
  let style = captures(
    s, "^(.{1,25}?)(?:也|都|还是)*(?:是|有点|很|太)?(?:丑丑的|丑|难看|不好看)$",
  )
  if style.length() > 0 &&
    rx(style[1], "按钮|菜单|弹窗|弹框|窗口|页面|界面|标题栏") {
    return "美化" + style[1]
  }
  let change = captures(
    s, "^([^，,。]{2,18}?)(?:也|都)?(?:换成|改为|改成)(.{2,32})$",
  )
  if change.length() > 0 && !rx(s, "^(?:把|请|帮|怎么|为啥|为什么)") {
    return change[1] + "改成" + change[2]
  }
  let ask = captures(
    s, "^(?:那|好|行)?你先(?:帮我)?(让.+|提交.+|交.+|做.+|改.+)$",
  )
  if ask.length() > 0 {
    ask[1]
  } else {
    ""
  }
}

///|
fn fault_request(text : String) -> String {
  let raw = text.trim(chars=" ？?！!。啊呀呢了").to_owned()
  if raw.length() >= 3 &&
    raw.length() <= 62 &&
    !rx(
      raw, "如果|假如|要是|比如|举例|可能|能不能|应该|会不会|怎么才能|怎么让|只问|查到|先别|不用|不要|这句|这一条|原话|是什么意思|会怎样|的话|是否|怎么办|如何|吗$|[「」“”‘’，,：:；;。\\r\\n]",
    ) {
    let s = sub(
      sub(
        raw, "^(?:(?:我发现|我这里|我这边|你看|为啥|为什么|怎么|咋|刚刚|刚才|这个|那个|我的|我们|还是|一直|又|总是|可是|但是|不过|而且|哎|唉|诶|话说|结果|现在|目前|其实))+",
        "",
      ),
      "(?:为什么|怎么|为啥|咋|那些|这些|一直|总是|还是|突然|又|莫名其妙)",
      "",
    )
    if rx(
        s, "^(?:的|那条|这条|那句|这句)?(?:也|还)?(?:没|没有)(?:记录|记上|记下来|进待办)$",
      ) {
      return "排查待办漏记"
    }
    let layout = captures(
      s, "^(.{1,24}?)(?:的)?(?:文字|字|文案)(?:没有居中|没居中|不居中|不在(?:背景|底色|按钮)?(?:的)?正?中间|偏移|偏了)$",
    )
    if layout.length() > 0 {
      return "排查" +
        layout[1].replace_all(old="的", new="") +
        "文字偏移"
    }
    let error = captures(
      s, "^(.{1,24}?)(打不开|无法打开|打开不了|没反应|没响应|不生效|闪退|崩溃|卡住|报错|卡死|不动|不显示|消失|没了|不见|丢失|加载失败|不能用|用不了|无法保存|保存失败|同步失败|登录失败|显示异常|错位|重叠|被遮住|没记录|没记上|没在记|没自动划掉|识别不到|没划掉|记得没头没尾的)$",
    )
    if error.length() > 0 &&
      !rx(error[1], "^它$|^你$|^我$|^大家|^假设|^能否|^解释|^可以") {
      if error[2] == "记得没头没尾的" {
        return "排查待办标题缺少上下文"
      }
      let issue = brief(s)
      if rx(issue, "^(?:排查|修复|检查|解决|处理)") {
        return issue
      }
      return "排查" + error[1] + error[2]
    }
  }
  if raw.length() > 55 ||
    rx(
      raw, "如果|假如|要是|比如|示例|可能|能不能|会不会|应该|怎么才能|怎么让|只问|只想|先别|不用|不要|这句|这一条|刚才那|[「」“”‘’，,：:；;。\\r\\n]",
    ) ||
    rx(
      raw, "吗$|怎么办|的话|会怎样|会怎么|意思|记入待办|不记|的情况|原因|^我|^你|^请问",
    ) {
    return ""
  }
  let m = captures(
    raw, "^(它|这个|这里|[\\u4e00-\\u9fa5A-Za-z0-9]{0,10}?)?(?:怎么|为什么|咋)(?:又|还|一直|还是|就)?(?:没有|没|未能)((?:自动)?(?:划掉|划去|勾选|打勾|勾掉|记录|记下|记住|保存|更新|显示|同步|刷新|打开|加载|折叠|置顶|提醒|生效|启动|识别|执行|弹出|标记)(?:了)?[\\u4e00-\\u9fa5A-Za-z0-9]{0,12})$",
  )
  if m.length() == 0 {
    return ""
  }
  let who = if rx(m[1], "^(它|这个|这里)$") { "" } else { m[1] }
  let obj = captures(
    m[2],
    "^((?:自动)?(?:划掉|勾掉|勾选|划去|保存|更新|同步|显示|记录|打开|加载|折叠|识别))(.{2,12})$",
  )
  if who == "" && obj.length() > 0 {
    return "排查" + obj[2] + "未" + obj[1] + "的问题"
  }
  "排查" + who + "未" + m[2] + "的问题"
}

///|
/// A piece of a user message that reports work done (「做好了」「加好了」
/// 「搜索框搞定了」「好了」) or only gives examples (「……之类的」「比如……」).
/// Neither asks for anything.
fn reported_or_example(piece : String) -> Bool {
  let p = piece.trim(chars=" 。！!～~").to_owned()
  // 「确认一下导出完成了」 asks for a check; it does not report.
  (
    !rx(
      p, "^(?:请|帮我|再|你)*(?:确认|检查|看看|看一下|核对|查一下|查查|问一下|测试)",
    ) &&
    rx(
      p, "(?:做好|加好|改好|弄好|写好|修好|装好|调好|换好|删好|处理好|做完|弄完|改完|写完|加完|搞定|完成)(?:了|啦)$|^好(?:了|啦)$",
    )
  ) ||
  rx(
    p, "^(?:比如|例如|譬如|举个例子)|(?:之类的?|之类的话|这类话|这样的话|等等)$",
  )
}

///|
/// 「为什么登录按钮被挡住了」「怎么导出又失败了」「为什么小窗没记」: a question
/// about something going wrong asks for an investigation: 「排查登录按钮被挡
/// 住」「排查导出失败」. A question asking for a reason or a way (「为什么要用
/// CSV」「这个怎么改」), or about the assistant (「你怎么没改」), is not one.
fn problem_question(v : String) -> String {
  let q = v.trim(chars=" ？?！!。啊呀呢吧").to_owned()
  // 「刚才给出方案……那一条 和 不要催 都记下来了 为什么」: what happened, then
  // why: an investigation of it.
  let why = captures(q, "^(.{3,60}?)\\s*(?:为什么|为啥)$")
  if why.length() > 1 && !rx(why[1], "^(?:为什么|为啥|怎么)") {
    let what = sub(
      sub(
        sub(why[1], "^(?:刚才|刚刚|可是|但是)+", ""),
        "…+|\\s+|[「」“”\"]",
        "",
      ),
      "(?:了|呢|啊)+$",
      "",
    )
    if han_count(what) >= 3 {
      return "排查" + what
    }
  }
  // 「它怎么不勾」「怎么又不记了」 ask about the window: the titles those
  // problems already have.
  let clause = divide(q, "\\s+|吗|[。！!；;]")
  let last = clause[clause.length() - 1]
  if rx(
      last, "^(?:它|小窗|这条|那条|这个|那个)?(?:为什么|为啥|怎么|咋)(?:又|还|还是|总是|一直)*(?:不|没)(?:勾|打勾|划掉|勾上)(?:了)?$",
    ) {
    return "排查待办未自动勾选"
  }
  if rx(
      last, "^(?:它|小窗|这条|那条|这个|那个)?(?:为什么|为啥|怎么|咋)(?:又|还|还是|总是|一直)*(?:不|没)(?:记|记录|记上)(?:了)?$",
    ) {
    return "排查待办漏记"
  }
  // A clause before the question would make a title that does not read.
  if clause.length() > 1 {
    return ""
  }
  if !rx(
      q, "^(?:为什么|为啥|怎么|咋)|^[^，,。]{1,20}(?:怎么|为什么|为啥)",
    ) ||
    rx(
      q, "^(?:请|麻烦|你|再|先)*(?:帮我|给我)?(?:查|排查|看看|看一下|检查)",
    ) ||
    rx(
      q, "如果|假如|比如|要不要|能不能|是不是|会不会|吗$|怎么(?:办|做|改|弄|写|用|样|才|处理|解决|设置|打开|关)|如何|[，,。]",
    ) {
    return ""
  }
  let p = sub(
    q, "为什么|为啥|怎么|咋|又|还是|总是|一直|老是|突然|这么|那么|竟然|居然",
    "",
  )
  // 「了」 after 不 belongs to the problem (过不了).
  let p = sub(sub(p, "(?:呢|啊|呀)+$", ""), "(?<!不)了$", "")
    .trim()
    .to_owned()
  if han_count(p) < 2 ||
    rx(p, "^(?:你|您|我)") ||
    !rx(
      p, "没|不(?!用|要|如|然)|失败|报错|出错|错|挡住|遮住|盖住|慢|卡|崩|闪退|坏|丢|乱|重复|漏|过不了",
    ) ||
    // 「怎么不放那个图标」 suggests doing something.
    rx(p, "^不(?:放|加|用|做|写|改|弄|删|换|装|开|试|问|说|给)") {
    return ""
  }
  "排查" + p
}

///|
fn plain_request(v : String, tray : Bool) -> String {
  // 「加一个导出功能，比如导出成 CSV」: the example clause is not the request.
  let v = sub(
    v, "[，,]\\s*(?:比如|例如|譬如|举个例子)[^。；;]*$", "",
  )
  if reported_or_example(v) {
    return ""
  }
  if v.length() < 2 ||
    v.length() > 1500 ||
    v.has_prefix("#") ||
    v.contains("://") ||
    status_only(v) ||
    rx(
      v, "这是啥|这是什么|又是啥|又是什么|是啥[？?]|啥意思|什么意思|是干嘛|干啥的|指的是什么|是指什么|说的是啥|说的啥|说的是什么|看不懂",
    ) {
    return ""
  }
  let wish = captures(v, "^(?:我)?希望[，, ]*(.{2,52}?)[。！! ]*$")
  if wish.length() > 0 &&
    !rx(
      v, "[？?]|吗$|会不会|是否|如果|假如|比如|举例|赚钱|获奖|顺利|成功|不要记|不用记|只是|希望如此",
    ) {
    let goal = wish[1]
    if rx(
        goal, "(?:图标|小鼠|工具|程序|它|窗口|应用).{0,8}(?:折叠|收起|常驻|一直|始终|留|放|显示)(?:在|到)?(?:系统)?(?:任务栏右下角|托盘|通知区)(?:里|中)?$",
      ) &&
      !rx(goal, "不要|别|不再|不想|不在") &&
      (!goal.has_prefix("它") || tray) {
      return "工具图标常驻托盘"
    }
    if rx(
        goal, "(?:窗口|工具栏|任务栏|弹窗|按钮|图标|功能|列表|待办|页面|菜单|标题|设置|界面|面板|侧栏|托盘|文件|程序|鼠标|快捷键|字体|颜色|背景)",
      ) &&
      rx(
        goal, "折叠|收起|自动|合并|常驻|显示|隐藏|保留|支持|展开|可以|能|改成|换成|放在|居中|置顶|同步|保存|导出|排序|提醒|添加|移除|删除|大一点|小一点",
      ) {
      return brief(goal)
    }
  }
  let list = list_request(v)
  if list != "" {
    return list
  }
  let fault = fault_request(v)
  if fault != "" {
    return fault
  }
  let probe = problem_question(v)
  if probe != "" {
    return probe
  }
  // 「GIF放进去」「标题删掉」: the thing first, then what to do with it.
  let first = captures(
    v, "^([\\p{Script=Han}A-Za-z0-9 ._-]{2,20}?)(?:也|都)?(放进去|放上去|放进|加上|加进去|删掉|去掉|换掉|补上|推上去|传上去|发出去|装上|关掉|撤掉|挪走|移走|拿掉)(?:吧|啊|呀)?$",
  )
  if first.length() > 2 &&
    // 「这个删掉」 keeps its 这个 when nothing tells what it is.
    !rx(
      first[1].trim().to_owned(),
      "^(?:都|全部)$|^[我你]|(?:已经|已)$|\\p{Script=Han}\\s+\\p{Script=Han}",
    ) {
    return brief(v)
  }
  // 「在首页加一个按钮」「登录页删掉那个按钮」「参考别人的写法改一下首页」: the
  // place or the model comes first, a one-character action after it. The
  // title keeps the whole sentence.
  if !rx(v, "[？?]|(?:吗|呢|了|过)$|已|正在|在做|在改") &&
    (
      rx(
        v, "^(?:请|麻烦|帮我|你)?在[\\p{Script=Han}A-Za-z0-9 ._-]{1,20}?(?:里|上|中|下|内|里面|上面|下面|后面|前面|旁边|底部|顶部|右边|左边|开头|结尾|末尾)?\\s*(?:加|改|删|换|写|补|放|修|调|填|插|挪|移|画)(?:一下|一个|个|一张|张|一段|段|一行|行|一条|条|一句|句|一些|些|点|几|两|上|掉|成|进|到)",
      ) ||
      rx(
        v, "^[\\p{Script=Han}A-Za-z0-9 ._-]{1,14}?(?:页|栏|区|框|部|处|边|面|窗|窗口|单|表|里|上|中)\\s*(?:删掉|去掉|换掉|拿掉|改成|换成|加上|补上|放上|写上|加一个|加个|删一下|改一下|换一张|换个|换一个|补一段|写一段)\\p{Script=Han}",
      ) ||
      rx(
        v, "^(?:参考|按照|照着|仿照|对照|根据)[\\p{Script=Han}A-Za-z0-9 ._-]{1,20}?(?:改|做|写|加|修|调|换|重写|优化|重做)(?:一下|一遍|下)?[\\p{Script=Han}A-Za-z0-9]",
      )
    ) {
    return brief(v)
  }
  // 「别漏了提示出来的时候加个小小的提示音」: a time first, the request after
  // it. The title keeps the whole sentence.
  let when = captures(
    v, "^(.{2,24}?)(?:的时候|时|以后|之后)[，,]?\\s*(.{2,})$",
  )
  if when.length() > 2 &&
    !rx(when[1], "^(?:如果|假如|要是|比如|等你|等我|你|我)") &&
    plain_request(when[2], tray) != "" &&
    !rx(v, "[？?]|吗$") {
    return brief(v)
  }
  // 「查一下手机上登录按钮为什么被挡住」 asks for an investigation; the 为什么
  // inside it does not make it a question to the assistant.
  if rx(
      v, "^(?:请|麻烦|你|再|先)*(?:帮我|给我)?(?:查一下|查查|查一查|查下|排查一下|排查下|排查)[^？?]{0,40}?(?:为什么|为啥|怎么会|咋会)[^？?]{1,30}[？?]?$",
    ) &&
    !rx(v, "如果|假如|比如|举例|会不会|是否|吗[？?。！!]*$") {
    return brief(sub(v, "[？?]$", ""))
  }
  if rx(
      v, "(?:格式为|格式是|回复格式|按以下格式|各用一行|仅输出|只回复|输出示例)",
    ) ||
    rx(
      v, "^(?:普通|智能)?(?:模式)?.{0,10}(?:怎么|如何|为什么|是不是|有没有|没办法|会不会)|^(?:我刚刚|这句|刚才).{0,20}(?:吗|么)[？?]?$",
    ) ||
    rx(v, "^(?:修改|编辑).{0,8}(?:现在|目前|原来|以前)") {
    return ""
  }
  let priority = captures(v, "^([^>＞]{2,14})[>＞]([^>＞]{2,22})$")
  if priority.length() > 0 {
    return priority[1] + "优先于" + priority[2]
  }
  let place = captures(
    v, "^(.{1,14}(?:栏|页|区|菜单|窗口|列表|标题|按钮).{0,6}?)(?:加上|新增|增加|添加|放个|放一个)(.{1,16})$",
  )
  if place.length() > 0 {
    return place[1] + "添加" + place[2]
  }
  if rx(v, "^(?:右键|暂停后|继续无需)") {
    return brief(v)
  }
  let follow = followup_title(v)
  if follow != "" {
    return follow
  }
  let ask = captures(
    v, "^(.{1,18}?)(?:不能|能不能|可不可以)(?:直接)?(?:用|换成|改成)(.{1,22}?)吗(?:[？? ]|$)",
  )
  if ask.length() > 0 {
    return ask[1] + "用" + ask[2]
  }
  if (
      !rx(v, "(?:写入|写进|存入|保存到|记到).{0,8}记忆") &&
      rx(
        v, "^(?:(?:我们|咱们|我的|项目|产品|参赛|这次|最终|长期|的)*目标是|(?:以后|今后|每次|平时|长期)(?:请|你|都|要|尽量|记得|必须|应该)*(?:考虑|注意|记住|保持|遵守|简洁)|(?:请|你|要|应该|多|也|得|需要|记得)*(?:考虑|顾及)(?:不同|各种|多种)|给(?:新手|初学者|用户|大家|自己)用$)",
      )
    ) ||
    rx(
      v, "^(为什么|怎么|什么|谁|是否|哪里|啥|如何|有多少|好呀|好的|谢谢|我觉得|如果|比如)",
    ) {
    return ""
  }
  let name = sub(
      sub(
        brief(v),
        "(?:的时候|时)?(?:增加|添加|加上)(?:弹窗|弹框)?二次确认$",
        "前二次确认",
      ),
      "(?:一下子|一下|吧|可以吗|行不行)$",
      "",
    )
    .trim()
    .to_owned()
  if name.length() < 2 || insist(name) {
    return ""
  }
  let kept = if rx(
      name, "^(?:点击|点开|双击|自动|默认|允许|可折叠|自己监工)|^.{1,30}(?:可以|需要|要能|尽量|必须)(?:自动|折叠|展开|简洁|简短|显示|支持|同步|保存|缩短|精简|隐藏|记录|整理|检查)",
    ) ||
    rx(
      name, "^(增加|添加|加|改|删除|删|做|检查|测试|确认|帮|调|修|优化|缩短|扩大|保留|记录|设置|导出|导入|保存|整理|查|找|写|设计|开发|生成|更新|显示|支持|让|去|把|给|用|换|补|打开|关闭|实现|列出|比较|对比|准备|核对|排查|验证|解决|完成|收起|展开|重写|创建|取消|允许|禁止|清理|隐藏|切换|上传|发送|发布|build\\b|add\\b|fix\\b|test\\b|check\\b|write\\b)",
    ) ||
    rx(v, "^(请|希望|麻烦|我想要|能不能)") {
    name
  } else if more_work_verbs(name) {
    name
  } else {
    ""
  }
  // 「加点小配乐」「加个小小的提示音」: the measure word goes from the title.
  sub(kept, "^(加|添|补)(?:点|个)(?=\\p{Script=Han})", "$1")
}

///|
/// Everyday work verbs beyond the list above: deploying, installing,
/// running, tidying text and screens, and 「重新 + 动作」. A single-character
/// verb counts only with a measure after it (「录一段」「跑一遍」「截一张」), so
/// 「画面有点糊」「截止日期是……」 are not work. Praise (「总结得很好」) and
/// progress questions (「下载好了吗」) are not work either, nor a verb with
/// nothing after it (「统一吧」 agrees to a proposal), a report of work done
/// (「配置已写入」「运行了测试」), the word used as a noun (「配置由……保存」)
/// or a sentence explaining what follows (「启用智能模式后，……」「清空即停用」).
fn more_work_verbs(name : String) -> Bool {
  rx(
    name, "^(?:部署|上线|推送|提交|合并|打包|编译|回滚|安装|卸载|配置|升级|启用|开启|关掉|接入|同步|迁移|备份|重启|清空|下载|替换|运行|分析|总结|处理|回复|美化|简化|对齐|统一|压缩|翻译|排序|重做|重新\\p{Script=Han}|(?:录|拍|画|截|跑|试)(?:一|两|几|三)(?:段|张|个|遍|下|份|次|幅|版))(?=.)",
  ) &&
  !rx(
    name, "[？?]|吗$|呢$|了没|好了|完了|^.{1,4}得(?:很|挺|真|不错|太|好|还|非常|蛮|可以)|^\\p{Script=Han}{2}(?:的|由|是|在|会|已|都|也|还|就|不|没|和|与)|已|^\\p{Script=Han}{2}(?:了|过)|后[，,]|即|(?:挺好|不错|很好|真好|真棒)(?:的|啊|呀)?$",
  )
}
