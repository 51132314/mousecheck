///|
fn recent_of(kind : String, texts : Array[String]) -> String {
  let r = recent_projects({
    "kind": Json::string(kind),
    "texts": Json::array(texts.map(Json::string)),
  })
  match prop(r, "paths") {
    Array(a) =>
      a
      .map(fn(x) {
        match x {
          String(s) => s
          _ => ""
        }
      })
      .join(" | ")
    _ => ""
  }
}

///|
test "recent projects from Claude Code, Codex and VS Code family records" {
  inspect(
    recent_of("claude", [
      "{\"projects\": {\"C:/Users/me/site\": {\"allowedTools\": []}, \"D:\\\\work\\\\app\\\\\": {}, \"/home/me/x\": {}}}",
    ]),
    content=(
      #|C:\Users\me\site | D:\work\app
    ),
  )
  inspect(
    recent_of("codex", [
      "{\"type\":\"session_meta\",\"payload\":{\"id\":\"a\",\"cwd\":\"C:\\\\Users\\\\me\\\\网站\"}}",
      "{\"type\":\"session_meta\",\"payload\":{\"cwd\":\"c:\\\\users\\\\me\\\\网站\"}}",
      "not json",
    ]),
    content=(
      #|C:\Users\me\网站
    ),
  )
  inspect(
    recent_of("vscode", [
      "{\"windowsState\":{\"lastActiveWindow\":{\"folder\":\"file:///c%3A/Users/me/%E6%88%91%E7%9A%84%E7%BD%91%E7%AB%99\"}},\"backupWorkspaces\":{\"workspaces\":[{\"configURIPath\":\"file:///c%3A/x/a.code-workspace\"}],\"folders\":[{\"folderUri\":\"file:///d%3A/game\"}]}}",
    ]),
    content=(
      #|c:\Users\me\我的网站 | d:\game
    ),
  )
}
