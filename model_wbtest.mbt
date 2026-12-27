///|
fn parsed(s : String) -> Json {
  @json.parse(s) catch {
    _ => Json::null()
  }
}

///|
test "secrets are masked before text leaves the computer" {
  let masked = scrub("password=abc123 token:bb22 sk-notarealsecret1122")
  assert_false(masked.contains("abc123") || masked.contains("bb22"))
  assert_false(masked.contains("notareal"))
  assert_false(scrub("Bearer aaaaaaa").contains("aaaaaaa"))
  assert_false(scrub("api_key = \"zz99yy\"").contains("zz99yy"))
  let pem = scrub(
    "看这个 -----BEGIN RSA PRIVATE KEY-----\nAAAA\n-----END RSA PRIVATE KEY----- 好了",
  )
  assert_false(pem.contains("AAAA"))
  assert_true(pem.has_prefix("看这个") && pem.has_suffix("好了"))
  inspect(scrub("把标题改成蓝色"), content="把标题改成蓝色")
  inspect(scrub(""), content="")
}

///|
test "review data masks texts and adds the completion check only for replies" {
  let tasks : Json = [
    {
      "id": "a",
      "title": "改标题 token=t0p",
      "locked": false,
      "follow": true,
    },
    { "id": "b", "title": "加按钮", "locked": false, "follow": false },
  ]
  let reply = model_data({
    "user": false,
    "currentTask": "a",
    "tasks": tasks,
    "previous": "用户 password=pw1",
    "current": "已改好",
    "guide": "自定义提示",
  })
  let data = parsed(str(reply, "data"))
  inspect(str(data, "role"), content="assistant")
  inspect(str(data, "currentTask"), content="a")
  assert_false(str(data, "previous").contains("pw1"))
  let rows = array_field(data, "tasks")
  assert_false(str(rows[0], "title").contains("t0p"))
  assert_true(
    str(rows[0], "check") == review_check && str(rows[1], "check") == "",
  )
  assert_false(flag(rows[1], "follow"))
  // The local provider gets the same data with the prompt inside it.
  inspect(
    str(parsed(str(reply, "provider")), "fullGuide"),
    content="自定义提示",
  )
  assert_false(str(reply, "data").contains("fullGuide"))
  let user = parsed(
    str(
      model_data({ "user": true, "currentTask": "a", "tasks": tasks }),
      "data",
    ),
  )
  inspect(str(user, "role"), content="user")
  inspect(str(user, "currentTask"), content="")
  assert_true(array_field(user, "tasks").every(fn(t) { str(t, "check") == "" }))
  let custom = parsed(
    str(model_data({ "user": false, "custom": true, "tasks": tasks }), "data"),
  )
  assert_true(
    array_field(custom, "tasks").every(fn(t) { str(t, "check") == "" }),
  )
}

///|
test "request bodies follow each provider and keep a blank custom prompt blank" {
  let body = fn(input : Json) { parsed(str(model_request(input), "body")) }
  let deepseek = body({ "kind": 0, "model": "m", "data": "{}" })
  let system = array_field(deepseek, "messages")[0]
  assert_true(str(system, "content") == default_guide)
  inspect(str(array_field(deepseek, "messages")[1], "content"), content="{}")
  assert_true(prop(deepseek, "thinking") != Json::null())
  assert_true(prop(deepseek, "max_tokens") == Json::number(1800.0))
  assert_true(prop(deepseek, "response_format") != Json::null())
  let openai = body({ "kind": 1, "model": "m", "data": "{}", "guide": "" })
  inspect(str(array_field(openai, "messages")[0], "content"), content="")
  assert_true(prop(openai, "max_completion_tokens") == Json::number(3600.0))
  assert_true(prop(openai, "thinking") == Json::null())
  let ollama = body({
    "kind": 3,
    "model": "m",
    "data": "{}",
    "guide": "只看标题",
  })
  inspect(
    str(array_field(ollama, "messages")[0], "content"),
    content="只看标题",
  )
  assert_true(prop(ollama, "response_format") == Json::null())
  assert_false(flag(ollama, "stream", fallback=true))
}

///|
test "only a task list in the agreed shape is accepted from the model" {
  let reply = fn(content : String) -> Json {
    let envelope : Json = {
      "choices": [{ "message": { "content": Json::string(content) } }],
    }
    model_reply({ "envelope": Json::string(envelope.stringify()) })
  }
  let good = reply(
    "```json\n{\"changes\":[{\"action\":\"done\",\"id\":\"a\",\"quote\":\"已改好\"}],\"review\":\"allow\"}\n```",
  )
  assert_true(flag(good, "ok"))
  assert_true(
    str(good, "result").has_prefix("{") && str(good, "result").has_suffix("}"),
  )
  for
    bad in [
      "{\"changes\":[],\"review\":\"maybe\"}", "{\"changes\":{},\"review\":\"allow\"}",
      "{\"changes\":[{\"action\":\"delete\",\"quote\":\"x\"}],\"review\":\"allow\"}",
      "{\"changes\":[{\"action\":\"add\",\"quote\":1}],\"review\":\"allow\"}", "{\"changes\":[\"add\"],\"review\":\"allow\"}",
      "不是 JSON",
    ] {
    assert_false(flag(reply(bad), "ok"))
  }
  let many = Json::array(
    Array::make(51, ({ "action": "add", "quote": "q" } : Json)),
  )
  let crowd : Json = { "changes": many, "review": "allow" }
  assert_false(flag(reply(crowd.stringify()), "ok"))
  assert_false(flag(model_reply({ "envelope": "{\"choices\":[]}" }), "ok"))
  assert_false(flag(model_reply({ "envelope": "oops" }), "ok"))
}
