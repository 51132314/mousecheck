///|
fn pick_chat(input : Json) -> String {
  str(select_chat(input), "sid")
}

///|
test "titles are cleaned before matching" {
  inspect(clean_caption("  报表   整理 "), content="报表 整理")
  for
    bad in [
      "", "   ", "a", "新对话", "new chat", "Cursor", "终端\u{7}", "token=abc12345",
    ] {
    inspect(clean_caption(bad), content="")
  }
  inspect(clean_caption("x".repeat(151)), content="")
  inspect(term_title("⠙ 旅行 | folder"), content="旅行")
  inspect(term_title("旅行"), content="旅行")
  let parts = caption_parts("Gemini CLI - 报表整理")
  assert_true(parts.contains("报表整理") && parts.contains("Gemini CLI"))
  assert_true(caption_parts("Chat: 添加搜索").contains("添加搜索"))
  inspect(host_key("WindowsTerminal"), content="terminal")
  inspect(host_key("Code - Insiders"), content="copilot")
  inspect(host_key("notepad"), content="")
}

///|
test "codex names must be unique and from the right kind of window" {
  let labels : Json = {
    "a": ["旅行", "Codex Desktop", "unique"],
    "b": ["报表", "codex-tui", "unique"],
    "c": ["共享", "Codex Desktop", "shared"],
  }
  inspect(resolve_name("旅行", false, labels), content="a")
  inspect(resolve_name("共享", false, labels), content="")
  inspect(resolve_name("报表", true, labels), content="b")
  inspect(resolve_name("报表", false, labels), content="")
  inspect(resolve_name("旅行", true, labels), content="")
  let codex = fn(names : Json) -> Json {
    select_chat({
      "process": "Codex",
      "labels": labels,
      "targets": [],
      "names": names,
    })
  }
  inspect(str(codex([" 旅行 "]), "sid"), content="a")
  inspect(str(codex(["旅行", "共享"]), "sid"), content="")
  inspect(
    str(select_chat({ "process": "ChatGPT", "labels": labels }), "next"),
    content="codex",
  )
}

///|
test "every editor and terminal follows the selected conversation by title or id" {
  for key in ["ag", "cursor", "windsurf", "copilot", "gemini", "opencode"] {
    let process = match key {
      "ag" => "Antigravity"
      "copilot" => "Code"
      "gemini" => "WindowsTerminal"
      k => k
    }
    let sid = fn(id : String) -> String {
      if key == "ag" {
        "google/" + id
      } else {
        "link/" + key + "/" + id
      }
    }
    let a = sid("12345678")
    let b = sid("abcdef90")
    let rows : Json = [
      { "sid": Json::string(a), "caption": "报表整理", "allowed": true },
      { "sid": Json::string(b), "caption": "添加搜索", "allowed": true },
    ]
    let chat = fn(title : String, labels : Array[String]) -> String {
      if process == "WindowsTerminal" {
        pick_chat({
          "process": Json::string(process),
          "title": Json::string(title),
          "targets": rows,
        })
      } else {
        pick_chat({
          "process": Json::string(process),
          "title": Json::string(title),
          "targets": rows,
          "items": Json::array(
            labels.map(fn(l) {
              {
                "cls": "chat-tab",
                "name": Json::string(l),
                "aid": "",
                "tab": true,
              }
            }),
          ),
        })
      }
    }
    assert_true(chat("报表整理 - Project", []) == a)
    if process != "WindowsTerminal" {
      assert_true(chat("x", ["添加搜索"]) == b)
      assert_true(chat("x", ["报表整理", "添加搜索"]) == "")
      assert_true(chat("x", ["session:12345678"]) == a)
      assert_true(chat("x", ["session:A12345678"]) == "")
      assert_true(chat("x", ["chat-unknown"]) == "")
    }
    // An unknown window never matches.
    assert_true(
      pick_chat({
        "process": "notepad",
        "title": "添加搜索",
        "targets": rows,
      }) ==
      "",
    )
  }
  // Editors ask for their selected elements first, but only when worth it.
  let one : Json = [
    { "sid": "link/cursor/12345678", "caption": "报表整理" },
  ]
  inspect(
    str(select_chat({ "process": "Cursor", "targets": one }), "next"),
    content="editor",
  )
  inspect(
    str(select_chat({ "process": "Code", "targets": one }), "next"),
    content="",
  )
  // Elements that are not chat-like and not tabs are ignored.
  let ignored = select_chat({
    "process": "Cursor",
    "title": "x",
    "targets": one,
    "items": [
      { "cls": "toolbar", "name": "报表整理", "aid": "", "tab": false },
    ],
  })
  inspect(str(ignored, "sid"), content="")
}

