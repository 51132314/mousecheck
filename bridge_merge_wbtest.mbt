///|
fn cfg_of(app : String, exe : String) -> String {
  let r = if app == "codex" || app == "ag" {
    project_config({
      "google": Json::boolean(app == "ag"),
      "exe": Json::string(exe),
    })
  } else {
    bridge_config({ "app": Json::string(app), "exe": Json::string(exe) })
  }
  match r {
    Object(m) =>
      match m.get("config") {
        Some(c) => c.stringify()
        None =>
          str(r, "template").replace(old="EXE_PATH", new="\"" + exe + "\"")
      }
    _ => ""
  }
}

///|
fn role(
  f : (Json) -> Json,
  app : String,
  have : String,
  config : String,
) -> Json {
  f({
    "app": Json::string(app),
    "existing": Json::string(have),
    "config": Json::string(config),
  })
}

///|
fn connected(app : String, have : String, config : String) -> Bool {
  flag(role(bridge_connected, app, have, config), "connected")
}

///|
fn compact(text : String) -> String {
  (@json.parse(text) catch { _ => Json::string("读不懂") }).stringify()
}

///|
test "Claude Code settings keep their permissions, gain the hooks and lose only them" {
  let exe = "C:\\Tools\\别漏了.exe"
  let config = cfg_of("claudecode", exe)
  let have = "{\"permissions\": {\"allow\": [\"Bash(ls)\"]}}"
  let merged = str(role(bridge_merge, "claudecode", have, config), "text")
  inspect(connected("claudecode", have, config), content="false")
  inspect(connected("claudecode", merged, config), content="true")
  inspect(
    @json.parse(merged).stringify().contains("Bash(ls)") &&
    merged.contains("UserPromptSubmit"),
    content="true",
  )
  let gone = role(bridge_unmerge, "claudecode", merged, config)
  inspect(
    compact(str(gone, "text")),
    content=(
      #|{"permissions":{"allow":["Bash(ls)"]}}
    ),
  )
  inspect(
    flag(gone, "empty"),
    content=(
      #|false
    ),
  )
}

///|
test "hooks of other programs stay, in their own groups or mixed with ours" {
  let exe = "C:\\Tools\\别漏了.exe"
  let config = cfg_of("claudecode", exe)
  let have = "{\"hooks\": {\"Stop\": [{\"hooks\": [{\"type\": \"command\", \"command\": \"say done\"}]}]}}"
  let merged = str(role(bridge_merge, "claudecode", have, config), "text")
  inspect(
    compact(str(role(bridge_unmerge, "claudecode", merged, config), "text")),
    content=(
      #|{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"say done"}]}]}}
    ),
  )
  // Someone merged ours into their own group by hand.
  let mixed = "{\"hooks\": {\"Stop\": [{\"hooks\": [{\"type\": \"command\", \"command\": \"say done\"}, {\"type\": \"command\", \"command\": \"\\\"C:\\\\Old\\\\别漏了.exe\\\" --watch --bridge=claudecode --event=Stop\"}]}]}}"
  inspect(
    compact(str(role(bridge_unmerge, "claudecode", mixed, config), "text")),
    content=(
      #|{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"say done"}]}]}}
    ),
  )
}

///|
test "a new file is the configuration; disconnecting it leaves nothing" {
  let exe = "C:\\Tools\\别漏了.exe"
  let out : Array[String] = []
  for
    app in [
      "cursor", "gemini", "copilot", "windsurf", "claudecode", "codex", "ag",
    ] {
    let config = cfg_of(app, exe)
    let made = str(role(bridge_merge, app, "", config), "text")
    let gone = role(bridge_unmerge, app, made, config)
    out.push(
      app +
      " " +
      connected(app, made, config).to_string() +
      " " +
      flag(gone, "empty").to_string(),
    )
  }
  inspect(
    out.join(" | "),
    content=(
      #|cursor true true | gemini true true | copilot true true | windsurf true true | claudecode true true | codex true true | ag true true
    ),
  )
}

///|
test "other settings in a shared file stay when disconnecting" {
  let exe = "C:\\Tools\\别漏了.exe"
  let gemini = cfg_of("gemini", exe)
  let merged = str(
    role(bridge_merge, "gemini", "{\"theme\": \"dark\"}", gemini),
    "text",
  )
  let gone = role(bridge_unmerge, "gemini", merged, gemini)
  inspect(
    compact(str(gone, "text")) + " " + flag(gone, "empty").to_string(),
    content=(
      #|{"theme":"dark"} false
    ),
  )
  let ag = cfg_of("ag", exe)
  let merged = str(
    role(
      bridge_merge, "ag", "{\"Other\": {\"Stop\": [{\"type\": \"command\", \"command\": \"echo hi\"}]}}",
      ag,
    ),
    "text",
  )
  let gone = role(bridge_unmerge, "ag", merged, ag)
  inspect(
    compact(str(gone, "text")) + " " + flag(gone, "empty").to_string(),
    content=(
      #|{"Other":{"Stop":[{"type":"command","command":"echo hi"}]}} false
    ),
  )
}

///|
test "an entry with an old program path is replaced, not doubled" {
  let config = cfg_of("cursor", "C:\\New\\别漏了.exe")
  let old = str(
    role(bridge_merge, "cursor", "", cfg_of("cursor", "D:\\Old\\别漏了.exe")),
    "text",
  )
  inspect(connected("cursor", old, config), content="false")
  let merged = str(role(bridge_merge, "cursor", old, config), "text")
  inspect(
    merged.contains("Old") || !connected("cursor", merged, config),
    content="false",
  )
}

///|
test "OpenCode's plugin is replaced whole; unreadable files are left alone" {
  let config = cfg_of("opencode", "C:\\Tools\\别漏了.exe")
  inspect(
    str(role(bridge_merge, "opencode", "", config), "text") == config,
    content="true",
  )
  inspect(
    str(role(bridge_merge, "opencode", "export const x = 1", config), "error"),
    content=(
      #|这个位置已经有一个同名文件，没有改动。
    ),
  )
  inspect(
    flag(role(bridge_unmerge, "opencode", config, config), "empty"),
    content="true",
  )
  inspect(
    str(
      role(
        bridge_merge,
        "cursor",
        "{ // note\n}",
        cfg_of("cursor", "C:\\T\\别漏了.exe"),
      ),
      "error",
    ),
    content=(
      #|原来的配置文件读不懂（可能写了注释），没有改动。
    ),
  )
}
