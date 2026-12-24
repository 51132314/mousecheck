using System;
using System.IO;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Automation;
using System.Windows.Media;
using System.Windows.Media.Imaging;

partial class Tiny {
    const string ChoiceTag="<send_user_message_question_reply>";
    // Only public provider labels are saved, never connection strings, keys or paths.
    static string WriterName(ModelProfile p){
        if(p==null)return "智能模型";
        switch(p.Kind){
            case 0:return "DeepSeek";
            case 1:return "OpenAI";
            case 2:return "自定义模型";
            case 3:return "本地模型";
            default:return "智能模型";
        }
    }
    void DrawRecord(string value){
        if(value=="")return;
        var g=G(17,-1);g.Margin=new Thickness(33,0,3,8);
        var clock=Icon("M8 1.8 A6.2 6.2 0 1 0 8.01 1.8 M8 4.5 V8 L10.7 9.8","#868D70");
        clock.VerticalAlignment=VerticalAlignment.Center;
        Put(g,clock,0);
        var caption=T(value,11.5,muted);
        caption.Margin=new Thickness(4,0,0,0);caption.TextWrapping=TextWrapping.Wrap;
        AutomationProperties.SetName(caption,"记录信息 · "+value);
        Put(g,caption,1);rows.Children.Add(g);
    }

    int guidePage;
    string GuideSeen{get{return Path.Combine(folder,test?"test-guide.seen":"guide.seen");}}
    Button guideNext,guideSkip,guideBack;
    Border guideBox;
    void ShowGuide(){
        guidePage=1;SetFold(false);Refresh();view.ScrollToTop();
    }
    void GuideStep(int n){
        guidePage=n;
        if(n==0&&(LiveSettings||test)){
            try{File.WriteAllText(GuideSeen,"seen");}
            catch(IOException){Note("无法保存「快速上手」的进度");}
            catch(UnauthorizedAccessException){Note("无法保存「快速上手」的进度");}
        }
        Refresh();view.ScrollToTop();
    }
    void DrawGuide(){
        var step=guidePage;
        var plan=RunCore(new{role="guide",step=step.ToString()});
        var body=new StackPanel();
        guideBox=new Border{Background=B("#F4F6EB"),CornerRadius=new CornerRadius(13),Padding=new Thickness(13,9,13,13),Margin=new Thickness(1,3,1,10),Child=body};
        var top=G(-1,42);top.Height=25;
        var heading=T("快速上手    "+Field(plan,"step"),11.5,sage);
        heading.FontWeight=FontWeights.SemiBold;Put(top,heading,0);
        guideSkip=Btn(T("跳过",11.5,muted),"跳过快速上手",()=>GuideStep(0));
        if(On(plan,"skip"))Put(top,guideSkip,1);
        body.Children.Add(top);
        var track=G(-1,-1,-1);track.Margin=new Thickness(0,4,0,11);
        for(int i=0;i<3;i++)Put(track,new Border{Height=3,Background=B(i<step?"#85965A":"#DFE5CE"),CornerRadius=new CornerRadius(2),Margin=new Thickness(0,0,4,0)},i);
        body.Children.Add(track);
        var title=T(Field(plan,"title"),15);title.FontWeight=FontWeights.SemiBold;
        body.Children.Add(title);
        var desc=T(Field(plan,"body"),12.5,"#596149");
        desc.TextWrapping=TextWrapping.Wrap;desc.LineHeight=20;desc.Margin=new Thickness(0,6,0,12);
        body.Children.Add(desc);
        bool left=On(plan,"primaryLeft");
        var actions=left?G(104,-1):G(-1,104);actions.Height=31;
        string back=Field(plan,"backLabel");
        guideBack=Btn(T(back,12,sage),back,()=>GuideStep(int.Parse(Field(plan,"backStep"))));
        var name=Field(plan,"button");
        guideNext=Btn(T(name,12.5,"#FFFFFF"),name,()=>{
            GuideStep(int.Parse(Field(plan,"nextStep")));
            if(On(plan,"openTools"))BridgeWindow();
        },"#627446","#52633B");
        Put(actions,left?guideNext:guideBack,0);
        Put(actions,left?guideBack:guideNext,1);
        body.Children.Add(actions);
        rows.Children.Add(guideBox);
    }

