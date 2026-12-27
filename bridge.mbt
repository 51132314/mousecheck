///|
/// Connection settings for each coding tool and the conversion of their hook
/// events. C# only reads and writes the files, serialises the settings it is
/// given (so files written by older versions still match byte for byte) and
/// relays the events.
let bridge_apps : Array[String] = [
  "gemini", "cursor", "copilot", "opencode", "windsurf", "other", "claudecode",
]

///|
let unsafe_path = "[&|<>%!\"'$`\\r\\n^]"

///|
/// The words every OpenCode plugin of this program carries.
let plugin_marker : String = "[别漏了·收工核对]"

///|
/// The OpenCode plugin. EXE_PATH is replaced by the JSON-quoted program path.
let opencode_plugin : String = "import { spawn } from \"node:child_process\";\nconst exe = EXE_PATH;\nconst marker=\"[别漏了·收工核对]\";\nfunction emit(session,role,text,session_title=\"\",continued=false) {\n  return new Promise(resolve=>{\n    if(!text || text.length>48000)return resolve(\"\");\n    const child=spawn(exe,[\"--watch\",\"--bridge=opencode\"],{stdio:[\"pipe\",\"pipe\",\"ignore\"],windowsHide:true});\n    let result=\"\";\n    child.stdout.setEncoding(\"utf8\");\n    child.stdout.on(\"data\",chunk=>{if(result.length<12000)result+=chunk;});\n    child.on(\"error\",()=>resolve(\"\"));\n    child.on(\"close\",code=>{\n      try{\n        const r=JSON.parse(result);\n        if(!code&&!continued&&role===\"assistant\"&&r.decision===\"block\"&&typeof r.reason===\"string\"&&r.reason.startsWith(marker)&&r.reason.length<1600)return resolve(r.reason);\n      }catch{}\n      resolve(\"\");\n    });\n    child.stdin.on(\"error\",()=>{});\n    child.stdin.end(JSON.stringify({session,role,text,session_title,stop_hook_active:continued}));\n  });\n}\nexport const Mousecheck = async ({client})=>{\n const pending=new Map(),sent=new Map();\n return {\n  \"chat.message\":async(input,output)=>{\n    const session=input.sessionID;\n    const text=output.parts.filter(p=>p.type===\"text\"&&!p.synthetic&&!p.ignored).map(p=>p.text).join(\"\\n\");\n    if(!session||!text)return;\n    const record={id:output.message.id,continued:text.startsWith(marker),working:false};\n    pending.set(session,record);\n    if(record.continued||input.parentID)return;\n    sent.delete(session);\n    await emit(session,\"user\",text);\n  },\n  event:async({event})=>{\n    const id=event.properties?.sessionID;\n    if([\"session.error\",\"session.deleted\"].includes(event.type)){pending.delete(id);sent.delete(id);return;}\n    if(event.type!==\"session.idle\")return;\n    const turn=pending.get(id);\n    if(!turn||turn.working||!turn.id)return;\n    turn.working=true;\n    try{\n      const path={id};\n      const latest=async()=>{\n        const rows=(await client.session.messages({path,query:{limit:12}})).data;\n        const user=rows.filter(x=>x.info.role===\"user\").pop();\n        const last=rows.filter(x=>x.info.role===\"assistant\").pop();\n        return user?.info.id===turn.id&&last?.info.parentID===turn.id&&!last.info.error&&last.info.finish===\"stop\"?last:null;\n      };\n      const last=await latest();\n      if(!last||pending.get(id)!==turn)return;\n      const info=(await client.session.get({path})).data;\n      if(!info||info.parentID||pending.get(id)!==turn)return;\n      const text=last.parts.filter(p=>p.type===\"text\"&&!p.ignored&&!p.synthetic).map(p=>p.text).join(\"\\n\");\n      const reason=await emit(id,\"assistant\",text,info.title||\"\",turn.continued);\n      if(!reason||turn.continued||sent.get(id)===turn.id||pending.get(id)!==turn)return;\n      if((await latest())?.info.id!==last.info.id||pending.get(id)!==turn)return;\n      sent.set(id,turn.id);\n      const options={path,body:{parts:[{type:\"text\",text:reason}]}};\n      if(typeof client.session.promptAsync===\"function\")await client.session.promptAsync(options);\n      else await client.session.prompt(options);\n    }catch{}finally{if(pending.get(id)===turn)pending.delete(id);}\n  }\n };\n};\n"

///|
fn engine_reply(fields : Map[String, Json]) -> Json {
  fields["engine"] = "mousecheck/moonbit"
  Json::object(fields)
}

