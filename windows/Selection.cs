using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Windows.Automation;
partial class Tiny {
    Dictionary<string,string[]> names=new Dictionary<string,string[]>();
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hwnd,out int id);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetWindowText(IntPtr hwnd,StringBuilder buf,int count);
    static string TermTitle(string t){
        return Regex.Replace(t.Split(new[]{" | "},StringSplitOptions.None)[0],@"^[\u2800-\u28ff]\s*","").Trim();
    }
    static string ResolveName(string title,bool term,Dictionary<string,string[]> labels){
        var hits=labels.Where(x=>x.Value.Length==3&&x.Value[0]==title&&(x.Value[1]=="Codex"||(x.Value[1]=="codex-tui")==term)&&x.Value[2]=="unique").ToList();
        return hits.Count==1?hits[0].Key:"";
    }
// Only match known labels for a connected source, never scan chat bodies.
    sealed class Target {
        public string sid,key,id,title,original,task;
        public bool allowed;
    }
    readonly Dictionary<string,string> captions=new Dictionary<string,string>();
    static string CleanCaption(string value,bool mask=true){
        if(String.IsNullOrWhiteSpace(value)||value.Length>150||value.Any(Char.IsControl))return "";
        var t=Regex.Replace(value.Trim(),@"\s+"," ");
        if(t.Length<2||(mask&&Scrub(t)!=t)||Regex.IsMatch(t,@"^(?:New (?:Chat|Session|Conversation)|新对话|新会话|新聊天|Chat|Agent|Gemini|OpenCode|Copilot|Cursor|Windsurf|Antigravity|Terminal|PowerShell|对话|聊天)$",RegexOptions.IgnoreCase))return "";
        return t;
    }
    static string HostKey(string process){
        switch(process.ToLowerInvariant()){
            case "antigravity":case "antigravity-insiders":return "ag";
            case "cursor":case "cursor-insiders":return "cursor";
            case "windsurf":case "windsurf - next":return "windsurf";
            case "code":case "code - insiders":return "copilot";
            case "opencode":case "opencode desktop":return "opencode";
            case "windowsterminal":case "windowsterminalpreview":return "terminal";
            default:return "";
        }
    }
    static bool AcceptHost(string host,string key){
        return host!=""&&(host==key||(host=="terminal"&&(key=="gemini"||key=="opencode"||key=="ag")));
    }
    Target[] Snapshot(){
        var rows=new List<Target>();
        foreach(var sid in sessions.Concat(items.Select(a=>a.session)).Distinct()){
            if(!sid.StartsWith("google/")&&!sid.StartsWith("link/"))continue;
            string key=sid.StartsWith("google/")?"ag":sid.Split('/')[1],name;
            if(!new[]{"cursor","opencode","windsurf","copilot","gemini","ag"}.Contains(key))continue;
            var first=items.FirstOrDefault(a=>!a.removed&&a.session==sid&&!a.manual);
            captions.TryGetValue(sid,out name);
            rows.Add(new Target{sid=sid,key=key,id=sid.Substring(sid.LastIndexOf('/')+1),title=CleanCaption(name),
                original=first==null?"":CleanCaption(first.original),task=first==null?"":CleanCaption(first.title),
                allowed=!paused.Contains(sid)&&!hiddenGroups.Contains(sid)&&!awaitNew.Contains(sid)});
        }
        return rows.ToArray();
    }
    static string MatchTarget(string host,Target[] source,IEnumerable<string> labels){
        var hits=new HashSet<string>();
        foreach(string raw in labels){
            string text=CleanCaption(raw);if(text=="")continue;
            foreach(var t in source){
                if(!AcceptHost(host,t.key))continue;
                if(text==t.title||text==t.original||text==t.task||
                    (t.id.Length>=8&&Regex.IsMatch(text,@"(?<![\w-])"+Regex.Escape(t.id)+@"(?![\w-])")))hits.Add(t.sid);
            }
        }
        return hits.Count==1&&source.Any(t=>t.allowed&&hits.Contains(t.sid))?hits.First():"";
    }
    static IEnumerable<string> CaptionParts(string title){
        yield return title;
        string clean=Regex.Replace(title.Trim(),@"^[\u2800-\u28ff]\s*","");
        var parts=Regex.Split(clean,@"\s+(?:[-—–|·])\s+");
        yield return parts[0];
        if(parts.Length>1&&Regex.IsMatch(parts[0],@"^(?:Gemini(?: CLI)?|OpenCode|Antigravity|Cursor|Windsurf|Copilot|Chat)$",RegexOptions.IgnoreCase))yield return parts[1];
        yield return Regex.Replace(clean,@"^(?:Gemini(?: CLI)?|OpenCode|Antigravity|Cursor|Windsurf|Copilot|Chat)\s*[:：]\s*","",RegexOptions.IgnoreCase);
    }
    static string InEditor(IntPtr hwnd,string host,Target[] rows,string title){
        if(!rows.Any(t=>AcceptHost(host,t.key)))return "";
        if(host=="terminal")return MatchTarget(host,rows,CaptionParts(title));
        var win=AutomationElement.FromHandle(hwnd);
        var active=new OrCondition(new PropertyCondition(SelectionItemPattern.IsSelectedProperty,true),
            new PropertyCondition(AutomationElement.HasKeyboardFocusProperty,true));
        var kind=new OrCondition(new PropertyCondition(AutomationElement.ControlTypeProperty,ControlType.TabItem),
            new PropertyCondition(AutomationElement.ControlTypeProperty,ControlType.ListItem),
            new PropertyCondition(AutomationElement.ControlTypeProperty,ControlType.TreeItem),
            new PropertyCondition(AutomationElement.ControlTypeProperty,ControlType.Button));
        var matches=win.FindAll(TreeScope.Descendants,new AndCondition(active,kind,new PropertyCondition(AutomationElement.IsOffscreenProperty,false)));
        var selected=new List<string>();
        foreach(AutomationElement item in matches){
            string cls=item.Current.ClassName??"";
            if(!Regex.IsMatch(cls,@"chat|conversation|session|agent|composer|thread|cascade",RegexOptions.IgnoreCase)&&
                item.Current.ControlType!=ControlType.TabItem)continue;
            string label=item.Current.Name;
            if(label.Length>150)continue;
            selected.AddRange(CaptionParts(label));selected.Add(item.Current.AutomationId);
        }
        return MatchTarget(host,rows,selected.Count>0?selected:CaptionParts(title));
    }
    static void TestSelection(){
        foreach(string key in new[]{"ag","cursor","windsurf","copilot","gemini","opencode"}){
            string host=key=="gemini"?"terminal":key;
            var a=new Target{key=key,sid="a",id="12345678",title="报表整理",allowed=true};
            var b=new Target{key=key,sid="b",id="abcdef90",title="添加搜索",allowed=true};
            var rows=new[]{a,b};
            Expect(MatchTarget(host,rows,CaptionParts("报表整理 - Project"))=="a","first "+key);
            Expect(MatchTarget(host,rows,new[]{"添加搜索"})=="b","switch "+key);
            Expect(MatchTarget(host,rows,new[]{"chat-unknown"})==""&&MatchTarget("unknown",rows,new[]{"添加搜索"})=="","unrelated");
            Expect(MatchTarget(host,rows,new[]{"报表整理","添加搜索"})=="","conflict");
            Expect(MatchTarget(host,rows,new[]{"session:12345678"})=="a","identifier");
            b.allowed=false;Expect(MatchTarget(host,rows,new[]{"添加搜索"})=="","paused");
            b.title=a.title;Expect(MatchTarget(host,rows,new[]{a.title})=="","duplicate");
        }
    }

    static string Selected(IntPtr hwnd,Dictionary<string,string[]> labels,Target[] targets){
        if(hwnd==IntPtr.Zero||(labels.Count==0&&targets.Length==0))return "";
        int pid;GetWindowThreadProcessId(hwnd,out pid);
        string proc;
        using(var app=System.Diagnostics.Process.GetProcessById(pid))proc=app.ProcessName;
        string host=HostKey(proc);
        if(host!=""){
            var sb=new StringBuilder(1024);GetWindowText(hwnd,sb,1024);
            string other=InEditor(hwnd,host,targets,sb.ToString());
            if(host!="terminal")return other;
            string code=ResolveName(TermTitle(sb.ToString()),true,labels);
            return code!=""&&other!=""?"":code!=""?code:other;
        }
        if(proc!="ChatGPT"&&proc!="Codex")return "";
        var win=AutomationElement.FromHandle(hwnd);
        var buttons=win.FindAll(TreeScope.Descendants,new PropertyCondition(AutomationElement.ControlTypeProperty,ControlType.Button));
        var matches=new List<string>();
        foreach(AutomationElement b in buttons){
            string style=b.Current.ClassName??"";
            if(!style.Contains("sidebar-thread-selected")||!style.Contains("--color-text:var(--color-text-emphasis)")||b.Current.IsOffscreen)continue;
            matches.Add(ResolveName(b.Current.Name.Trim(),false,labels));
        }
        return matches.Count==1?matches[0]:"";
    }
    void StartSelection(){
        var worker=new System.Threading.Thread(()=>{
            string last="",prev="";
            var known=new Dictionary<string,string[]>();
            var path=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),".codex","session_index.jsonl");
            var index=new Dictionary<string,string>();long offset=0;
            var parser=new System.Web.Script.Serialization.JavaScriptSerializer();
            while(!ended){
                System.Threading.Thread.Sleep(1150);
                try{

                    var focus=Path.Combine(folder,"focus.txt");
                    var tracked=new HashSet<string>(File.Exists(focus)?File.ReadAllLines(focus):new string[0]);
                    if(tracked.Count>0&&File.Exists(path))using(var f=new FileStream(path,FileMode.Open,FileAccess.Read,FileShare.ReadWrite|FileShare.Delete)){
                        if(f.Length<offset){offset=0;index.Clear();}
                        if(f.Length>offset){
                            f.Position=offset;var end=f.Length;
                            using(var reader=new StreamReader(f,Encoding.UTF8)){
                                string line;
                                while((line=reader.ReadLine())!=null){
                                    try{
                                        var entry=parser.Deserialize<Dictionary<string,object>>(line);
                                        var key=Field(entry,"id");var label=Field(entry,"thread_name").Trim();
                                        if(key!=""&&label!="")index[key]=label;
                                    }catch(ArgumentException){}
                                }
                            }
                            offset=end;
                        }
                    }
                    var counts=index.Values.GroupBy(n=>n,StringComparer.OrdinalIgnoreCase).ToDictionary(g=>g.Key,g=>g.Count(),StringComparer.OrdinalIgnoreCase);
                    var merged=index.Where(x=>tracked.Contains(x.Key)).ToDictionary(x=>x.Key,x=>new[]{x.Value,"Codex",counts[x.Value]==1?"unique":"shared"});
                    foreach(var pair in sourceLabels)if(tracked.Contains(pair.Key))merged[pair.Key]=(string[])pair.Value.Clone();
                    foreach(var group in merged.Values.GroupBy(v=>v[0],StringComparer.OrdinalIgnoreCase).Where(g=>g.Count()>1))
                        foreach(var entry in group)entry[2]="shared";
                    string raw=parser.Serialize(merged);
                    if(raw!=last){
                        var next=new System.Web.Script.Serialization.JavaScriptSerializer().Deserialize<Dictionary<string,string[]>>(raw);
                        if(next==null||next.Values.Any(v=>v==null||v.Length!=3))continue;
                        known=next;last=raw;
                        Dispatcher.BeginInvoke(new Action(()=>{names=next;if(!writing&&!busy)Refresh();}));
                    }
                    var hwnd=GetForegroundWindow();
                    Target[] targets=null;
                    Dispatcher.Invoke(new Action(()=>{if(!writing&&!busy&&!configuring)targets=Snapshot();}));
                    if(targets==null)continue;
                    var sid=Selected(hwnd,known,targets);
                    if(sid==""||hwnd!=GetForegroundWindow()){prev="";continue;}
                    if(sid==prev)continue;
                    Dispatcher.Invoke(new Action(()=>{
                        if(writing||busy||configuring||paused.Contains(sid)||hiddenGroups.Contains(sid)||awaitNew.Contains(sid)||hwnd!=GetForegroundWindow())return;
                        if(sid!=recentSession)FocusChat(sid);
                        prev=sid;
                    }));
                }catch{prev="";}
            }
        });worker.IsBackground=true;worker.Start();
    }
}
