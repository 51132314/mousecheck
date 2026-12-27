///|
fn converted(app : String, event : Json, forced~ : String = "") -> Json {
  convert_event({
    "app": Json::string(app),
    "forced": Json::string(forced),
    "event": event,
  })
}

///|
test "each tool's prompt and reply become the common shape" {
  let ask = "> 参考文字：添加导出按钮\n添加搜索按钮"
  let done = "已完成：添加搜索按钮"
  let cases : Array[(String, Json, Json)] = [
    (
      "cursor",
      {
        "conversation_id": "sample",
        "hook_event_name": "beforeSubmitPrompt",
        "prompt": Json::string(ask),
      },
      {
        "conversation_id": "sample",
        "hook_event_name": "afterAgentResponse",
        "text": Json::string(done),
      },
    ),
    (
      "windsurf",
      {
        "trajectory_id": "sample",
        "agent_action_name": "pre_user_prompt",
        "tool_info": { "user_prompt": Json::string(ask) },
      },
      {
        "trajectory_id": "sample",
        "agent_action_name": "post_cascade_response",
        "tool_info": { "response": Json::string(done) },
      },
    ),
    (
      "opencode",
      { "session": "sample", "role": "user", "text": Json::string(ask) },
      { "session": "sample", "role": "assistant", "text": Json::string(done) },
    ),
    (
      "other",
      { "session": "sample", "role": "user", "text": Json::string(ask) },
      { "session": "sample", "role": "assistant", "text": Json::string(done) },
    ),
    (
      "gemini",
      {
        "session_id": "sample",
        "hook_event_name": "BeforeAgent",
        "prompt": Json::string(ask),
      },
      {
        "session_id": "sample",
        "hook_event_name": "AfterAgent",
        "prompt_response": Json::string(done),
      },
    ),
    (
      "claudecode",
      {
        "session_id": "sample",
        "hook_event_name": "UserPromptSubmit",
        "prompt": Json::string(ask),
      },
      {
        "session_id": "sample",
        "hook_event_name": "Stop",
        "last_assistant_message": Json::string(done),
        "stop_hook_active": false,
      },
    ),
  ]
  for c in cases {
    let (app, user, reply) = c
    let u = converted(app, user)
    assert_true(flag(u, "ok"))
    let ue = prop(u, "event")
    assert_true(str(ue, "session_id") == "link/" + app + "/sample")
    inspect(str(ue, "hook_event_name"), content="UserPromptSubmit")
    assert_true(str(ue, "prompt") == ask)
    let r = converted(app, reply)
    assert_true(flag(r, "ok"))
    inspect(str(prop(r, "event"), "hook_event_name"), content="Stop")
    assert_true(str(prop(r, "event"), "last_assistant_message") == done)
  }
  // A forced event name wins over the payload.
  let f = converted(
    "gemini",
    { "session_id": "s1", "prompt": "改标题" },
    forced="BeforeAgent",
  )
  inspect(str(prop(f, "event"), "hook_event_name"), content="UserPromptSubmit")
}

///|
test "copilot and cursor stop details carry the continuation flag" {
  let c = converted("copilot", {
    "sessionId": "s",
    "event": "agentStop",
    "response": "好了",
    "stop_reason": "max_tokens",
  })
  assert_true(flag(prop(c, "event"), "stop_hook_active"))
  let again = converted("copilot", {
    "sessionId": "s",
    "event": "agentStop",
    "response": "好了",
    "stopHookActive": true,
  })
  assert_true(flag(prop(again, "event"), "stop_hook_active"))
  let normal = converted("copilot", {
    "sessionId": "s",
    "event": "agentStop",
    "response": "好了",
    "stop_reason": "end_turn",
  })
  assert_false(flag(prop(normal, "event"), "stop_hook_active"))
  let first = converted("cursor", {
    "conversation_id": "c",
    "hook_event_name": "stop",
    "status": "completed",
    "loop_count": 0,
  })
  let e = prop(first, "event")
  assert_true(flag(first, "ok") && !flag(e, "stop_hook_active"))
  assert_true(
    str(e, "session_id") == "link/cursor/c" && str(e, "cursorStop") == "1",
  )
  inspect(str(e, "last_assistant_message"), content="")
  for loops in [Json::number(1.0), Json::string("2")] {
    let later = converted("cursor", {
      "conversation_id": "c",
      "hook_event_name": "stop",
      "status": "completed",
      "loop_count": loops,
    })
    assert_true(flag(prop(later, "event"), "stop_hook_active"))
  }
  let text = converted("cursor", {
    "conversation_id": "c",
    "hook_event_name": "stop",
    "status": "completed",
    "loop_count": "0",
  })
  assert_false(flag(prop(text, "event"), "stop_hook_active"))
  let aborted = converted("cursor", {
    "conversation_id": "c",
    "hook_event_name": "stop",
    "status": "aborted",
    "loop_count": 0,
  })
  assert_true(flag(prop(aborted, "event"), "stop_hook_active"))
}