///|
/// Hook settings for one tool, or the plugin template for OpenCode.
fn bridge_config(input : Json) -> Json {
  let app = str(input, "app")
  let exe = str(input, "exe")
  if rx(exe, unsafe_path) {
    return engine_reply({
      "error": "请将程序放在不含特殊符号的路径。",
    })
  }
  if app == "opencode" {
    return engine_reply({ "template": Json::string(opencode_plugin) })
  }
  let keys = match app {
    "gemini" => ["BeforeAgent", "AfterAgent"]
    "cursor" => ["beforeSubmitPrompt", "afterAgentResponse", "stop"]
    "windsurf" => ["pre_user_prompt", "post_cascade_response"]
    "copilot" => ["userPromptSubmitted", "agentStop"]
    _ => ["UserPromptSubmit", "Stop"]
  }
  let hooks : Map[String, Json] = Map([])
  for k in keys {
    let tail = " --watch --bridge=" + app + " --event=" + k
    hooks[k] = if app == "copilot" {
      [
        {
          "type": "command",
          "powershell": Json::string("& '" + exe + "'" + tail),
          "timeoutSec": Json::number(50.0),
        },
      ]
    } else if app == "cursor" || app == "windsurf" {
      [{ "command": Json::string("\"" + exe + "\"" + tail) }]
    } else {
      [
        {
          "hooks": [
            {
              "type": "command",
              "command": Json::string("\"" + exe + "\"" + tail),
              "timeout": Json::number(
                if app == "gemini" {
                  50000.0
                } else {
                  50.0
                },
              ),
            },
          ],
        },
      ]
    }
  }
  let root : Map[String, Json] = { "hooks": Json::object(hooks) }
  if app == "cursor" || app == "copilot" {
    root["version"] = Json::number(1.0)
  }
  engine_reply({ "config": Json::object(root) })
}

///|
/// The project hook file for Codex, or for Antigravity when google is set.
fn project_config(input : Json) -> Json {
  let google = flag(input, "google")
  let exe = str(input, "exe")
  if rx(exe, unsafe_path) {
    return engine_reply({
      "error": "请把小窗放在名称不含特殊符号的目录。",
    })
  }
  let command = "powershell.exe -NoProfile -NonInteractive -Command \"& '" +
    exe +
    "' --watch" +
    (if google { " --antigravity" } else { "" }) +
    "\""
  let events : Map[String, Json] = Map([])
  let kinds = if google {
    ["SessionStart", "PreInvocation", "Stop"]
  } else {
    ["SessionStart", "UserPromptSubmit", "Stop"]
  }
  for kind in kinds {
    let action : Map[String, Json] = {
      "type": "command",
      "command": Json::string(command),
      "timeout": Json::number(if kind == "Stop" { 48.0 } else { 12.0 }),
    }
    if google {
      events[kind] = [Json::object(action)]
    } else {
      action["commandWindows"] = Json::string(command)
      let group : Map[String, Json] = { "hooks": [Json::object(action)] }
      if kind == "SessionStart" {
        group["matcher"] = "startup"
      }
      events[kind] = [Json::object(group)]
    }
  }
  let root : Map[String, Json] = Map([])
  root[if google { "TinyTodo" } else { "hooks" }] = Json::object(events)
  engine_reply({ "config": Json::object(root) })
}

///|
/// Where each tool keeps its project hook file, relative to the project.
/// Claude Code's personal project settings are not shared through the
/// repository, which suits a command with a local path.
fn config_path(app : String) -> String {
  match app {
    "claudecode" => ".claude\\settings.local.json"
    "codex" => ".codex\\hooks.json"
    "ag" => ".agents\\hooks.json"
    "gemini" => ".gemini\\settings.json"
    "cursor" => ".cursor\\hooks.json"
    "copilot" => ".github\\hooks\\mousecheck.json"
    "windsurf" => ".windsurf\\hooks.json"
    "opencode" => ".opencode\\plugins\\mousecheck.js"
    _ => ""
  }
}

///|
fn text_field(data : Map[String, Json]?, key : String) -> String {
  match data {
    Some(d) =>
      match d.get(key) {
        Some(String(s)) => s
        _ => ""
      }
    None => ""
  }
}

///|
fn pick_field(data : Map[String, Json]?, keys : Array[String]) -> String {
  for k in keys {
    let v = text_field(data, k)
    if v != "" {
      return v
    }
  }
  ""
}

