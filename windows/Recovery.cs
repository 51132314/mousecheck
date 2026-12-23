using System;
using System.IO;
using System.Linq;
using System.Text;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;
using System.Threading;
using System.Windows;
using System.Windows.Controls;
partial class Tiny {
    // Read only the metadata necessary to locate local, user-created Codex turns.
    static class SessionDb {
        [DefaultDllImportSearchPaths(DllImportSearchPath.System32)]
        [DllImport("winsqlite3.dll",CallingConvention=CallingConvention.Cdecl)] static extern int sqlite3_open_v2(byte[] path,out IntPtr db,int flags,IntPtr vfs);
        [DefaultDllImportSearchPaths(DllImportSearchPath.System32)]
        [DllImport("winsqlite3.dll",CallingConvention=CallingConvention.Cdecl)] static extern int sqlite3_prepare16_v2(IntPtr db,[MarshalAs(UnmanagedType.LPWStr)] string sql,int count,out IntPtr stmt,IntPtr tail);
        [DefaultDllImportSearchPaths(DllImportSearchPath.System32)]
        [DllImport("winsqlite3.dll",CallingConvention=CallingConvention.Cdecl)] static extern int sqlite3_step(IntPtr stmt);
        [DefaultDllImportSearchPaths(DllImportSearchPath.System32)]
        [DllImport("winsqlite3.dll",CallingConvention=CallingConvention.Cdecl)] static extern IntPtr sqlite3_column_text16(IntPtr stmt,int i);
        [DefaultDllImportSearchPaths(DllImportSearchPath.System32)]
        [DllImport("winsqlite3.dll",CallingConvention=CallingConvention.Cdecl)] static extern int sqlite3_finalize(IntPtr stmt);
        [DefaultDllImportSearchPaths(DllImportSearchPath.System32)]
        [DllImport("winsqlite3.dll",CallingConvention=CallingConvention.Cdecl)] static extern int sqlite3_close(IntPtr db);
        internal static List<string[]> Rows(string path){
            var result=new List<string[]>();
            IntPtr db=IntPtr.Zero,q=IntPtr.Zero;
            try{
                if(sqlite3_open_v2(Encoding.UTF8.GetBytes(path+"\0"),out db,1,IntPtr.Zero)!=0)throw new IOException();
                const string sql="SELECT id,cwd,rollout_path,name,originator FROM threads WHERE archived=0 AND thread_source='user' AND originator IN ('Codex Desktop','codex-tui','codex_work_desktop')";
                if(sqlite3_prepare16_v2(db,sql,-1,out q,IntPtr.Zero)!=0)throw new IOException();
                int rc;
                while((rc=sqlite3_step(q))==100){
                    var row=new string[5];
                    for(int i=0;i<5;i++)row[i]=Marshal.PtrToStringUni(sqlite3_column_text16(q,i))??"";
                    result.Add(row);
                }
                if(rc!=101)throw new IOException();
            }finally{if(q!=IntPtr.Zero)sqlite3_finalize(q);if(db!=IntPtr.Zero)sqlite3_close(db);}
            return result;
        }
    }
    static string CleanRoot(string p){
        if(p.StartsWith(@"\\?\"))p=p.Substring(4);
        if(!Regex.IsMatch(p,@"^[A-Za-z]:\\"))return "";
        return Path.GetFullPath(p).TrimEnd('\\');
    }
    static string SafeLog(string parent,string fileName,string id){
        if(!Regex.IsMatch(id,@"^[0-9a-fA-F-]{36}$"))return "";
        string path=CleanRoot(fileName);
        if(!path.StartsWith(parent+"\\",StringComparison.OrdinalIgnoreCase)||!Path.GetFileName(path).StartsWith("rollout-")||
           !Regex.IsMatch(Path.GetFileName(path),@"-"+Regex.Escape(id)+@"(?:_[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12})?\.jsonl\z",RegexOptions.IgnoreCase))return "";
        for(string x=path;x!=null;x=Path.GetDirectoryName(x)){
            if((File.GetAttributes(x)&FileAttributes.ReparsePoint)!=0)return "";
            if(x.Equals(parent,StringComparison.OrdinalIgnoreCase))return path;
        }
        return "";
    }
    static string Stamp(){return DateTime.UtcNow.ToString("yyyy-MM-ddTHH:mm:ss.fffZ",System.Globalization.CultureInfo.InvariantCulture);}
    static string recoveryFile{get{return Path.Combine(folder,"recovery.txt");}}
    volatile Dictionary<string,string> scopes=new Dictionary<string,string>(StringComparer.OrdinalIgnoreCase);
    volatile Dictionary<string,string[]> sourceLabels=new Dictionary<string,string[]>();
    static Dictionary<string,string> LoadScopes(IEnumerable<string> roots,string time){
        var map=new Dictionary<string,string>(StringComparer.OrdinalIgnoreCase);
        foreach(var root in roots){string dir=CleanRoot(root);if(dir!="")map[dir]=time;}
        return map;
    }
    void RecoveryOptions(){
        if(!test&&(!LiveSettings||configuring||busy||writing))return;
        var dialog=new Window{Title="Codex · 补记",FontFamily=FontFamily,UseLayoutRounding=true,WindowStartupLocation=WindowStartupLocation.CenterOwner,
            ShowInTaskbar=false,Topmost=true,Width=440,SizeToContent=SizeToContent.Height,ResizeMode=ResizeMode.NoResize,
            WindowStyle=WindowStyle.None,AllowsTransparency=true,Background=System.Windows.Media.Brushes.Transparent};
        if(!test)dialog.Owner=manager??this;
        var stack=new StackPanel{Margin=new Thickness(22)};
        dialog.Content=new Border{CornerRadius=new CornerRadius(16),BorderBrush=B("#DDE1CE"),BorderThickness=new Thickness(1),Background=B("#FFFFFF"),Child=stack};
        stack.Children.Add(T("Codex · 补记",16,ink));
        var info=T("只检查所选目录下的 Codex 对话。小窗运行期间，从本机记录补记新要求和最终答复。智能模式会发给所选模型。移除目录只停止补记。",12,muted);
        info.TextWrapping=TextWrapping.Wrap;info.Margin=new Thickness(0,10,0,10);stack.Children.Add(info);
        var rows=new StackPanel();stack.Children.Add(new ScrollViewer{Content=rows,MaxHeight=210,VerticalScrollBarVisibility=ScrollBarVisibility.Auto});
        Action redraw=()=>{
            rows.Children.Clear();
            if(scopes.Count==0)rows.Children.Add(T("尚未开启补记",12,muted));
            foreach(var root in scopes.Keys.ToArray()){
                string name=root;var line=G(-1,65);line.Height=30;line.Margin=new Thickness(0,3,0,3);
                var text=T(name,12,ink);text.TextTrimming=TextTrimming.CharacterEllipsis;text.ToolTip=name;Put(line,text,0);
                Put(line,Btn(T("移除",12,sage),"停止补记",()=>{UpdateScope(name,false);dialog.Close();},"#F1F3EA"),1);rows.Children.Add(line);
            }
        };
        redraw();
        var buttons=G(-1,78);buttons.Height=35;buttons.Margin=new Thickness(0,16,0,0);
        Put(buttons,Btn(T("选择要补记的目录",13,sage),"开启补记",()=>{
            using(var pick=new System.Windows.Forms.FolderBrowserDialog{Description="选择 Codex 使用的工作目录，仅匹配这个目录",ShowNewFolderButton=false}){
                if(pick.ShowDialog()!=System.Windows.Forms.DialogResult.OK)return;
                string root=CleanRoot(pick.SelectedPath);
                if(root.Length<=2||scopes.ContainsKey(root))return;
                dialog.Close();
                if(Ask("为这个目录开启补记？\n"+root+"\n只处理开启后新发的要求和对应回复，不补读旧消息。智能模式会发给所选模型。"))UpdateScope(root,true);
            }
        },"#F1F3EA"),0);
        Put(buttons,Btn(T("关闭",13,muted),"关闭",()=>dialog.Close(),"#FFFFFF"),1);stack.Children.Add(buttons);
        if(test){
            foreach(Button b in buttons.Children)CheckCaption(b,Grid.GetColumn(b)==0?316:78);
            var ui=(FrameworkElement)dialog.Content;
            ui.Measure(new System.Windows.Size(440,double.PositiveInfinity));ui.Arrange(new Rect(0,0,440,ui.DesiredSize.Height));ui.UpdateLayout();
            var pic=new System.Windows.Media.Imaging.RenderTargetBitmap(880,(int)Math.Ceiling(2*ui.ActualHeight),192,192,System.Windows.Media.PixelFormats.Pbgra32);
            pic.Render(ui);
            var enc=new System.Windows.Media.Imaging.PngBitmapEncoder();enc.Frames.Add(System.Windows.Media.Imaging.BitmapFrame.Create(pic));
            using(var stream=File.Create(Path.Combine(folder,"buttons.png")))enc.Save(stream);
            return;
        }
        dialog.ShowDialog();
    }
    void UpdateScope(string root,bool enable){
        var next=new Dictionary<string,string>(scopes,StringComparer.OrdinalIgnoreCase);
        if(enable)next[root]=Stamp();else next.Remove(root);
        try{
            string tmp=recoveryFile+".new";
            File.WriteAllLines(tmp,next.Keys);
            if(File.Exists(recoveryFile))File.Replace(tmp,recoveryFile,null);else File.Move(tmp,recoveryFile);
            scopes=next;sourceLabels=new Dictionary<string,string[]>();
            Note(enable?"已开启补记":"已停止此目录的补记");
        }catch{Note("补记设置未保存");}
    }
    static string NewEvent(JavaScriptSerializer parser,string line,string sid,string start,string scope){
        if(line.IndexOf("\"event_msg\"",0,Math.Min(line.Length,150),StringComparison.Ordinal)<0)return null;
        var e=parser.Deserialize<Dictionary<string,object>>(line);
        string at=Field(e,"timestamp");
        if(Field(e,"type")!="event_msg"||String.CompareOrdinal(at,start)<0||!Regex.IsMatch(at,@"^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z$"))return null;
        var p=(Dictionary<string,object>)e["payload"];
        string turn=Field(p,"turn_id");if(turn=="")return null;
        bool user=Field(p,"type")=="item_completed";string body="";
        if(user){
            var item=(Dictionary<string,object>)p["item"];
            if(Field(p,"thread_id")!=sid||Field(item,"type")!="UserMessage")return null;
            var parts=(System.Collections.IEnumerable)item["content"];
            body=String.Join("\n",parts.Cast<object>().OfType<Dictionary<string,object>>().Where(c=>Field(c,"type")=="text").Select(c=>Field(c,"text")));
        }else if(Field(p,"type")=="task_complete")body=Field(p,"last_agent_message");
        if(String.IsNullOrWhiteSpace(body)||body.Length>48000)return null;
        return parser.Serialize(new Dictionary<string,string>{{"session_id",sid},{"turn_id",turn},{"delivery","follow"},{"continued","1"},{"scope",scope},{"at",at},
            {"hook_event_name",user?"UserPromptSubmit":"Stop"},{user?"prompt":"last_assistant_message",body}});
    }
    static long Tail(string path,long offset,Action<string> emit){
        using(var f=new FileStream(path,FileMode.Open,FileAccess.Read,FileShare.ReadWrite|FileShare.Delete)){
            if(f.Length<offset)return f.Length;
            f.Position=offset;long end=f.Length;
            using(var line=new MemoryStream()){
                byte[] buf=new byte[16384];bool huge=false;
                while(f.Position<end){
                    int count=f.Read(buf,0,(int)Math.Min(buf.Length,end-f.Position));if(count==0)break;
                    for(int i=0;i<count;i++){
                        if(buf[i]==10){
                            if(!huge)emit(Encoding.UTF8.GetString(line.GetBuffer(),0,(int)line.Length));
                            line.SetLength(0);huge=false;offset=f.Position-count+i+1;
                        }else if(line.Length<1048576)line.WriteByte(buf[i]);else huge=true;
                    }
                }
            }
        }
        return offset;
    }
    void StartRecovery(){
        try{if(File.Exists(recoveryFile))scopes=LoadScopes(File.ReadAllLines(recoveryFile),Stamp());}
        catch{Note("未能读取补记设置");}
        var worker=new Thread(()=>{
            var parser=new JavaScriptSerializer();
            var offsets=new Dictionary<string,long>();
            var root=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),".codex");
            bool warned=false;
            while(!ended){
                var active=scopes;
                if(active.Count>0)try{
                    var data=SessionDb.Rows(Path.Combine(root,"state_5.sqlite"));
                    var labels=new Dictionary<string,string[]>();
                    var counts=data.GroupBy(r=>r[3].Trim(),StringComparer.OrdinalIgnoreCase).ToDictionary(g=>g.Key,g=>g.Count(),StringComparer.OrdinalIgnoreCase);
                    foreach(var row in data){
                        if(active!=scopes)break;
                        try{
                            string key=CleanRoot(row[1]),start,sid=row[0];if(!active.TryGetValue(key,out start))continue;
                            string path=SafeLog(Path.Combine(root,"sessions"),row[2],sid);if(path=="")continue;
                            string name=row[3].Trim();if(name!="")labels[sid]=new[]{name,row[4],counts[name]==1?"unique":"shared"};
                            long pos;string marker=path+start;
                            if(!offsets.TryGetValue(marker,out pos)){
                                var meta=new FileInfo(path);
                                pos=String.CompareOrdinal(meta.CreationTimeUtc.ToString("yyyy-MM-ddTHH:mm:ss.fffZ",System.Globalization.CultureInfo.InvariantCulture),start)>=0?0:meta.Length;
                            }
                            if(new FileInfo(path).Length==pos){offsets[marker]=pos;continue;}
                            bool skip=(bool)Dispatcher.Invoke(new Func<bool>(()=>paused.Contains(sid)));
                            if(skip){offsets[marker]=new FileInfo(path).Length;continue;}
                            offsets[marker]=Tail(path,pos,line=>{
                                try{
                                    string msg=NewEvent(parser,line,sid,start,key);if(msg==null)return;
                                    Dispatcher.BeginInvoke(new Action(()=>{if(active==scopes&&!paused.Contains(sid)){pending.Enqueue(msg);Drain();}}));
                                }catch(ArgumentException){}catch(KeyNotFoundException){}catch(InvalidCastException){}
                            });
                        }catch(IOException){}catch(UnauthorizedAccessException){}catch(ArgumentException){}
                    }
                    if(active==scopes)sourceLabels=labels;
                    warned=false;
                }catch{if(!warned)Dispatcher.BeginInvoke(new Action(()=>Note("Codex 补记暂不可用 · 项目通知仍可用")));warned=true;}
                Thread.Sleep(1300);
            }
        });worker.IsBackground=true;worker.Start();
    }
void RecoveryCheck(){
        var db=Path.Combine(folder,"fixture.sqlite");
        if(File.Exists(db)){
            var data=SessionDb.Rows(db);
            Expect(data.Count==1&&data[0][3]=="模拟窗口","only active user threads");
            File.WriteAllText(Path.Combine(folder,"database-pass.txt"),"PASS");
        }
        var js=new JavaScriptSerializer();
        string sid="aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa",turn="msg-1",now="2026-12-22T13:10:00.000Z";
        string root=Path.Combine(folder,"test-scope");
        var suffix="_12345678-abcd-1234-abcd-123456789abc";
        string resumed=Path.Combine(folder,"rollout-test-"+sid+suffix+".jsonl");
        File.WriteAllText(resumed,"");
        Expect(SafeLog(folder.TrimEnd('\\'),resumed,sid)==resumed,"resumed path accepted");
        Expect(SafeLog(folder.TrimEnd('\\'),resumed,suffix.Substring(1))=="","suffix is not the thread");
        File.Delete(resumed);
        var set=LoadScopes(new[]{root,root.ToUpperInvariant()},now);
        Expect(set.Count==1&&!set.ContainsKey(root+"2"),"only selected scope");
        string input=js.Serialize(new{type="event_msg",timestamp=now,payload=new{type="item_completed",turn_id=turn,thread_id=sid,item=new{type="UserMessage",content=new[]{new{type="text",text="添加搜索按钮"}}}}});
        string answer=js.Serialize(new{type="event_msg",timestamp=now,payload=new{type="task_complete",turn_id=turn,last_agent_message="已完成：添加搜索按钮"}});
        Expect(NewEvent(js,input,"other",now,root)==null&&NewEvent(js,input,sid,"2026-12-23",root)==null,"skip other chat and old text");
        string p=Path.Combine(folder,"tail-test.txt");
        File.WriteAllText(p,"ignored\n",new UTF8Encoding(false));long offset=new FileInfo(p).Length;
        File.AppendAllText(p,input+"\n"+answer);
        var batch=new List<string>();
        offset=Tail(p,offset,batch.Add);Expect(batch.Count==1&&batch[0]==input,"ignore partial record");
        File.AppendAllText(p,"\n");offset=Tail(p,offset,batch.Add);Expect(batch.Count==2&&batch[1]==answer,"resume partial record");
        File.Delete(p);
        string msg=NewEvent(js,input,sid,now,root),reply=NewEvent(js,answer,sid,now,root);
        Expect(msg!=null&&reply!=null,"new user and answer");
        scopes=set;
        paused.Add(sid);pending.Enqueue(msg);Drain();Expect(!ForSession(sid).Any(),"paused skips tail");paused.Remove(sid);
        since[sid]="2026-12-23";pending.Enqueue(msg);Drain();Expect(!ForSession(sid).Any(),"resume cutoff");since.Remove(sid);
        pending.Enqueue(msg);Drain();Expect(ForSession(sid).Count()==1,"new task recovered");
        pending.Enqueue(msg.Replace("\"follow\"","\"hook\""));Drain();Expect(ForSession(sid).Count()==1,"one task across sources");
        pending.Enqueue(reply);Drain();Expect(ForSession(sid).Single().done,"answer recovered");
        scopes.Clear();items.RemoveAll(x=>x.session==sid);sessions.Remove(sid);recentSession="";
        Expect(IsRegistered(new[]{"local",new string('a',64)},"local")&&!IsRegistered(new[]{"local",new string('a',64)},"other"),"registered exe only");
        Expect(WithGuide("{}","hello").Contains("hello"),"custom prompt");
        Expect(!existingInstall&&!smart,"isolated from user profile");
        Expect(!Duplicate("other","a",true,"A","hook")&&!Duplicate("other","b",true,"B","hook")
            &&Duplicate("other","a",true,"A","follow"),"out of order duplicate");
    }

}
