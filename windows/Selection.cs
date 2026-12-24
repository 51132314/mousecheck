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
    // Only known labels for a connected source are matched, never chat bodies.
    // The MoonBit engine decides (selection.mbt); this side reads windows and UI elements.
    readonly Dictionary<string,string> captions=new Dictionary<string,string>();
    object[] Snapshot(){
        var rows=new List<object>();
        foreach(var sid in sessions.Concat(items.Select(a=>a.session)).Distinct()){
            if(!sid.StartsWith("google/")&&!sid.StartsWith("link/"))continue;
            var first=items.FirstOrDefault(a=>!a.removed&&a.session==sid&&!a.manual);
            string name;captions.TryGetValue(sid,out name);
            rows.Add(new{sid,caption=name??"",original=first==null?"":first.original??"",task=first==null?"":first.title,
                allowed=!paused.Contains(sid)&&!hiddenGroups.Contains(sid)&&!awaitNew.Contains(sid)});
        }
        return rows.ToArray();
    }
    // Selected tabs and list entries of an editor window, as the engine asked.
    static object[] EditorItems(IntPtr hwnd){
        var win=AutomationElement.FromHandle(hwnd);
        var active=new OrCondition(new PropertyCondition(SelectionItemPattern.IsSelectedProperty,true),
            new PropertyCondition(AutomationElement.HasKeyboardFocusProperty,true));
        var kind=new OrCondition(new PropertyCondition(AutomationElement.ControlTypeProperty,ControlType.TabItem),
            new PropertyCondition(AutomationElement.ControlTypeProperty,ControlType.ListItem),
            new PropertyCondition(AutomationElement.ControlTypeProperty,ControlType.TreeItem),
            new PropertyCondition(AutomationElement.ControlTypeProperty,ControlType.Button));
        var matches=win.FindAll(TreeScope.Descendants,new AndCondition(active,kind,new PropertyCondition(AutomationElement.IsOffscreenProperty,false)));
        var list=new List<object>();
        foreach(AutomationElement item in matches)
            list.Add(new{cls=item.Current.ClassName??"",name=item.Current.Name??"",aid=item.Current.AutomationId??"",tab=item.Current.ControlType==ControlType.TabItem});
        return list.ToArray();
    }
    // The highlighted thread in the Codex or ChatGPT sidebar.
    static string[] CodexSelection(IntPtr hwnd){
        var win=AutomationElement.FromHandle(hwnd);
        var buttons=win.FindAll(TreeScope.Descendants,new PropertyCondition(AutomationElement.ControlTypeProperty,ControlType.Button));
        var names=new List<string>();
        foreach(AutomationElement b in buttons){
            string style=b.Current.ClassName??"";
            if(!style.Contains("sidebar-thread-selected")||!style.Contains("--color-text:var(--color-text-emphasis)")||b.Current.IsOffscreen)continue;
            names.Add(b.Current.Name??"");
        }
        return names.ToArray();
    }
    static void TestSelection(){
        Func<string,string,object,object,string> pick=(process,title,rows,items)=>Field(RunCore(items==null?(object)new{role="select",process,title,targets=rows}:new{role="select",process,title,targets=rows,items}),"sid");
        var two=new object[]{new{sid="link/cursor/12345678",caption="报表整理",allowed=true},new{sid="link/cursor/abcdef90",caption="添加搜索",allowed=true}};
        Expect(Field(RunCore(new{role="select",process="Cursor",title="x",targets=two}),"next")=="editor","asks for editor items");
        Expect(pick("Cursor","x",two,new[]{new{cls="tab",name="添加搜索",aid="",tab=true}})=="link/cursor/abcdef90","editor match");
        var term=new object[]{new{sid="link/gemini/12345678",caption="报表整理",allowed=true}};
        Expect(pick("WindowsTerminal","报表整理 - Project",term,null)=="link/gemini/12345678","terminal match");
        Expect(pick("notepad","报表整理",term,null)=="","unrelated");
    }
    static string Selected(IntPtr hwnd,Dictionary<string,string[]> labels,object[] targets){
        if(hwnd==IntPtr.Zero||(labels.Count==0&&targets.Length==0))return "";
        int pid;GetWindowThreadProcessId(hwnd,out pid);
        string proc;
        using(var app=System.Diagnostics.Process.GetProcessById(pid))proc=app.ProcessName;
        var sb=new StringBuilder(1024);GetWindowText(hwnd,sb,1024);
        string title=sb.ToString();
        var plan=RunCore(new{role="select",process=proc,title,labels,targets});
        if(Field(plan,"next")=="editor")plan=RunCore(new{role="select",process=proc,title,labels,targets,items=EditorItems(hwnd)});
        else if(Field(plan,"next")=="codex")plan=RunCore(new{role="select",process=proc,title,labels,targets,names=CodexSelection(hwnd)});
        return Field(plan,"sid");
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
                    object[] targets=null;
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