///|
/// Turn one tool's hook event into the common UserPromptSubmit / Stop shape,
/// with a session id that names the tool. Anything else is rejected.
fn convert_event(input : Json) -> Json {
  let fail = engine_reply({ "ok": false })
  let app = str(input, "app")
  let forced = str(input, "forced")
  let e = match prop(input, "event") {
    Object(m) => m
    _ => return fail
  }
  let event = Some(e)
  if !bridge_apps.contains(app) ||
    text_field(event, "agent_id") != "" ||
    text_field(event, "agentId") != "" {
    return fail
  }
  let id = if app == "cursor" {
    pick_field(event, ["conversation_id", "session_id"])
  } else {
    pick_field(event, [
      "session_id", "sessionId", "conversation_id", "trajectory_id", "cascade_id",
      "session",
    ])
  }
  if !rx(id, "^[a-zA-Z0-9_.:-]{1,140}$") {
    return fail
  }
  let k = if forced != "" {
    forced
  } else {
    pick_field(event, [
      "hook_event_name", "hookEventName", "agent_action_name", "event", "role",
    ])
  }
  if app == "cursor" && k == "stop" {
    let finished = text_field(event, "status") == "completed" &&
      (match e.get("loop_count") {
        Some(Number(n, ..)) => n == 0.0
        Some(String(s)) => rx(s.trim().to_owned(), "^[+-]?0+$")
        _ => false
      })
    e["session_id"] = Json::string("link/cursor/" + id)
    e["hook_event_name"] = "Stop"
    e["cursorStop"] = "1"
    e["last_assistant_message"] = ""
    e["stop_hook_active"] = Json::boolean(!finished)
    return engine_reply({ "ok": true, "event": Json::object(e) })
  }
  if app == "copilot" &&
    (
      e.get("stopHookActive") is Some(True) ||
      (
        text_field(event, "stop_reason") != "" &&
        text_field(event, "stop_reason") != "end_turn"
      )
    ) {
    e["stop_hook_active"] = true
  }
  let user = [
    "UserPromptSubmit", "userPromptSubmitted", "BeforeAgent", "beforeSubmitPrompt",
    "pre_user_prompt", "user",
  ].contains(k)
  if !user &&
    ![
      "Stop", "agentStop", "AfterAgent", "afterAgentResponse", "post_cascade_response",
      "assistant",
    ].contains(k) {
    return fail
  }
  let data = match e.get("tool_info") {
    Some(Object(m)) => Some(m)
    Some(_) => None
    None => event
  }
  let value = if user {
    pick_field(data, ["prompt", "user_prompt", "text", "content"])
  } else {
    pick_field(data, [
      "last_assistant_message", "prompt_response", "response", "text", "content",
    ])
  }
  if value.trim() == "" {
    return fail
  }
  e["session_id"] = Json::string("link/" + app + "/" + id)
  e["hook_event_name"] = Json::string(
    if user {
      "UserPromptSubmit"
    } else {
      "Stop"
    },
  )
  e[if user { "prompt" } else { "last_assistant_message" }] = Json::string(
    value,
  )
  engine_reply({ "ok": true, "event": Json::object(e) })
}

///|
/// How each tool expects to be asked for one more turn.
fn bridge_answer(input : Json) -> Json {
  let reason = Json::string(str(input, "reason"))
  let answer : Json = match str(input, "app") {
    "gemini" => { "decision": "deny", "reason": reason }
    "cursor" => { "followup_message": reason }
    "other" | "claudecode" | "copilot" | "opencode" =>
      { "decision": "block", "reason": reason }
    _ => Json::null()
  }
  engine_reply({ "answer": answer })
}

///|
/// A command this program put into a hook file: it runs the program with
/// --watch (「"C:\\…\\别漏了.exe" --watch --bridge=cursor」, 「& 'C:\\…\\别漏了.exe'
/// --watch"」). Other programs' hooks never match.
fn our_command(s : String) -> Bool {
  rx(s, "\\.exe[\"'] --watch(?: --bridge=| --antigravity|\")")
}

///|
fn command_strings(j : Json, out : Array[String]) -> Unit {
  match j {
    String(s) => if our_command(s) { out.push(s) }
    Array(a) =>
      for x in a {
        command_strings(x, out)
      }
    Object(m) =>
      for _, v in m {
        command_strings(v, out)
      }
    _ => ()
  }
}

///|
/// The existing file with this program's entries added. Everything already
/// there stays; entries of this program with an old path are replaced. None
/// when the file's shape does not fit (a list where settings are expected).
fn merge_hooks(have : Json, ours : Json) -> Json? {
  match (have, ours) {
    (Object(h), Object(o)) => {
      let out : Map[String, Json] = Map([])
      for k, v in h {
        out[k] = v
      }
      for k, v in o {
        match h.get(k) {
          Some(hv) =>
            match merge_hooks(hv, v) {
              Some(m) => out[k] = m
              None => return None
            }
          None => out[k] = v
        }
      }
      Some(Json::object(out))
    }
    (Array(h), Array(o)) => {
      let kept : Array[Json] = []
      for x in h {
        match strip_ours(x, true) {
          Some(y) => if !o.contains(y) { kept.push(y) }
          None => ()
        }
      }
      for x in o {
        kept.push(x)
      }
      Some(Json::array(kept))
    }
    (Object(_), _) | (Array(_), _) => None
    (_, Object(_)) | (_, Array(_)) => None
    _ => Some(have)
  }
}

