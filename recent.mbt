///|
/// Folders a coding tool says it opened recently, read on this computer from
/// the tool's own records and passed in by the window as text:
///   claude: Claude Code's ~/.claude.json, whose "projects" are keyed by path;
///   codex:  the first line of each recent Codex session record (its cwd);
///   vscode: storage.json of VS Code, Cursor, Windsurf or Antigravity, which
///           names opened folders as file:/// addresses.
/// Returns Windows paths, newest first where the record tells, at most 20.
/// The window keeps only folders that exist.
fn recent_projects(input : Json) -> Json {
  let kind = str(input, "kind")
  let out : Array[String] = []
  let push = fn(p : String) {
    let w = windows_folder(p)
    if w != "" && !out.any(fn(x) { x.to_lower() == w.to_lower() }) {
      out.push(w)
    }
  }
  for t in strings(input, "texts") {
    match kind {
      "claude" => {
        let j = @json.parse(t) catch { _ => continue }
        match prop(j, "projects") {
          Object(m) =>
            for k, _ in m {
              push(k)
            }
          _ => ()
        }
      }
      "codex" => {
        let j = @json.parse(t) catch { _ => continue }
        match key_string(j, "cwd") {
          Some(p) => push(p)
          None => ()
        }
      }
      "vscode" =>
        for u in all_matches(t, "file:///[^\"'\\s]+") {
          push(uri_decode(u[8:].to_owned()))
        }
      _ => ()
    }
  }
  let end = if out.length() > 20 { 20 } else { out.length() }
  engine_reply({ "paths": Json::array(out[:end].to_owned().map(Json::string)) })
}

///|
/// The first string value under a key, anywhere in the value.
fn key_string(j : Json, key : String) -> String? {
  match j {
    Object(m) => {
      match m.get(key) {
        Some(String(s)) => return Some(s)
        _ => ()
      }
      for _, v in m {
        match key_string(v, key) {
          Some(s) => return Some(s)
          None => ()
        }
      }
      None
    }
    Array(a) => {
      for v in a {
        match key_string(v, key) {
          Some(s) => return Some(s)
          None => ()
        }
      }
      None
    }
    _ => None
  }
}

///|
/// 「c:/Users/me/site」「C:\\Users\\me\\site\\」 → 「c:\\Users\\me\\site」. "" for
/// anything that is not a folder on a drive or a share, and for workspace
/// files.
fn windows_folder(p : String) -> String {
  let t = sub(p.trim().to_owned().replace_all(old="/", new="\\"), "\\\\+$", "")
  if rx(t, "\\.code-workspace$") ||
    !rx(t, "^(?:[A-Za-z]:\\\\[^\\\\]|\\\\\\\\[^\\\\]+\\\\)") {
    ""
  } else {
    t
  }
}

///|
extern "js" fn uri_decode(s : String) -> String =
  #| (s) => { try { return decodeURIComponent(s) } catch (e) { return s } }
