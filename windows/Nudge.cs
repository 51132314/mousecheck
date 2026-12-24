using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Automation;
using System.Text.RegularExpressions;
using System.Diagnostics;

partial class Tiny {
    // Never send by simulated typing, focus, or global clipboard paste.
    // An in-flight request is bound to the current turn, not the next chat.
    readonly Dictionary<string,string> liveTurns=new Dictionary<string,string>();
    readonly Dictionary<string,Dictionary<string,string>> nudges=new Dictionary<string,Dictionary<string,string>>();
    readonly HashSet<string> sendingNudge=new HashSet<string>();
    readonly Dictionary<string,DateTime> nudgeCooldown=new Dictionary<string,DateTime>();
    readonly Dictionary<string,Button> nudgeButtons=new Dictionary<string,Button>();
    const string bell="M 2 11 L 3.5 9 L 3.5 6 A 4.5 4.5 0 0 1 12.5 6 L 12.5 9 L 14 11 Z M 6 13 Q 8 16 10 13";
    bool NudgeAllowed(string sid){
        return sid!=""&&!paused.Contains(sid)&&!hiddenGroups.Contains(sid)&&!awaitNew.Contains(sid);
    }
    Button NudgeButton(string sid,Item a){
        bool bulk=a==null;
        string title=bulk?"一键催办本对话":"催办这一条";
        var button=I(bell,title,()=>RequestNudge(sid,a),sage);
        button.Width=24;button.Height=26;
        button.ToolTip=bulk?"一键催办 · 仅本对话开启跟进的待办":"只催这一条";
        nudgeButtons[bulk?"group/"+sid:"item/"+a.key]=button;
        return button;
    }
    Dictionary<string,object> NudgePlan(string sid,Item selected){
        var choices=ForSession(sid).ToArray();
        return RunCore(new{role="nudge",sid,paused=!NudgeAllowed(sid),selected=selected==null?"":selected.key,
            items=choices.Select(t=>new{sid=t.session,id=t.key,t.title,t.follow,t.done,t.cancelled,t.removed,held=t.hold}).ToArray()});
    }
    void BeginNudgeTurn(string sid,string turn,string via){
        savedReviews.Remove(sid);
        nudges.Remove(sid);
        liveTurns.Remove(sid);
        if(via=="hook"&&ValidTurn(turn)&&sid!=""&&!sid.Contains("/"))
            liveTurns[sid]=turn;
    }
    void NudgeFallback(string sid,string reason){
        if(!LiveSettings||!NudgeAllowed(sid))return;
        if(!Ask("copy",reason,SourceName(sid)+" · 当前无法直发。可复制到原对话。"))return;
        try{Clipboard.SetText(reason);Note("已复制 · 尚未发送");}catch{Note("无法复制 · 尚未发送");}
    }
    async void RequestNudge(string sid,Item selected){
        if(writing||configuring){Note("请先结束编辑");return;}
        if(!NudgeAllowed(sid)||sendingNudge.Contains(sid))return;
        DateTime last;
        if(nudgeCooldown.TryGetValue(sid,out last)&&(DateTime.UtcNow-last).TotalSeconds<3){Note("刚刚已点过催办");return;}
        if(selected!=null&&(selected.session!=sid||!items.Contains(selected)))return;
        try{
            var plan=NudgePlan(sid,selected);
            var ids=StringList(plan,"ids");
            string reason=Field(plan,"reason");
            if(reason==""){Note("没有可催的待办");return;}
            string turn;
            if(liveTurns.TryGetValue(sid,out turn)&&!returned.Contains(sid)&&reason.Length<1600){
                Dictionary<string,string> picked;
                if(!nudges.TryGetValue(sid,out picked))nudges[sid]=picked=new Dictionary<string,string>();
                foreach(var t in ForSession(sid).Where(t=>ids.Contains(t.key)))picked[t.key]=t.title;
                // Explicit clicks can override the per-item automatic toggle.
                if(selected!=null)picked["!"+selected.key]=selected.title;
                ReviewNotice(sid,"已排队 · 本轮收工时催");
                if(sid!=recentSession)Note("已排队 · 本轮收工时催");
                return;
            }
            if(!LiveSettings)return;
            if(busy){Note("正在核对，请稍后再点");return;}
            if(reason.Length>12000){NudgeFallback(sid,reason);return;}
            sendingNudge.Add(sid);
            try{
                var labels=names.ToDictionary(x=>x.Key,x=>x.Value);
                Func<bool> current=()=>(bool)Dispatcher.Invoke(new Func<bool>(()=>!ended&&!writing&&!configuring&&!busy&&NudgeAllowed(sid)&&
                    !liveTurns.ContainsKey(sid)&&Field(NudgePlan(sid,selected),"reason")==reason));
                Guid thread;
                string[] label;
                bool linked=Guid.TryParseExact(sid,"D",out thread)&&BridgeSource(sid)=="Codex"&&
                    !platforms.ContainsKey(sid)&&
                    (System.IO.File.Exists(System.IO.Path.Combine(folder,"new-sessions",sid+".active"))||
                     System.IO.File.Exists(System.IO.Path.Combine(folder,"observed",sid+".seen"))||
                     (labels.TryGetValue(sid,out label)&&label.Length==3&&(label[1]=="Codex"||label[1]=="codex-tui")));
                if(linked){
                    Note("正在提交催办…");
                    var queued=await System.Threading.Tasks.Task.Run(()=>QueueToSession(sid,Scrub(reason),current));
                    if(queued==DispatchState.Changed){Note("清单或对话有变 · 未发送");return;}
                    if(queued!=DispatchState.Unavailable){
                        nudgeCooldown[sid]=DateTime.UtcNow;
                        if(queued!=DispatchState.Unknown)returned.Add(sid);
                        string notice=queued==DispatchState.Queued?"已排队 · 等原对话回复":
                            queued==DispatchState.QueuedOnly?"已排队 · 未确认对话恢复":"发送未确认 · 请查看原对话";
                        ReviewNotice(sid,notice);Note(notice);return;
                    }
                }
                var outcome=await System.Threading.Tasks.Task.Run(()=>SendVisibleNudge(sid,reason,labels,current));
                if(outcome==0){if(current())NudgeFallback(sid,reason);else Note("清单或对话有变 · 未发送");return;}
                nudgeCooldown[sid]=DateTime.UtcNow;
                if(outcome==1)returned.Add(sid);
                string statusText=outcome==1?"已点击发送 · 等回复":"请检查输入框 · 未确认发送";
                ReviewNotice(sid,statusText);
                Note(statusText);
            }finally{sendingNudge.Remove(sid);}
        }catch{Note("催办未确认，请检查原对话");}
    }
    // Only take a queued click from the matching live stop. A recovered reply
    // may arrive first, but cannot itself return a stop decision to the host.
    string TakeNudge(string sid,string turn,string text,bool continued,bool waiting){
        string active;
        if(!liveTurns.TryGetValue(sid,out active)||active!=turn)return null;
        liveTurns.Remove(sid);
        Dictionary<string,string> picked;
        if(!nudges.TryGetValue(sid,out picked))return null;
        nudges.Remove(sid);
        if(!NudgeAllowed(sid)||returned.Contains(sid)||continued)return "{}";
        var choices=ForSession(sid).Where(t=>picked.ContainsKey(t.key)&&picked[t.key]==t.title).ToArray();
        var plan=RunCore(new{role="nudge",sid,text,items=choices.Select(t=>new{sid=t.session,id=t.key,t.title,
            follow=t.follow||picked.ContainsKey("!"+t.key),held=t.hold&&!picked.ContainsKey("!"+t.key),t.done,t.cancelled,t.removed}).ToArray()});
        string reason=Field(plan,"reason");
        if(reason==""||waiting||On(plan,"wait")||reason.Length>=1600||text==""){
            ReviewNotice(sid,reason==""?"清单有变 · 未催办":waiting||On(plan,"wait")?"待确认 · 未催办":"请单独催办 · 未发送");
            return "{}";
        }
        returned.Add(sid);ReviewNotice(sid,"已请求补做 · 等回复");
        return json.Serialize(new{decision="block",reason});
    }