///|
/// The value without this program's entries: a command entry of ours goes
/// whole, and a group in a list that held only ours goes with it. None when
/// nothing of the value is left.
fn strip_ours(j : Json, in_list : Bool) -> Json? {
  match j {
    Object(m) => {
      for _, v in m {
        if v is String(s) && our_command(s) {
          return None
        }
      }
      let out : Map[String, Json] = Map([])
      let mut emptied = false
      for k, v in m {
        match strip_ours(v, false) {
          Some(nv) => {
            let gone = match (v, nv) {
              (Array(a), Array(b)) => !a.is_empty() && b.is_empty()
              (Object(a), Object(b)) => !a.is_empty() && b.is_empty()
              _ => false
            }
            if gone {
              emptied = true
            } else {
              out[k] = nv
            }
          }
          None => emptied = true
        }
      }
      // 「{"matcher": "startup", "hooks": [ours]}」 held only our hook.
      let wrapper = in_list &&
        emptied &&
        out.values().all(fn(v) { !(v is Array(_)) && !(v is Object(_)) })
      if wrapper {
        None
      } else {
        Some(Json::object(out))
      }
    }
    Array(a) => {
      let out : Array[Json] = []
      for x in a {
        match strip_ours(x, true) {
          Some(y) => out.push(y)
          None => ()
        }
      }
      Some(Json::array(out))
    }
    _ => Some(j)
  }
}

///|
fn pretty(j : Json) -> String {
  j.stringify(indent=2) + "\n"
}

///|
/// Connecting a project whose tool file may already exist: the text to
/// write. The OpenCode plugin is a file of its own, replaced whole.
fn bridge_merge(input : Json) -> Json {
  let app = str(input, "app")
  let have = str(input, "existing")
  let config = str(input, "config")
  if app == "opencode" {
    return if have.trim() == "" || have.contains(plugin_marker) {
      engine_reply({ "text": Json::string(config) })
    } else {
      engine_reply({
        "error": "这个位置已经有一个同名文件，没有改动。",
      })
    }
  }
  let ours = @json.parse(config) catch {
    _ => return engine_reply({ "error": "接入配置有误。" })
  }
  if have.trim() == "" {
    return engine_reply({ "text": Json::string(pretty(ours)) })
  }
  let parsed = @json.parse(have) catch {
    _ =>
      return engine_reply({
        "error": "原来的配置文件读不懂（可能写了注释），没有改动。",
      })
  }
  match merge_hooks(parsed, ours) {
    Some(m) => engine_reply({ "text": Json::string(pretty(m)) })
    None =>
      engine_reply({
        "error": "原来的配置文件格式和预期不一样，没有改动。",
      })
  }
}

///|
/// Disconnecting: the text left once this program's entries are gone, and
/// whether nothing else is left (then the file goes).
fn bridge_unmerge(input : Json) -> Json {
  let app = str(input, "app")
  let have = str(input, "existing")
  let config = str(input, "config")
  if app == "opencode" {
    return engine_reply({
      "text": "",
      "empty": Json::boolean(have.contains(plugin_marker)),
    })
  }
  let parsed = @json.parse(have) catch {
    _ =>
      return engine_reply({
        "error": "原来的配置文件读不懂（可能写了注释），没有改动。",
      })
  }
  let ours = @json.parse(config) catch { _ => Json::object(Map([])) }
  let left = match strip_ours(parsed, false) {
    Some(j) => j
    None => Json::object(Map([]))
  }
  // Only what this program wrote itself is left, such as 「"version": 1」.
  let empty = match (left, ours) {
    (Object(l), Object(o)) =>
      l
      .iter()
      .all(fn(kv) {
        o.get(kv.0) == Some(kv.1) && !(kv.1 is Object(_)) && !(kv.1 is Array(_))
      })
    _ => false
  }
  engine_reply({
    "text": Json::string(pretty(left)),
    "empty": Json::boolean(empty),
  })
}

///|
/// Whether the project is connected now: every command of this program's
/// current configuration is in the file.
fn bridge_connected(input : Json) -> Json {
  let app = str(input, "app")
  let have = str(input, "existing")
  let config = str(input, "config")
  if app == "opencode" {
    return engine_reply({ "connected": Json::boolean(have == config) })
  }
  let ours : Array[String] = []
  let found : Array[String] = []
  let want = @json.parse(config) catch { _ => Json::null() }
  let got = @json.parse(have) catch { _ => Json::null() }
  command_strings(want, ours)
  command_strings(got, found)
  engine_reply({
    "connected": Json::boolean(
      !ours.is_empty() && ours.all(fn(c) { found.contains(c) }),
    ),
  })
}
