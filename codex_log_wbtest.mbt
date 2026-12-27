///|
fn log_line(fields : Json) -> String {
  fields.stringify()
}

///|
test "codex log lines become prompts and answers of the chosen thread" {
  let sid = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"
  let now = "2026-12-22T13:10:00.000Z"
  let input = log_line({
    "type": "event_msg",
    "timestamp": Json::string(now),
    "payload": {
      "type": "item_completed",
      "turn_id": "msg-1",
      "thread_id": Json::string(sid),
      "item": {
        "type": "UserMessage",
        "content": [
          { "type": "text", "text": "添加搜索按钮" },
          { "type": "image" },
        ],
      },
    },
  })
  let answer = log_line({
    "type": "event_msg",
    "timestamp": Json::string(now),
    "payload": {
      "type": "task_complete",
      "turn_id": "msg-1",
      "last_agent_message": "已完成：添加搜索按钮",
    },
  })
  let read = fn(line : String, who : String, from : String) -> Json {
    prop(
      codex_event({
        "line": Json::string(line),
        "sid": Json::string(who),
        "start": Json::string(from),
        "scope": "C:\\p",
      }),
      "event",
    )
  }
  let u = read(input, sid, now)
  inspect(str(u, "hook_event_name"), content="UserPromptSubmit")
  inspect(str(u, "prompt"), content="添加搜索按钮")
  inspect(str(u, "delivery"), content="follow")
  inspect(str(u, "continued"), content="1")
  inspect(str(u, "turn_id"), content="msg-1")
  inspect(str(u, "scope"), content="C:\\p")
  let a = read(answer, sid, now)
  inspect(str(a, "hook_event_name"), content="Stop")
  inspect(
    str(a, "last_assistant_message"),
    content="已完成：添加搜索按钮",
  )
  // Another thread, text older than the cut-off, and broken lines are skipped.
  assert_true(read(input, "other", now) == Json::null())
  assert_true(read(input, sid, "2026-12-23") == Json::null())
  assert_true(read("{\"type\":\"event_msg\"", sid, now) == Json::null())
  assert_true(
    read(input.replace(old="13:10:00.000Z", new="13:10:00Z"), sid, now) ==
    Json::null(),
  )
  assert_true(
    read(input.replace(old="msg-1", new=""), sid, now) == Json::null(),
  )
  assert_true(
    read(input.replace(old="UserMessage", new="AgentMessage"), sid, now) ==
    Json::null(),
  )
  assert_true(
    read(
      answer.replace(old="已完成：添加搜索按钮", new="  "),
      sid,
      now,
    ) ==
    Json::null(),
  )
  assert_true(
    read(answer.replace(old="task_complete", new="token_count"), sid, now) ==
    Json::null(),
  )
}