///|
test "paused, duplicate and plain conversations are never picked" {
  let rows : Json = [
    {
      "sid": "link/cursor/12345678",
      "caption": "报表整理",
      "allowed": true,
    },
    {
      "sid": "link/cursor/abcdef90",
      "caption": "添加搜索",
      "allowed": false,
    },
    {
      "sid": "link/cursor/99999999",
      "caption": "报表整理",
      "allowed": true,
    },
    { "sid": "1f7c0f2e-0000-4000-8000-000000000000", "caption": "添加搜索" },
    { "sid": "link/other/77777777", "caption": "添加搜索" },
  ]
  let chat = fn(label : String) -> String {
    pick_chat({
      "process": "Cursor",
      "title": "x",
      "targets": rows,
      "items": [
        { "cls": "chat", "name": Json::string(label), "aid": "", "tab": false },
      ],
    })
  }
  inspect(chat("添加搜索"), content="")
  inspect(chat("报表整理"), content="")
  inspect(
    caption_role({ "text": "  New Chat " })
    .stringify()
    .contains("\"caption\":\"\""),
    content="true",
  )
  inspect(
    str(caption_role({ "text": "旅行  计划" }), "caption"),
    content="旅行 计划",
  )
}

///|
test "a conversation is called Codex only with evidence, otherwise unknown" {
  let label = fn(input : Json) { str(source_label(input), "label") }
  let plain = "1f7c0f2e-0000-4000-8000-000000000000"
  inspect(label({ "sid": Json::string(plain) }), content="未知")
  inspect(
    label({ "sid": Json::string(plain), "ticket": true }),
    content="Codex",
  )
  inspect(
    label({ "sid": Json::string(plain), "indexed": "codex-tui" }),
    content="Codex",
  )
  inspect(
    label({ "sid": Json::string(plain), "indexed": "Codex Desktop" }),
    content="Codex",
  )
  inspect(
    label({ "sid": Json::string(plain), "indexed": "Gemini" }),
    content="未知",
  )
  inspect(label({ "sid": "" }), content="手动添加")
  inspect(label({ "sid": "google/abc" }), content="Antigravity")
  inspect(
    label({ "sid": "x", "platform": "Antigravity" }),
    content="Antigravity",
  )
  inspect(label({ "sid": "link/claudecode/s1" }), content="Claude Code")
  inspect(
    label({ "sid": "link/other/s1", "ticket": true }),
    content="通用接入",
  )
  inspect(label({ "sid": "link/copilot/s1" }), content="VS Code Copilot")
  inspect(label({ "sid": "link/unknown/s1" }), content="未知")
}

///|
test "your own source and title come first, then the automatic rules" {
  let plain = "1f7c0f2e-0000-4000-8000-0000000abcde"
  let label = fn(extra : Map[String, Json]) -> Json {
    if !extra.contains("sid") {
      extra["sid"] = Json::string(plain)
    }
    chat_label(Json::object(extra))
  }
  let auto = label({
    "firstTitle": "把首页标题改成深绿色并居中",
    "order": 2,
  })
  inspect(str(auto, "source"), content="未知")
  inspect(str(auto, "title"), content="把首页标题改成深绿色…")
  inspect(
    str(auto, "heading"),
    content="未知 2  ·  把首页标题改成深绿色…",
  )
  let mine = label({
    "customSource": "Claude Code",
    "customTitle": "  黑客松  收尾 ",
    "firstTitle": "x",
  })
  inspect(str(mine, "source"), content="Claude Code")
  inspect(str(mine, "title"), content="黑客松 收尾")
  inspect(str(mine, "heading"), content="Claude Code · 黑客松 收尾")
  inspect(str(mine, "brief"), content="Claude · 黑客松 收尾")
  inspect(
    str(label({ "sid": "link/copilot/s1", "caption": "修复登录" }), "brief"),
    content="Copilot · 修复登录",
  )
  inspect(
    str(label({ "sid": "link/gemini/s1", "order": 4 }), "brief"),
    content="Gemini 4  ·  新对话",
  )
  inspect(
    str(label({ "sid": "google/x", "caption": "布局" }), "brief"),
    content="Antigravity · 布局",
  )
  let source_only = label({
    "customSource": "Cursor",
    "caption": "报表整理",
  })
  inspect(str(source_only, "heading"), content="Cursor · 报表整理")
  let bogus = label({ "customSource": "Notepad", "ticket": true })
  inspect(str(bogus, "source"), content="Codex")
  let indexed = label({
    "indexed": "codex-tui",
    "indexName": "旅行",
    "indexShared": true,
  })
  inspect(str(indexed, "title"), content="旅行 · abcde")
  let fresh = label({ "order": 3 })
  inspect(str(fresh, "title"), content="未知 3  ·  新对话")
  let kept = label({ "alias": "旧名字", "firstTitle": "新的第一条" })
  inspect(str(kept, "title"), content="旧名字")
  inspect(str(label({ "sid": "" }), "heading"), content="手动添加")
  assert_true(
    strings(auto, "choices").contains("未知") &&
    strings(auto, "choices")[0] == "",
  )
  assert_true(flag(group_options("x", false, false, true, ""), "canRename"))
  assert_false(flag(group_options("", false, false, true, ""), "canRename"))
}