    // Offline checks exercise the real WPF controls; no tool is configured.
    void CheckReplyFlow(){
        string sid="reply-flow";
        var was=smart;
        smart=true;
        Func<string,string> send=value=>SendTest(new{session_id=sid,hook_event_name="UserPromptSubmit",prompt=value});
        send("点击展开待办可以看到谁记的·什么时候记的");
        Expect(ForSession(sid).Single().title=="展开待办显示记录人和时间","explicit detail request");
        string head=ChoiceTag+"\n",tail="\n</send_user_message_question_reply>";
        Func<string,string> reply=value=>head+json.Serialize(new[]{new{answer=value,question="这次要把快速上手一起做进统一版吗？",questionItemId="[\"request_user_input_async\",\"example\",0]"}})+tail;
        send(reply("一起做，首次显示，可跳过和重看"));
        Expect(ForSession(sid).Last().title=="添加快速上手（首次显示，可跳过和重看）","choice with context");
        send(reply("可以"));send(head+"[]"+tail);send("<system>添加导出按钮</system>");
        Expect(ForSession(sid).Count()==2,"bare permission and invalid markup ignored");
        send("增加一键导出和导入规则 一键导入要弹窗确认");
        Expect(ForSession(sid).Count()==4&&ForSession(sid).Last().title=="一键导入规则（弹窗确认）","two linked actions");
        send("增加单条催办和一键催办");
        Expect(ForSession(sid).Count()==6&&ForSession(sid).Last().title=="添加一键催办","both scopes in smart mode");
        smart=was;items.RemoveAll(x=>x.session==sid);watching.Remove(sid);sessions.Remove(sid);Refresh();
    }
    void answerForCheck(string sid,string text,string token){
        if(smart)mockResults.Enqueue(json.Serialize(new{changes=new object[0],review="allow"}));
        pending.Enqueue(json.Serialize(new{session_id=sid,hook_event_name="Stop",last_assistant_message=text,token}));Drain();
    }
    void CheckContext(){
        bool prior=smart;
        const string id="context-test",other="context-other";
        Action<string,string> ask=(sid,text)=>{
            pending.Enqueue(json.Serialize(new{session_id=sid,hook_event_name="UserPromptSubmit",prompt=text}));Drain();
        };
        Action<string> answer=text=>{
            if(smart)mockResults.Enqueue(json.Serialize(new{changes=new object[0],review="allow"}));
            pending.Enqueue(json.Serialize(new{session_id=id,hook_event_name="Stop",last_assistant_message=text}));Drain();
        };
        foreach(bool mode in new[]{false,true}){
            smart=mode;
            answer("检查过后发现一个问题。搜索速度确实还不够快。");
            ask(other,"那你优化一下");Expect(!ForSession(other).Any(),"no cross-thread topic");
            ask(id,"那你优化一下");
            Item request=ForSession(id).Single();
            Expect(request.title=="优化搜索速度"&&request.original=="那你优化一下","diagnosis to task");
            if(mode)Expect(context[id].Contains("搜索速度")&&context[id].Contains("那你优化一下"),"locally resolved turn kept for review");
            answer("已优化搜索速度。");
            Expect(request.done&&request.proof.Contains("优化搜索速度"),"context receipt");
            answer("标题太小。");ask(id,"那你优化一下");
            Expect(ForSession(id).Last().title=="优化标题","same wording, new subject");
            ask(id,"整理的时候不看你的回复吗？");
            Expect(ForSession(id).Count()==2,"consultation is not a request");
            AddAuto(id,"单条导出","单条导出");
            if(mode)mockResults.Enqueue(json.Serialize(new{changes=new[]{new{action="add",title="修复批量导出需手动确认",quote="修复批量导出需手动确认"}}}));
            ask(id,"修复批量导出需手动确认");
            var defect=ForSession(id).Last();
            ask(id,"批量倒是可以");
            Expect(defect.title=="修复单条导出需手动确认"&&defect.original.Contains("批量倒是可以")&&!defect.done,"scope clarified");
            answer("单条导出现在可以直接保存，不用手动确认。");
            Expect(defect.done&&defect.proof.Contains("不用手动确认"),"manual step removed");
            returned.Remove(id);watching.Add(id);
            var issue=ForSession(id).Single(i=>i.title=="优化标题");
            string sent="";
            replies["correction-check"]=v=>sent=v;
            answerForCheck(id,"已完成：优化标题。更正，我把标题改错了。","correction-check");
            Expect(!issue.done&&sent.Contains("标题")&&sent.Contains("纠正")&&!sent.Contains("单条导出")&&returned.Contains(id),"mistake overrules stale receipt and model allow");
            Expect(Review(id,"我把标题改错了。",false)=="{}","correction once");
            returned.Remove(id);watching.Add(id);
            answer("我把标题改错了，现在已修正并验证通过。");
            Expect(issue.done&&!returned.Contains(id),"fixed before stop");
            ask(id,"…………");
            sent="";replies["promise-check"]=v=>sent=v;
            answerForCheck(id,"我会继续检查导出路径。","promise-check");
            var pledge=ForSession(id).Single(i=>i.title=="检查导出路径");
            Expect(sent.Contains("检查导出路径")&&!sent.Contains("单条导出")&&!pledge.done,"promise alone starts targeted review");
            answer("我会继续检查导出路径。");
            Expect(ForSession(id).Count(i=>i.title=="检查导出路径")==1,"no duplicate commitment");
            AddAuto(id,"写 handoff 文档","写 handoff 文档");
            answer("交接文档也写好了。还没发布。");
            Expect(ForSession(id).Single(i=>i.title=="写 handoff 文档").done,"bilingual handoff evidence");
            answer("此前使用的是 4256 正式版。尚未找到 4256 安装包。");
            ask(id,"…………");answer("4256 我会继续想办法找。");
            Expect(ForSession(id).Any(i=>i.title=="查找4256 正式版安装包"&&i.writer=="助手承诺"),"object from previous reply");
            Expect(mockResults.Count==0,"model fixture consumption");
            inspections.Remove(id);turnTask.Remove(id);
            items.RemoveAll(a=>a.session==id);sessions.Remove(id);sessions.Remove(other);
            context.Remove(id);returned.Remove(id);watching.Remove(id);reviewNotes.Remove(id);
            recentFault.Remove(id);lastTopic.Remove(id);nextProposal.Remove(id);
        }
        smart=prior;Refresh();
    }
    void CheckDetails(){
        CheckContext();
        bool prior=smart;smart=false;
        string id="card-check";
        AddAuto(id,"记录时间","记录时间");
        var a=ForSession(id).Single();
        var stamp=a.recorded;
        Expect(a.writer=="本机规则"&&a.LocalTime()!="","automatic record");
        EditCard(a,"rename","调整时间");
        Expect(a.manual&&a.writer=="本机规则"&&stamp==a.recorded,"edit retains writer");
        Changes(id,true,"添加主题",json.Serialize(new{changes=new[]{new{action="add",title="添加主题",quote="添加主题"}}}),WriterName(new ModelProfile{Kind=0}));
        var b=ForSession(id).Last();
        Expect(b.writer=="DeepSeek","provider stamped at creation");
        var path=Path.Combine(folder,"check-records.xml");
        Store(path);
        var saved=System.Xml.Linq.XElement.Load(path).Elements("task").Single(x=>(string)x.Attribute("id")==b.key);
        Expect((string)saved.Attribute("writer")==b.writer&&(string)saved.Attribute("recorded")==b.recorded,"persist record");
        File.Delete(path);
        expanded.Add(b);Refresh();
        var info=NodeList(PanelPlan(),"nodes").First(n=>Field(n,"id")==b.key);
        Expect(Field(info,"record").Contains("DeepSeek")&&Field(info,"record").Contains(b.LocalTime()),"detail expanded");
        CaptureDetail(b,info);
        expanded.Remove(b);items.RemoveAll(x=>x.session==id);
        const string orderRequest="常用工具怎么排那么下 常用工具放上面";
        Changes(id,true,orderRequest,json.Serialize(new{changes=new[]{new{action="add",title="把工具排到常用工具下面",quote=orderRequest}}}));
        var toolOrder=ForSession(id).Single();
        Expect(toolOrder.title=="常用工具放上面"&&toolOrder.original==orderRequest,"keep requested destination");
        Local(id,false,"已把常用工具移到下方。");Expect(!toolOrder.done,"opposite is not done");
        Local(id,false,"已把常用工具移到上方。");Expect(toolOrder.done,"placement confirmed");
        items.RemoveAll(x=>x.session==id);
        ShowGuide();Expect(guidePage==1,"guide first");
        Expect(Grid.GetColumn(guideNext)==0&&Grid.GetColumn(guideBack)==1,"guide tools left");
        CaptureGuide();
        Press(guideSkip);Expect(guidePage==0&&File.Exists(GuideSeen),"guide skip");
        ShowGuide();Press(guideNext);Expect(guidePage==2,"guide choose tool");
        ShowGuide();Press(guideBack);Expect(guidePage==2,"guide connected");
        Expect(Grid.GetColumn(guideBack)==0&&Grid.GetColumn(guideNext)==1,"guide step two order");
        Press(guideNext);Expect(guidePage==3,"guide detail");
        Expect(Grid.GetColumn(guideBack)==0&&Grid.GetColumn(guideNext)==1,"guide step three order");
        Press(guideBack);Expect(guidePage==2,"guide previous");
        Press(guideNext);Press(guideNext);Expect(guidePage==0,"guide finish");
        File.Delete(GuideSeen);smart=prior;Refresh();
    }
    void CaptureDetail(Item item,System.Collections.Generic.Dictionary<string,object> info){
        var previous=rows;
        rows=new StackPanel{Background=Brushes.White,Margin=new Thickness(5)};
        DrawCard(item,info);
        rows.Measure(new Size(278,400));rows.Arrange(new Rect(0,0,278,rows.DesiredSize.Height));rows.UpdateLayout();
        var shot=new RenderTargetBitmap(556,(int)Math.Ceiling(rows.ActualHeight*2),192,192,PixelFormats.Pbgra32);
        shot.Render(rows);var png=new PngBitmapEncoder();png.Frames.Add(BitmapFrame.Create(shot));
        using(var f=File.Create(Path.Combine(folder,"record-check.png")))png.Save(f);
        rows=previous;
    }
    void CaptureGuide(){
        guideBox.Measure(new Size(278,400));
        guideBox.Arrange(new Rect(0,0,278,guideBox.DesiredSize.Height));guideBox.UpdateLayout();
        var shot=new RenderTargetBitmap(556,(int)Math.Ceiling(guideBox.ActualHeight*2),192,192,PixelFormats.Pbgra32);
        shot.Render(guideBox);
        var png=new PngBitmapEncoder();png.Frames.Add(BitmapFrame.Create(shot));
        using(var f=File.Create(Path.Combine(folder,"guide-check.png")))png.Save(f);
    }
}
