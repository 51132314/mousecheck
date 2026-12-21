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
    static string Selected(IntPtr hwnd,Dictionary<string,string[]> labels){
        if(hwnd==IntPtr.Zero||labels.Count==0)return "";
        int pid;GetWindowThreadProcessId(hwnd,out pid);
        string proc;
        using(var app=System.Diagnostics.Process.GetProcessById(pid))proc=app.ProcessName;
        if(proc=="WindowsTerminal"){
            var sb=new StringBuilder(1024);
            GetWindowText(hwnd,sb,1024);
            return ResolveName(TermTitle(sb.ToString()),true,labels);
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
            while(true){
                System.Threading.Thread.Sleep(1150);
                try{

                    var focus=Path.Combine(folder,"focus.txt");
                    if(!File.Exists(focus))continue;
                    var tracked=new HashSet<string>(File.ReadAllLines(focus));
                    if(File.Exists(path))using(var f=new FileStream(path,FileMode.Open,FileAccess.Read,FileShare.ReadWrite|FileShare.Delete)){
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
                    var sid=Selected(hwnd,known);
                    if(sid==""||hwnd!=GetForegroundWindow()){prev="";continue;}
                    if(sid==prev)continue;
                    Dispatcher.Invoke(new Action(()=>{
                        if(writing||busy||hwnd!=GetForegroundWindow())return;
                        if(sid!=recentSession)FocusChat(sid);
                        prev=sid;
                    }));
                }catch{prev="";}
            }
        });worker.IsBackground=true;worker.Start();
    }
}