///|
test "unknown tools, subagents, odd ids, unknown events and empty text are rejected" {
  let ok : Json = {
    "session_id": "s",
    "hook_event_name": "UserPromptSubmit",
    "prompt": "改标题",
  }
  assert_true(flag(converted("claudecode", ok), "ok"))
  assert_false(flag(converted("codex", ok), "ok"))
  assert_false(flag(converted("ag", ok), "ok"))
  assert_false(
    flag(
      converted("claudecode", {
        "session_id": "s",
        "hook_event_name": "UserPromptSubmit",
        "prompt": "x",
        "agent_id": "a1",
      }),
      "ok",
    ),
  )
  assert_false(
    flag(
      converted("gemini", {
        "session_id": "s",
        "hook_event_name": "BeforeAgent",
        "prompt": "x",
        "agentId": "a1",
      }),
      "ok",
    ),
  )
  assert_false(
    flag(
      converted("claudecode", {
        "session_id": "a b",
        "hook_event_name": "Stop",
        "last_assistant_message": "x",
      }),
      "ok",
    ),
  )
  assert_false(
    flag(
      converted("claudecode", {
        "session_id": "../x",
        "hook_event_name": "Stop",
        "last_assistant_message": "x",
      }),
      "ok",
    ),
  )
  assert_false(
    flag(
      converted("claudecode", {
        "hook_event_name": "Stop",
        "last_assistant_message": "x",
      }),
      "ok",
    ),
  )
  assert_false(
    flag(
      converted("claudecode", {
        "session_id": "s",
        "hook_event_name": "SessionStart",
        "prompt": "x",
      }),
      "ok",
    ),
  )
  assert_false(
    flag(
      converted("claudecode", {
        "session_id": "s",
        "hook_event_name": "Stop",
        "last_assistant_message": "  ",
      }),
      "ok",
    ),
  )
  assert_false(
    flag(
      converted("windsurf", {
        "trajectory_id": "s",
        "agent_action_name": "pre_user_prompt",
        "tool_info": "x",
      }),
      "ok",
    ),
  )
  assert_false(
    flag(convert_event({ "app": "claudecode", "event": "not an object" }), "ok"),
  )
}

///|
test "settings name each tool's events and keep the program path quoted" {
  let exe = "C:\\Test folder\\工具.exe"
  let cfg = fn(app : String) {
    prop(
      bridge_config({ "app": Json::string(app), "exe": Json::string(exe) }),
      "config",
    )
  }
  let hooks = fn(app : String) -> Map[String, Json] {
    match prop(cfg(app), "hooks") {
      Object(m) => m
      _ => Map([])
    }
  }
  inspect(
    hooks("gemini").keys().collect().join(","),
    content="BeforeAgent,AfterAgent",
  )
  inspect(hooks("cursor").keys().collect().length(), content="3")
  inspect(
    hooks("claudecode").keys().collect().join(","),
    content="UserPromptSubmit,Stop",
  )
  assert_true(prop(cfg("cursor"), "version") == Json::number(1.0))
  assert_true(prop(cfg("copilot"), "version") == Json::number(1.0))
  assert_true(prop(cfg("gemini"), "version") == Json::null())
  let stop = cfg("claudecode").stringify()
  assert_true(
    stop.contains(
      "\\\"C:\\\\Test folder\\\\工具.exe\\\" --watch --bridge=claudecode --event=Stop",
    ),
  )
  assert_true(cfg("gemini").stringify().contains("\"timeout\":50000"))
  assert_true(
    cfg("copilot")
    .stringify()
    .contains("& 'C:\\\\Test folder\\\\工具.exe' --watch --bridge=copilot"),
  )
  assert_true(
    str(bridge_config({ "app": "opencode", "exe": "C:\\x.exe" }), "template").contains(
      "const exe = EXE_PATH;",
    ),
  )
  for bad in ["C:\\a&b.exe", "C:\\it's.exe", "C:\\50%.exe", "C:\\a\nb.exe"] {
    assert_true(
      str(bridge_config({ "app": "cursor", "exe": Json::string(bad) }), "error") !=
      "",
    )
    assert_true(
      str(project_config({ "exe": Json::string(bad) }), "error") != "",
    )
  }
  inspect(config_path("copilot"), content=".github\\hooks\\mousecheck.json")
  inspect(
    config_path("claudecode"),
    content=(
      #|.claude\settings.local.json
    ),
  )
}

///|
test "project files run the window on start, prompt and stop" {
  let codex = project_config({ "exe": "C:\\T\\别漏了.exe" }).stringify()
  assert_true(
    codex.contains("\"matcher\":\"startup\"") &&
    codex.contains("commandWindows"),
  )
  assert_true(
    codex.contains("\"timeout\":48") && codex.contains("\"timeout\":12"),
  )
  assert_false(codex.contains("antigravity"))
  let google = project_config({ "google": true, "exe": "C:\\T\\别漏了.exe" })
  let s = google.stringify()
  assert_true(
    s.contains("\"TinyTodo\"") &&
    s.contains("PreInvocation") &&
    s.contains("--antigravity"),
  )
  assert_false(s.contains("commandWindows") || s.contains("matcher"))
}

///|
test "each tool gets the retry answer it understands" {
  let answer = fn(app : String) {
    prop(
      bridge_answer({ "app": Json::string(app), "reason": "retry" }),
      "answer",
    )
  }
  inspect(str(answer("gemini"), "decision"), content="deny")
  inspect(str(answer("cursor"), "followup_message"), content="retry")
  for app in ["other", "claudecode", "copilot", "opencode"] {
    inspect(str(answer(app), "decision"), content="block")
  }
  assert_true(answer("windsurf") == Json::null())
}