    // The CLI targets a session UUID, independent of window titles and focus.
    // Never search the current project for executables or invoke a shell.
    enum DispatchState { Unavailable, Queued, QueuedOnly, Unknown, Changed }
    static string LocalCodex(){
        foreach(var root in new[]{
            System.IO.Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"Programs"),
            Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles)}){
            if(!System.IO.Path.IsPathRooted(root))continue;
            var file=System.IO.Path.Combine(root,@"OpenAI\Codex\bin\codex.exe");
            if(!System.IO.File.Exists(file))continue;
            try{
                using(var cert=new System.Security.Cryptography.X509Certificates.X509Certificate2(
                    System.Security.Cryptography.X509Certificates.X509Certificate.CreateFromSignedFile(file))){
                    if(Regex.IsMatch(cert.Subject,@"(?:^|,\s*)O=""?OpenAI(?:[ ,]|$)",RegexOptions.IgnoreCase))return file;
                }
            }catch(System.Security.Cryptography.CryptographicException){}
        }
        return "";
    }
    static string ArgumentText(string value){
        var b=new System.Text.StringBuilder("\"");
        int slashes=0;
        foreach(char ch in value){
            if(ch=='\\'){slashes++;continue;}
            b.Append('\\',ch=='"'?slashes*2+1:slashes);slashes=0;
            b.Append(ch);
        }
        return b.Append('\\',slashes*2).Append('"').ToString();
    }
    static ProcessStartInfo QueueCommand(string file,string args){
        return new ProcessStartInfo(file,args){
            WorkingDirectory=System.IO.Path.GetDirectoryName(file),UseShellExecute=false,CreateNoWindow=true,
            RedirectStandardOutput=true,RedirectStandardError=true,RedirectStandardInput=true,
            StandardOutputEncoding=System.Text.Encoding.UTF8,StandardErrorEncoding=System.Text.Encoding.UTF8
        };
    }
    static DispatchState QueueToSession(string sid,string message,Func<bool> current,bool fixture=false){
        Guid id;
        if(!Guid.TryParseExact(sid,"D",out id)||id==Guid.Empty||!message.StartsWith(reminder,StringComparison.Ordinal)||
           message.IndexOf('\0')>=0||message.Length>12000)return DispatchState.Unavailable;
        if(fixture!=test||demo||isolated||trial)return DispatchState.Unavailable;
        bool attempted=false;
        try{
            var path=fixture?Process.GetCurrentProcess().MainModule.FileName:LocalCodex();
            if(path=="")return DispatchState.Unavailable;
            var prefix=fixture?"--test --queue-fixture ":"";
            using(var help=Process.Start(QueueCommand(path,prefix+"queue --help"))){
                help.StandardInput.Close();
                var output=help.StandardOutput.ReadToEndAsync();
                var err=help.StandardError.ReadToEndAsync();
                if(!help.WaitForExit(4500)||help.ExitCode!=0||!output.Wait(800)||!err.Wait(800)||
                   !output.Result.Contains("--thread")||!output.Result.Contains("--message")||
                   !output.Result.Contains("--resume"))return DispatchState.Unavailable;
            }
            string args=prefix+"queue --thread "+id.ToString("D")+" --resume --message "+ArgumentText(message);
            if(!current())return DispatchState.Changed;
            using(var child=Process.Start(QueueCommand(path,args))){
                attempted=true;
                child.StandardInput.Close();
                var output=child.StandardOutput.ReadToEndAsync();
                var err=child.StandardError.ReadToEndAsync();
                if(!child.WaitForExit(18000)||!output.Wait(1200)||!err.Wait(1200)||child.ExitCode!=0)
                    return DispatchState.Unknown;
                if(fixture&&output.Result.TrimEnd('\r','\n')!=id.ToString("D")+"\n"+message)
                    return DispatchState.Unknown;
                if(err.Result.Trim()!=""||Regex.IsMatch(output.Result,@"(?i)warn(?:ing)?[: ]|(?:failed|could not|unable) to resume"))
                    return DispatchState.QueuedOnly;
                return DispatchState.Queued;
            }
        }catch{return attempted?DispatchState.Unknown:DispatchState.Unavailable;}
    }
    static int QueueFixture(string[] args){
        if(args.Length==4&&args[2]=="queue"&&args[3]=="--help"){
            Output("queue --thread --message --resume");return 0;
        }
        if(args.Length!=8||args[2]!="queue"||args[3]!="--thread"||args[5]!="--resume"||args[6]!="--message")return 3;
        if(args[7].Contains("test-resume-warning"))Console.OpenStandardError().WriteByte(87);
        if(args[7].Contains("test-exit-error"))return 5;
        Output(args[4]+"\n"+args[7]);return 0;
    }
    void CheckIdleQueue(string sid,Item first){
        var one=Field(NudgePlan(sid,first),"reason");
        var both=Field(NudgePlan(sid,null),"reason");
        Expect(one.Contains("添加搜索框")&&!one.Contains("导出报表")&&both.Contains("导出报表")&&!both.Contains("修改标题"),"queue scopes");
        foreach(string text in new[]{one,both,one+" \"中文\"\\ \"&|! %x% --thread xyz\\"}){
            Expect(QueueToSession(sid,text,()=>true,true)==DispatchState.Queued,"queue preserves exact arguments");
        }
        Expect(QueueToSession(sid,one,()=>false,true)==DispatchState.Changed,"stale selection");
        Expect(QueueToSession("link/other/"+sid,one,()=>true,true)==DispatchState.Unavailable,"no other tools");
        Expect(QueueToSession(sid,one+" test-resume-warning",()=>true,true)==DispatchState.QueuedOnly,"queued but not resumed");
        Expect(QueueToSession(sid,one+" test-exit-error",()=>true,true)==DispatchState.Unknown,"no retry on ambiguous results");
    }

    static AutomationElement UniqueVisible(AutomationElement root,ControlType kind,Func<AutomationElement,bool> match){
        var candidates=root.FindAll(TreeScope.Descendants,new PropertyCondition(AutomationElement.ControlTypeProperty,kind));
        var list=candidates.Cast<AutomationElement>().Where(b=>b.Current.IsEnabled&&!b.Current.IsOffscreen&&match(b)).Take(2).ToList();
        return list.Count==1?list[0]:null;
    }
    static bool IsComposer(string name,string cls){
        return Regex.IsMatch(cls??"","(?:^|\\s)(?:ProseMirror|chat-input|composer-input|prompt-textarea)(?:\\s|$)",RegexOptions.IgnoreCase)
            ||Regex.IsMatch(name??"","^(?:消息输入框|向 Codex 发送消息|Message Codex|Ask Codex|Prompt input)$",RegexOptions.IgnoreCase);
    }
    static int SendVisibleNudge(string sid,string text,Dictionary<string,string[]> labels,Func<bool> current){
        int state=0;
        try{
            string[] label;Guid guid;
            if(!Guid.TryParseExact(sid,"D",out guid)||!labels.TryGetValue(sid,out label)||label.Length!=3||
               label[2]!="unique"||label[1]!="Codex"||label[0].Trim()=="")return 0;
            var hits=new List<IntPtr>();
            foreach(string proc in new[]{"Codex","ChatGPT"})foreach(var app in Process.GetProcessesByName(proc))using(app){
                var hwnd=app.MainWindowHandle;
                if(hwnd!=IntPtr.Zero&&Selected(hwnd,labels,new object[0])==sid)hits.Add(hwnd);
            }
            if(hits.Count!=1)return 0;
            var h=hits[0];var root=AutomationElement.FromHandle(h);
            var input=UniqueVisible(root,ControlType.Edit,e=>!e.Current.IsPassword&&IsComposer(e.Current.Name,e.Current.ClassName));
            object pattern;
            if(input==null||!input.TryGetCurrentPattern(ValuePattern.Pattern,out pattern))return 0;
            var value=(ValuePattern)pattern;
            if(value.Current.IsReadOnly||value.Current.Value!=""||!current()||Selected(h,labels,new object[0])!=sid)return 0;
            // Keep drafts and attachments intact. No Enter-key or focus fallback.
            Func<bool> unsafeState=()=>root.FindAll(TreeScope.Descendants,new PropertyCondition(AutomationElement.ControlTypeProperty,ControlType.Button))
                .Cast<AutomationElement>().Any(b=>!b.Current.IsOffscreen&&Regex.IsMatch(b.Current.Name??"","^(?:停止生成|停止响应|停止任务|停止|Stop|Stop generating|Stop response|移除附件|删除附件|Remove attachment|Remove file|取消编辑|Cancel edit)(?:$| )",RegexOptions.IgnoreCase));
            if(unsafeState()||value.Current.Value!="")return 0;
            state=2;value.SetValue(text);
            for(int n=0;n<12;n++){
                System.Threading.Thread.Sleep(70);
                var send=UniqueVisible(root,ControlType.Button,e=>Regex.IsMatch(e.Current.Name??"","^(?:发送|发送消息|Send|Send message|Send prompt)$",RegexOptions.IgnoreCase));
                if(send==null||!send.TryGetCurrentPattern(InvokePattern.Pattern,out pattern))continue;
                if(!current()||unsafeState()||Selected(h,labels,new object[0])!=sid||value.Current.Value!=text)return 2;
                ((InvokePattern)pattern).Invoke();return 1;
            }
        }catch{ return state; }
        return state;
    }

    readonly Dictionary<string,string> savedReviews=new Dictionary<string,string>();
    static bool ValidTurn(string turn){
        return turn!=null&&Regex.IsMatch(turn,@"\A[a-zA-Z0-9_-]{1,128}\z");
    }
    void RestoreReview(string sid,string turn){
        string saved;
        if(!savedReviews.TryGetValue(sid,out saved)||saved!=turn)return;
        savedReviews.Remove(sid);
        if(NudgeAllowed(sid)&&ForSession(sid).Any(t=>Followable(t)&&!t.hold))watching.Add(sid);
    }
    void CheckNudgePipe(){
        var previous=showSources;showSources=true;
        var old=smart;smart=false;
        string sid="click-check";
        SendTest(new{session_id=sid,turn_id="test-1",hook_event_name="UserPromptSubmit",prompt="增加单条催办和一键催办"},false,"--hook");
        Expect(ForSession(sid).Count()==2,"ordinary two scopes");
        var first=ForSession(sid).First();
        Press(nudgeButtons["item/"+first.key]);
        var reply=SendTest(new{session_id=sid,turn_id="test-1",hook_event_name="Stop",last_assistant_message="还在处理。"},false,"--hook");
        Expect(reply.Contains("单条催办")&&!reply.Contains("一键催办"),"single click reaches host");
        var done=SendTest(new{session_id=sid,turn_id="test-1",hook_event_name="Stop",last_assistant_message="**已完成**\n1. 添加单条催办\n2. 添加一键催办",stop_hook_active=true},false,"--hook");
        Expect(done==""&&ForSession(sid).All(t=>t.done),"batch receipt after one click");
        SendTest(new{session_id=sid,turn_id="test-2",hook_event_name="UserPromptSubmit",prompt="1. 修改工具栏 2. 删除旧标签"},false,"--hook");
        Press(nudgeButtons["group/"+sid]);
        var group=SendTest(new{session_id=sid,turn_id="test-2",hook_event_name="Stop",last_assistant_message="还没有做。"},false,"--hook");
        Expect(group.Contains("修改工具栏")&&group.Contains("删除旧标签")&&!group.Contains("单条催办"),"batch click reaches host");
        items.RemoveAll(t=>t.session==sid);watching.Remove(sid);returned.Remove(sid);reviewNotes.Remove(sid);sessions.Remove(sid);
        showSources=previous;smart=old;Refresh();
    }
    void CheckNudgeButtons(){
        string id=Guid.NewGuid().ToString("D"),other="elsewhere",old=recentSession;
        bool previousSources=showSources;showSources=true;recentSession=id;
        AddAuto(id,"添加搜索框","添加搜索框");AddAuto(id,"导出报表","导出报表");
        AddAuto(other,"修改标题","修改标题");
        var first=ForSession(id).First();var second=ForSession(id).Last();
        CheckIdleQueue(id,first);
        BeginNudgeTurn(id,"one","hook");watching.Add(id);
        names[id]=new[]{"报表工具","Codex","unique"};
        names[other]=new[]{"界面改版","Codex","unique"};
        Refresh();Capture("nudge");names.Remove(id);names.Remove(other);
        Press(nudgeButtons["item/"+first.key]);
        string single=TakeNudge(id,"one","稍后再做",false,false);
        Expect(single.Contains("添加搜索框")&&!single.Contains("导出报表")&&!single.Contains("修改标题"),"single reminder");
        returned.Remove(id);BeginNudgeTurn(id,"two","hook");
        Press(nudgeButtons["group/"+id]);Press(nudgeButtons["group/"+id]);
        Expect(TakeNudge(other,"two","尚未做",false,false)==null,"other session");
        string bulk=TakeNudge(id,"two","尚未做",false,false);
        Expect(bulk.Contains("添加搜索框")&&bulk.Contains("导出报表")&&!bulk.Contains("修改标题"),"batch same session");
        Expect(TakeNudge(id,"two","尚未做",false,false)==null,"one reminder");
        returned.Remove(id);BeginNudgeTurn(id,"three","hook");Press(nudgeButtons["group/"+id]);
        second.done=true;
        var filtered=TakeNudge(id,"three","还有事",false,false);
        Expect(!filtered.Contains("导出报表")&&filtered.Contains("添加搜索框"),"recheck at stop");
        returned.Remove(id);BeginNudgeTurn(id,"four","hook");Press(nudgeButtons["group/"+id]);
        Expect(TakeNudge(id,"four","需要你确认。",false,false)=="{}","respect wait");
        BeginNudgeTurn(id,"five","hook");Press(nudgeButtons["group/"+id]);
        BeginNudgeTurn(id,"six","hook");Expect(!nudges.ContainsKey(id),"click never carries over");
        var path=System.IO.Path.Combine(folder,"test-review.xml");
        Store(path);
        var original=items.ToArray();items.Clear();liveTurns.Remove(id);watching.Remove(id);
        Read(path);System.IO.File.Delete(path);
        // Reloading may restore follow-up for a chat with open work; check the turn rule on its own.
        watching.Remove(id);
        RestoreReview(id,"other");Expect(!watching.Contains(id),"ignore wrong turn");
        RestoreReview(id,"six");Expect(watching.Contains(id),"restore matching review");
        items.Clear();items.AddRange(original.Where(x=>x.session!=id&&x.session!=other));
        activeTurns.Remove(id+"six");watching.Remove(id);reviewNotes.Remove(id);sessions.Remove(id);sessions.Remove(other);
        showSources=previousSources;recentSession=old;Refresh();
    }
}
