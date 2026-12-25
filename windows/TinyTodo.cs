using System;
using System.IO;
using System.Linq;
using System.Xml.Linq;
using System.Collections.Generic;
using System.Text.RegularExpressions;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using System.Windows.Automation;
using System.Globalization;
using Path = System.IO.Path;

class Item {
    public string key, title, original,session="",proof="",sign="",writer="",recorded=""; public bool cancelled;
    public bool done, manual, removed, hold; public bool follow=true;
    public void Stamp(string by){
        writer=by;
        recorded=DateTimeOffset.UtcNow.ToString("o",System.Globalization.CultureInfo.InvariantCulture);
    }
    public string LocalTime(){
        DateTimeOffset dt;
        return DateTimeOffset.TryParseExact(recorded,"o",System.Globalization.CultureInfo.InvariantCulture,System.Globalization.DateTimeStyles.None,out dt)
            ?dt.ToLocalTime().ToString("yyyy-MM-dd HH:mm",System.Globalization.CultureInfo.InvariantCulture):"";
    }
    public Item(string id,string name,string raw) {key=id;title=name;original=raw;}
}
partial class Tiny : Window {
    static readonly string appDir=AppDomain.CurrentDomain.BaseDirectory;
    static string folder=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"TinyTodoContest");
    static string file{get{return Path.Combine(folder,isolated?"offline-example.xml":"list.xml");}}
    static bool test, demo, isolated, keep;
    static string delivery="";
    readonly Dictionary<string,string> lastDelivery=new Dictionary<string,string>();
    readonly Dictionary<string,string> seenEvents=new Dictionary<string,string>();
    readonly Queue<string> recentEvents=new Queue<string>();
    readonly Dictionary<string,string> recoveredVerdicts=new Dictionary<string,string>();
    readonly HashSet<string> activeTurns=new HashSet<string>();
    bool Duplicate(string sid,string turn,bool user,string text,string via){
        string key=sid+(user?"/user":"/answer");
        string value=Regex.Replace(text,@"\s+"," ").Trim();
        string prev;
        if(via=="follow"&&!user&&!activeTurns.Contains(sid+turn))return true;
        if(user)activeTurns.Add(sid+turn);
        if(turn!=""){
            string eventKey=key+"/"+turn,known;
            if(seenEvents.TryGetValue(eventKey,out known)&&known==value)return true;
            if(!seenEvents.ContainsKey(eventKey))recentEvents.Enqueue(eventKey);
            seenEvents[eventKey]=value;
            while(recentEvents.Count>128)seenEvents.Remove(recentEvents.Dequeue());
        }
        string mark=turn+"|"+value;
        if(lastDelivery.TryGetValue(key,out prev)&&(prev==mark||prev=="|"+value||turn==""&&prev.EndsWith("|"+value,StringComparison.Ordinal)))return true;
        lastDelivery[key]=mark;
        return false;
    }
    readonly List<Item> items=new List<Item>();
    string recentSession="";
    string addingTo="";
    readonly List<string> sessions=new List<string>();
    void FocusChat(string sid){
        if(sid==""||hiddenGroups.Contains(sid))return;
        if(!sessions.Contains(sid))sessions.Add(sid);
        recentSession=sid;
        if(!test&&!demo&&!isolated&&!trial)try{File.WriteAllLines(Path.Combine(folder,"focus.txt"),new[]{sid}.Concat(sessions));}catch{}
        if(!writing){Refresh();view.ScrollToTop();}
    }
    readonly Dictionary<string,string> aliases=new Dictionary<string,string>();
    readonly Dictionary<string,string> platforms=new Dictionary<string,string>();
    // The label shown for a conversation's tool is decided by the engine; plain ids need Codex evidence.
    // BridgeSource below stays the internal routing check used for Codex nudges.
    // Source and title the person set by right-clicking (sid -> {source, title}); saved with the list.
    readonly Dictionary<string,string[]> chatNames=new Dictionary<string,string[]>();
    Dictionary<string,object> ChatLabel(string sid){
        string platform;platforms.TryGetValue(sid??"",out platform);
        string[] meta;names.TryGetValue(sid??"",out meta);
        string[] own;chatNames.TryGetValue(sid??"",out own);
        string caption;captions.TryGetValue(sid??"",out caption);
        string alias;aliases.TryGetValue(sid??"",out alias);
        Guid thread;bool ticket=Guid.TryParseExact(sid??"","D",out thread)&&
            (File.Exists(Path.Combine(folder,"new-sessions",sid+".active"))||File.Exists(Path.Combine(folder,"observed",sid+".seen")));
        var first=ForSession(sid??"").FirstOrDefault();
        var order=sessions.Concat(items.Select(i=>i.session)).Concat(new[]{sid}).Where(s=>s!="").Distinct().ToList();
        var r=RunCore(new{role="chat-label",sid=sid??"",platform=platform??"",ticket,
            indexed=meta!=null&&meta.Length==3?meta[1]:"",indexName=meta!=null&&meta.Length==3?meta[0]:"",indexShared=meta!=null&&meta.Length==3&&meta[2]=="shared",
            customSource=own==null?"":own[0],customTitle=own==null?"":own[1],caption=caption??"",alias=alias??"",
            firstTitle=first==null?"":first.title,order=order.IndexOf(sid)+1});
        if(sid!=null&&sid!=""&&Field(r,"alias")!="")aliases[sid]=Field(r,"alias");
        return r;
    }
    string SourceLabel(string sid){return Field(ChatLabel(sid),"source");}
    string SourceName(string sid){
        if(sid=="")return "手动添加";
        return Field(ChatLabel(sid),"heading");
    }
    readonly HashSet<string> foldedGroups=new HashSet<string>();
    readonly Dictionary<string,Button> groupButtons=new Dictionary<string,Button>();
    readonly List<string> pins=new List<string>();
    readonly List<string> shownGroups=new List<string>();
    readonly Dictionary<string,Button> pinButtons=new Dictionary<string,Button>();
    static string pinFile{get{return Path.Combine(folder,"pinned.txt");}}
    void ChangePin(string sid){
        if(writing)return;
        PanelToggle(pins,sid);
        if(!test&&!demo&&!isolated&&!trial)try{
            File.WriteAllLines(pinFile+".new",pins);
            if(File.Exists(pinFile))File.Replace(pinFile+".new",pinFile,null);else File.Move(pinFile+".new",pinFile);
        }catch{Note("未能保存置顶顺序");}
        Refresh();view.ScrollToTop();
    }
    void GroupHeading(Dictionary<string,object> node){
        var sid=Field(node,"sid");
        shownGroups.Add(sid);
        // Shown with the short tool name; the button's accessible name keeps the full one.
        var label=ChatLabel(sid);
        string name=Field(node,"stateLabel")+(sid==""?"手动添加":Field(label,"heading"));
        string shown=Field(node,"stateLabel")+(sid==""?"手动添加":Field(label,"brief"));
        bool recent=On(node,"current"),closed=On(node,"folded");
        var left=Field(node,"count");
        bool canNudge=On(node,"canNudge");
        var g=G(-1,22,38,canNudge?25:0,30);menus[sid]=MenuFor(sid,(Dictionary<string,object>)node["menu"]);g.ContextMenu=menus[sid];g.Background=Brushes.Transparent;g.Height=29;
        var text=T(Field(node,"prefix")+shown,12,recent?sage:muted);
        text.FontWeight=FontWeights.SemiBold;text.TextTrimming=TextTrimming.CharacterEllipsis;
        text.Margin=new Thickness(6,0,1,0);
        var title=Btn(text,(closed?"展开 · ":"折叠 · ")+name,()=>{
            if(writing)return;
            PanelToggle(foldedGroups,sid);
            Refresh();
        },caption:false);
        title.HorizontalContentAlignment=HorizontalAlignment.Stretch;
        groupButtons[sid]=title;Put(g,title,0);
        var num=T(left.ToString(),11,muted);num.HorizontalAlignment=HorizontalAlignment.Center;Put(g,num,1);
        var tag=T(Field(node,"tag"),10.5,sage);tag.HorizontalAlignment=HorizontalAlignment.Center;
        Put(g,Btn(tag,"选中此组，手动添加到这里",()=>{if(!writing&&!busy)FocusChat(sid);}),2);
        bool pinned=On(node,"pinned");
        var pin=I("M 4,2 L 12,2 M 5,2 L 5.8,7 L 3,10 L 13,10 L 10.2,7 L 11,2 M 8,10 L 8,15",Field(node,"pinLabel"),()=>ChangePin(sid),pinned?sage:muted,pinned?"#D3DCBD":"#00000000");
        if(!pinned)((Canvas)pin.Content).RenderTransform=new RotateTransform(36,8,8);
        if(canNudge)Put(g,NudgeButton(sid,null),3);
        pinButtons[sid]=pin;Put(g,pin,4);
        rows.Children.Add(new Border{CornerRadius=new CornerRadius(7),Margin=new Thickness(0,4,0,1),Background=B(recent?"#E6EBD2":"#F6F6F0"),Child=g});
    }
    HashSet<Item> expanded=new HashSet<Item>();
    StackPanel rows;
    ScrollViewer view;
    TextBlock count;
    Border box;
    Grid root;
    TextBox editor;
    Item editing, undo;
    bool collapsed, writing;
    Button plus, fold;
    DispatcherTimer timer;
    const string ink="#34382E", sage="#56653F", muted="#6B6F62", line="#E9EBE1";
    const string up="M 3,10 L 8,5 13,10";
    const string down="M 3,6 L 8,11 13,6";
    const string cross="M 3.5,3.5 L 12.5,12.5 M 12.5,3.5 L 3.5,12.5";
    const string edit="M 2,14 L 3,10 11.4,1.6 14.4,4.6 6,13 Z M 9.5,3.6 L 12.5,6.6";
    const string pencil="M 3,13 L 3.6,10.4 L 10.6,3.4 L 12.6,5.4 L 5.6,12.4 Z M 9.4,4.6 L 11.4,6.6";
    const string trash="M 2,4 L 14,4 M 6,4 V 2 H 10 V 4 M 4,5 L 4.6,14 H 11.4 L 12,5 M 7,7 V 11 M 9,7 V 11";
    const string tick="M 3,8 L 6.4,11.4 13,4.6";
    static Brush B(string s){return (Brush)new BrushConverter().ConvertFromString(s);}
    static TextBlock T(string s,double size,string color=ink){
        return new TextBlock{Text=s,FontSize=size,Foreground=B(color),VerticalAlignment=VerticalAlignment.Center};
    }
    static void Label(FrameworkElement e,string name){e.ToolTip=name;AutomationProperties.SetName(e,name);}
    static void Put(Panel p,UIElement c,int col){Grid.SetColumn(c,col);p.Children.Add(c);}
    static Grid G(params double[] widths){
        Grid g=new Grid{Background=Brushes.Transparent};
        foreach(double w in widths)g.ColumnDefinitions.Add(new ColumnDefinition{Width=w<0?new GridLength(1,GridUnitType.Star):new GridLength(w)});
        return g;
    }
    static System.Windows.Shapes.Path Shape(string d,string color,string fill=null,double pen=1.55){
        return new System.Windows.Shapes.Path{Data=Geometry.Parse(d),Stroke=B(color),StrokeThickness=pen,Fill=fill==null?null:B(fill),
            StrokeLineJoin=PenLineJoin.Round,StrokeStartLineCap=PenLineCap.Round,StrokeEndLineCap=PenLineCap.Round};
    }
    new static Canvas Icon(string d,string color){
        Canvas c=new Canvas{Width=16,Height=16};c.Children.Add(Shape(d,color));return c;
    }
    static Viewbox MouseFace(){
        const string black="#151515";
        var c=new Canvas{Width=48,Height=40};
        c.Children.Add(Shape("M10 29C3 29 0 21 5 19c5-2 6 3 3 4M22 13Q27 2 35 8t0 13",black,null,2.1));
        c.Children.Add(Shape("M11 30C6 21 13 14 22 14c6 0 10 0 14 6l7 7c0 5-7 6-13 6H18c-3 0-5 0-7-3Z",black,"#FFFFFF",2.1));
        c.Children.Add(Shape("M24 21C11 25 10 6 19 6c8 0 11 10 5 15",black,"#FFFFFF",2.1));
        c.Children.Add(Shape("M20 16c-4-2-2-7 1-5",black,null,2.1));
        {var dot=new System.Windows.Shapes.Ellipse{Width=3.40,Height=3.40,Fill=B(black)};Canvas.SetLeft(dot,31.30);Canvas.SetTop(dot,22.30);c.Children.Add(dot);}
        {var dot=new System.Windows.Shapes.Ellipse{Width=4.70,Height=4.70,Fill=B(black)};Canvas.SetLeft(dot,39.65);Canvas.SetTop(dot,25.65);c.Children.Add(dot);}
        c.Children.Add(Shape("m35 29 10-3m-10 5 10 1M17 30l2 3m8-3 2 3",black,null,2.1));
        return new Viewbox{Width=30,Height=25,Stretch=Stretch.Uniform,Child=c};
    }
    static Button Btn(UIElement content,string name,Action act,string normal="#00000000",string hover="#ECEFE0",double radius=7,bool caption=true){
        var text=content as TextBlock;
        if(text!=null&&caption){
            text.TextAlignment=TextAlignment.Center;
            text.VerticalAlignment=VerticalAlignment.Center;
        }
        Button b=new Button{Content=content,Cursor=Cursors.Hand,Background=B(normal),BorderThickness=new Thickness(0),Padding=new Thickness(0)};
        var shell=new FrameworkElementFactory(typeof(Border));shell.SetValue(Border.CornerRadiusProperty,new CornerRadius(radius));
        shell.SetValue(Border.BackgroundProperty,new TemplateBindingExtension(Button.BackgroundProperty));
        shell.SetValue(Border.PaddingProperty,new TemplateBindingExtension(Button.PaddingProperty));
        var presenter=new FrameworkElementFactory(typeof(ContentPresenter));
        presenter.SetValue(FrameworkElement.VerticalAlignmentProperty,VerticalAlignment.Center);
        presenter.SetValue(FrameworkElement.HorizontalAlignmentProperty,HorizontalAlignment.Stretch);
        shell.AppendChild(presenter);b.Template=new ControlTemplate(typeof(Button)){VisualTree=shell};
        b.MouseEnter+=(s,e)=>b.Background=B(hover);b.MouseLeave+=(s,e)=>b.Background=B(normal);
        b.Click+=(s,e)=>act();Label(b,name);return b;
    }
    static Button I(string d,string name,Action act,string color=muted,string bg="#00000000"){
        var c=Icon(d,color);c.HorizontalAlignment=HorizontalAlignment.Center;
        Button b=Btn(c,name,act,bg);b.Height=27;b.Width=27;return b;
    }
    void Read(string src){
        if(!File.Exists(src))return;
        var doc=XElement.Load(src);
        foreach(var marker in doc.Elements("review")){
            var sid=(string)marker.Attribute("sid")??"";var turn=(string)marker.Attribute("turn")??"";
            Guid key;
            if(Guid.TryParseExact(sid,"D",out key)&&ValidTurn(turn)){
                savedReviews[sid]=turn;activeTurns.Add(sid+turn);
            }
        }
        foreach(var x in doc.Elements("watch")){
            var sid=(string)x.Attribute("sid")??"";
            if(sid!="")watching.Add(sid);
        }
        foreach(var x in doc.Elements("label")){
            var sid=(string)x.Attribute("sid")??"";
            if(sid!="")chatNames[sid]=new[]{(string)x.Attribute("source")??"",(string)x.Attribute("title")??""};
        }
        foreach(var x in doc.Elements("task")){
            var a=new Item((string)x.Attribute("id"),(string)x.Element("name"),(string)x.Element("text"));
            a.writer=(string)x.Attribute("writer")??"";a.recorded=(string)x.Attribute("recorded")??"";
            a.session=(string)x.Attribute("session")??"";a.proof=(string)x.Element("proof")??"";a.sign=(string)x.Element("sign")??"";a.cancelled=(bool?)x.Attribute("cancelled")??false;a.done=(bool)x.Attribute("done");a.manual=(bool)x.Attribute("manual");a.hold=(bool?)x.Attribute("hold")??(a.manual&&!a.done);a.follow=(bool?)x.Attribute("follow")??true;a.removed=(bool)x.Attribute("removed");items.Add(a);
        }
    }
    void Store(string dest){
        var doc=new XElement("todos",items.Select(a=>new XElement("task",new XAttribute("id",a.key),new XAttribute("session",a.session),new XAttribute("cancelled",a.cancelled),new XAttribute("done",a.done),
            new XAttribute("writer",a.writer),new XAttribute("recorded",a.recorded),new XAttribute("follow",a.follow),new XAttribute("hold",a.hold),new XAttribute("manual",a.manual),new XAttribute("removed",a.removed),new XElement("proof",a.proof),new XElement("sign",a.sign),new XElement("name",a.title),new XElement("text",a.original))));
        // Conversations being followed keep follow-up after a restart (the engine decides which).
        var kept=RunCore(new{role="watch-keep",watching=watching.ToArray(),blocked=paused.Union(hiddenGroups).Union(awaitNew).ToArray(),
            items=items.Select(a=>new{sid=a.session,a.done,a.cancelled,a.removed,a.follow,held=a.hold}).ToArray()});
        foreach(var sid in StringList(kept,"keep"))doc.Add(new XElement("watch",new XAttribute("sid",sid)));
        foreach(var pair in chatNames)
            doc.Add(new XElement("label",new XAttribute("sid",pair.Key),new XAttribute("source",pair.Value[0]),new XAttribute("title",pair.Value[1])));
        foreach(var pair in savedReviews)if(!liveTurns.ContainsKey(pair.Key)&&NudgeAllowed(pair.Key)&&ForSession(pair.Key).Any(Followable))
            doc.Add(new XElement("review",new XAttribute("sid",pair.Key),new XAttribute("turn",pair.Value)));
        foreach(var pair in liveTurns){
            Guid key;
            if(Guid.TryParseExact(pair.Key,"D",out key)&&ValidTurn(pair.Value)&&watching.Contains(pair.Key)&&
                !returned.Contains(pair.Key)&&NudgeAllowed(pair.Key)&&ForSession(pair.Key).Any(t=>Followable(t)&&!t.hold))
                doc.Add(new XElement("review",new XAttribute("sid",pair.Key),new XAttribute("turn",pair.Value)));
        }
        string tmp=dest+".tmp";doc.Save(tmp);
        if(File.Exists(dest))File.Replace(tmp,dest,null);else File.Move(tmp,dest);
    }
    void Save(){
        if(!test&&!demo){try{Store(file);}catch(Exception e){MessageBox.Show("本次改动暂时没有保存。\n"+e.Message,"别漏了");}}
    }
    bool smart;
    Button mode;
    StackPanel panel;
    TextBlock status;
    System.Windows.Forms.NotifyIcon tray;
    System.Drawing.Icon trayImage;
    System.Windows.Forms.ContextMenuStrip trayMenu;
    System.Windows.Forms.ToolStripItem trayExit;
    Button hideButton;
    bool ended;
    void RestoreFromTray(){
        if(ended)return;
        this.WindowState=WindowState.Normal;
        if(this.collapsed)this.SetFold(false);
        var area=SystemParameters.WorkArea;
        if(this.Left+40>area.Right||this.Left+this.ActualWidth<area.Left+40||this.Top<area.Top||this.Top+40>area.Bottom){
            this.Left=Math.Max(area.Left,area.Right-this.Width-28);this.Top=area.Top+70;
        }
        this.Show();this.Activate();
    }
    void RemoveTray(){
        if(tray!=null){tray.Visible=false;tray.Dispose();tray=null;}
        if(trayMenu!=null){trayMenu.Dispose();trayMenu=null;}
        if(trayImage!=null){trayImage.Dispose();trayImage=null;}
    }
    void InstallTray(){
        try{
            using(var stream=typeof(Tiny).Assembly.GetManifestResourceStream("mouse.ico"))
            using(var ico=new System.Drawing.Icon(stream,System.Windows.Forms.SystemInformation.SmallIconSize))
                trayImage=(System.Drawing.Icon)ico.Clone();
            trayMenu=new System.Windows.Forms.ContextMenuStrip{ShowImageMargin=false,BackColor=System.Drawing.Color.FromArgb(249,250,244),ForeColor=System.Drawing.Color.FromArgb(66,78,55)};
            // Right-click offers only 退出; a left click opens the window and × hides it to the tray.
            trayExit=trayMenu.Items.Add("退出别漏了");
            trayExit.Click+=(s,e)=>Close();
            tray=new System.Windows.Forms.NotifyIcon{Icon=trayImage,Text="别漏了",ContextMenuStrip=trayMenu};
            tray.MouseClick+=(s,e)=>{if(e.Button==System.Windows.Forms.MouseButtons.Left)RestoreFromTray();};
            tray.Visible=true;
            ShowInTaskbar=false;
        }catch{RemoveTray();ShowInTaskbar=true;}
    }
    static int TrayCheck(){
        var host=new Application{ShutdownMode=ShutdownMode.OnExplicitShutdown};
        var t=new Tiny{Opacity=0,ShowActivated=false};
        t.InstallTray();t.Show();
        Expect(!t.ShowInTaskbar&&t.tray.Visible,"tray");
        Press(t.hideButton);Expect(!t.IsVisible&&t.tray.Visible,"hide");
        t.RestoreFromTray();Expect(t.IsVisible&&t.tray.Visible&&!t.ShowInTaskbar,"restore");
        Expect(t.trayMenu.Items.Count==1&&t.trayMenu.Items[0]==t.trayExit,"exit only");
        t.trayExit.PerformClick();Expect(t.ended&&t.tray==null,"exit");
        host.Shutdown();return 0;
    }
    Tiny(){
        LoadModel();
        WindowStyle=WindowStyle.None;AllowsTransparency=true;Background=Brushes.Transparent;
        ResizeMode=ResizeMode.NoResize;Topmost=true;ShowInTaskbar=true;
        using(var ico=typeof(Tiny).Assembly.GetManifestResourceStream("mouse.ico")){
            base.Icon=BitmapFrame.Create(ico,BitmapCreateOptions.PreservePixelFormat,BitmapCacheOption.OnLoad);
        }
        Width=320;SizeToContent=SizeToContent.Height;
        FontFamily=new FontFamily("Microsoft YaHei UI");UseLayoutRounding=true;TextOptions.SetTextFormattingMode(this,TextFormattingMode.Display);
        Title="别漏了";var area=SystemParameters.WorkArea;
        Left=Math.Max(area.Left,area.Right-Width-28);Top=area.Top+70;
        root=new Grid();Content=root;
        panel=new StackPanel();
        box=new Border{Margin=new Thickness(9),Background=B("#FFFFFF"),CornerRadius=new CornerRadius(17),
           BorderBrush=B("#DDE1CE"),BorderThickness=new Thickness(1),Child=panel,
           Effect=new System.Windows.Media.Effects.DropShadowEffect{ShadowDepth=2,BlurRadius=13,Color=Color.FromRgb(43,55,40),Opacity=0.18}};
        root.Children.Add(box);
        var bar=G(39,58,-1,31,31,31);bar.Height=46;bar.Margin=new Thickness(11,3,8,2);
        Put(bar,MouseFace(),0);var title=T("别漏了",16);title.FontWeight=FontWeights.Bold;Put(bar,title,1);
        count=T("",12,sage);count.HorizontalAlignment=HorizontalAlignment.Center;count.FontWeight=FontWeights.Bold;
        Put(bar,new Border{MinWidth=22,Height=21,Padding=new Thickness(6,0,6,0),HorizontalAlignment=HorizontalAlignment.Left,Background=B("#E3E9CE"),CornerRadius=new CornerRadius(10),Child=count},2);
        plus=I("M 8,2.5 V 13.5 M 2.5,8 H 13.5","添加待办",()=>{SetFold(false);Begin(null);},sage,"#E8EDD5");Put(bar,plus,3);
        fold=I(up,"收起／展开",()=>SetFold(!collapsed));Put(bar,fold,4);
        if(LiveSettings)InstallTray();
        hideButton=I(cross,tray==null&&!test?"关闭":"收起到托盘",()=>{if(tray!=null)Hide();else Close();});
        Put(bar,hideButton,5);
        StateChanged+=(s,e)=>{if(tray!=null&&WindowState==WindowState.Minimized)Hide();};
        bar.MouseLeftButtonDown+=(s,e)=>{if(e.ClickCount==2)SetFold(!collapsed);else if(e.LeftButton==MouseButtonState.Pressed)DragMove();};
        panel.Children.Add(bar);
        rows=new StackPanel{Margin=new Thickness(12,0,12,0)};
        view=new ScrollViewer{Content=rows,VerticalScrollBarVisibility=ScrollBarVisibility.Auto,HorizontalScrollBarVisibility=ScrollBarVisibility.Disabled,MaxHeight=Math.Max(144,Math.Min(386,area.Height-150))};
        panel.Children.Add(view);
        var foot=G(-1,52,66);foot.Margin=new Thickness(14,2,11,8);foot.Height=28;
        status=T("",11.5,muted);status.TextTrimming=TextTrimming.CharacterEllipsis;status.TextAlignment=TextAlignment.Center;status.Margin=new Thickness(6,0,6,0);
        var note=Btn(status,"查看说明或撤销刚才的删除",()=>{if(undo!=null){EditCard(undo,"restore");undo=null;Save();Refresh();}else if(!String.IsNullOrEmpty(status.Text)){Ask(status.Text.Contains("已处理 ")||status.Text.Contains("都处理好啦")?"progress":"info",(string)status.Tag??status.Text);}});
        note.HorizontalAlignment=HorizontalAlignment.Left;Put(foot,note,0);mode=Btn(T("",11.5,sage),"切换普通／智能模式",SwitchMode);Put(foot,mode,2);
        var manageText=T("管理",12,sage);manageText.TextAlignment=TextAlignment.Center;manageButton=Btn(manageText,"管理对话和设置",ShowManager);manageButton.Margin=new Thickness(0,0,4,0);Put(foot,manageButton,1);
        panel.Children.Add(foot);
        PreviewKeyDown+=(s,e)=>{
            if(e.Key==Key.Escape){if(writing){writing=false;Refresh();}else SetFold(!collapsed);e.Handled=true;}
            if(e.Key==Key.N&&Keyboard.Modifiers==ModifierKeys.Control){SetFold(false);Begin(null);e.Handled=true;}
        };
        Closed+=(s,e)=>{ended=true;CloseCore();RemoveTray();if(timer!=null)timer.Stop();};
        if(!test&&!demo){if(isolated)Read(file);if(!isolated){Read(file);var ff=Path.Combine(folder,"focus.txt");
            if(File.Exists(ff)){var lines=File.ReadAllLines(ff);if(lines.Length>0){recentSession=lines[0];sessions.AddRange(lines.Skip(1));}}}
            timer=new DispatcherTimer{Interval=TimeSpan.FromSeconds(1)};timer.Tick+=(s,e)=>{if(!writing&&!busy)Drain();};timer.Start();
            if(!isolated&&!trial){
                if(File.Exists(pinFile))pins.AddRange(File.ReadAllLines(pinFile).Distinct());ReadSettings();LoadRules();StartRecovery();StartSelection();
            }}
        if(LiveSettings&&!File.Exists(file)&&!File.Exists(GuideSeen)&&!File.Exists(pinFile)&&!existingInstall)guidePage=1;
        Refresh();
    }
    void Note(string t,string more=null){status.Text=t;status.Tag=more;}
    void SetFold(bool c){
        collapsed=c;view.Visibility=panel.Children[2].Visibility=c?Visibility.Collapsed:Visibility.Visible;
        var icon=Icon(c?down:up,muted);icon.HorizontalAlignment=HorizontalAlignment.Center;fold.Content=icon;
        if(!c)Fit();
    }
    void Fit(){
        if(test)return;
        Dispatcher.BeginInvoke(new Action(()=>{
            var wa=System.Windows.Forms.Screen.FromHandle(new System.Windows.Interop.WindowInteropHelper(this).Handle).WorkingArea;
            var source=PresentationSource.FromVisual(this);
            if(source==null)return;
            var toDips=source.CompositionTarget.TransformFromDevice;
            Point lo=toDips.Transform(new Point(wa.Left,wa.Top)),hi=toDips.Transform(new Point(wa.Right,wa.Bottom));
            if(Top+ActualHeight>hi.Y)Top=Math.Max(lo.Y,hi.Y-ActualHeight);
        }),DispatcherPriority.ContextIdle);
    }
    static void Sep(StackPanel p){p.Children.Add(new Border{Height=1,Background=B(line)});}
    void Begin(Item a){
        if(busy)return;
        if(writing)return;
        addingTo=a==null?recentSession:a.session;foldedGroups.Remove(addingTo);
        writing=true;editing=a;Refresh();
        if(a==null)view.ScrollToTop();
        if(!test)Dispatcher.BeginInvoke(new Action(()=>{if(editor!=null){editor.Focus();editor.CaretIndex=editor.Text.Length;editor.BringIntoView();}}),DispatcherPriority.Input);
    }
    void Toggle(Item a){EditCard(a,"toggle");Save();Refresh();}
    void Remove(Item a){if(!Ask("single",a.title))return;EditCard(a,"delete");undo=a;writing=false;Save();Refresh();}
    void Commit(){
        if(busy||editor==null)return;
        var text=editor.Text.Trim();if(text.Length==0){Note("先写一件事");return;}
        if(editing!=null)EditCard(editing,"rename",text);
        else foreach(var line in CoreRows(RunCore(new{role="paste",text}))){
            string name=Field(line,"title");
            bool done=On(line,"done");
            var old=items.FirstOrDefault(a=>a.session==addingTo&&!a.removed&&a.title==name);
            if(old!=null){if(done&&!old.manual)old.done=true;continue;}
            var created=new Item(Guid.NewGuid().ToString("N"),name,name){done=done,session=addingTo,manual=true};created.Stamp("手动添加");items.Add(created);
        }
        writing=false;undo=null;Save();Refresh();
    }
    void Composer(){
        Sep(rows);
        editor=new TextBox{Text=editing==null?"":editing.title,TextWrapping=TextWrapping.Wrap,
            AcceptsReturn=true,MinHeight=38,MaxHeight=113,FontSize=13.5,VerticalScrollBarVisibility=ScrollBarVisibility.Auto,
            Padding=new Thickness(5),BorderThickness=new Thickness(0),Background=B("#F6F7EF"),Foreground=B(ink),CaretBrush=B(sage)};
        AutomationProperties.SetName(editor,editing==null?"添加待办":"编辑待办");
        editor.Margin=new Thickness(0,7,0,0);
        editor.PreviewKeyDown+=(s,e)=>{if(e.Key==Key.Enter&&Keyboard.Modifiers==ModifierKeys.None&&e.ImeProcessedKey==Key.None){e.Handled=true;Commit();}};
        rows.Children.Add(editor);
        var tools=G(-1,31,31);tools.Height=38;
        var hint=T(editing!=null?"编辑待办":addingTo==""?"换行可加多条":SourceName(addingTo),11.5,muted);
        hint.TextTrimming=TextTrimming.CharacterEllipsis;Put(tools,hint,0);
        Put(tools,I(cross,"取消",()=>{writing=false;Refresh();}),1);
        Put(tools,I(tick,"保存到本机",Commit,sage,"#E4EBCF"),2);rows.Children.Add(tools);
    }
    readonly HashSet<string> openDone=new HashSet<string>();
    readonly Dictionary<string,Button> doneButtons=new Dictionary<string,Button>();
    void DoneHeading(Dictionary<string,object> node){
        var sid=Field(node,"sid");
        bool open=On(node,"open");
        var row=G(-1,18);
        var label=T(Field(node,"text"),11,"#76796D");
        label.Margin=new Thickness(5,0,1,0);Put(row,label,0);
        var arrow=Icon(open?up:down,"#919681");
        var small=new Viewbox{Width=12,Height=12,Child=arrow};
        Put(row,small,1);
        var button=Btn(row,(open?"收起":"展开")+Field(node,"text"),()=>{
            if(writing)return;
            PanelToggle(openDone,sid);
            Refresh();
        },"#00000000","#F4F5EC",5);
        button.HorizontalAlignment=HorizontalAlignment.Left;
        button.Margin=new Thickness(30,0,0,2);button.Height=25;
        doneButtons[sid]=button;
        rows.Children.Add(button);
    }
    Button manageButton;
    void Refresh(){
        DrawManager();
        Dictionary<string,object> plan;
        try{plan=PanelPlan();}
        catch{Note("暂时无法更新清单","请检查 Node.js 运行环境。原有待办仍保存在本机。");if(test)throw;return;}
        nudgeButtons.Clear();doneButtons.Clear();menus.Clear();shownGroups.Clear();pinButtons.Clear();groupButtons.Clear();rows.Children.Clear();editor=null;
        if(!writing)editing=null;
        openDone.IntersectWith(StringList(plan,"doneOpen"));
        count.Text=Field(plan,"count");
        Note(Field(plan,"status"));
        var modeText=T(Field(plan,"mode"),12,smart?sage:muted);modeText.TextAlignment=TextAlignment.Center;mode.Content=modeText;
        var index=items.Where(i=>!i.removed).ToDictionary(i=>i.key);
        if(guidePage>0&&!writing)DrawGuide();
        foreach(var node in NodeList(plan,"nodes")){
            switch(Field(node,"kind")){
                case "editor":Composer();break;
                case "heading":GroupHeading(node);break;
                case "completed":DoneHeading(node);break;
                case "empty":if(guidePage==0)EmptyPanel(On(node,"connect"));break;
                case "card":DrawCard(index[Field(node,"id")],node);break;
            }
        }
        if(undo==null&&!writing)ShowReceipt(recentSession);
        Fit();
    }
    void EmptyPanel(bool connect){
            Sep(rows);
            var empty=T("＋  记一件事",14,sage);empty.HorizontalAlignment=HorizontalAlignment.Center;
            if(connect){
                var guide=Btn(T("接入编程工具  ›",13,sage),"接入编程工具",BridgeWindow,"#F1F3EA");guide.Height=34;guide.Padding=new Thickness(14,0,14,0);
                guide.MinWidth=166;guide.HorizontalAlignment=HorizontalAlignment.Center;guide.Margin=new Thickness(4,12,4,0);rows.Children.Add(guide);
            }
            var start=Btn(empty,"添加待办",()=>Begin(null));start.Height=49;rows.Children.Add(start);
    }
    void DrawCard(Item a,Dictionary<string,object> node){
            Sep(rows);bool open=On(node,"expanded");
            string iconName=Field(node,"icon");bool done=iconName=="tick";
            bool canNudge=On(node,"showNudge");
            var row=G(30,-1,canNudge?25:0,23);row.MinHeight=42;
            var circle=new Border{Width=18,Height=18,HorizontalAlignment=HorizontalAlignment.Center,VerticalAlignment=VerticalAlignment.Center,
                BorderThickness=new Thickness(1.6),BorderBrush=B(a.done?sage:"#ABB492"),Background=B(a.done?sage:"#FFFFFF"),CornerRadius=new CornerRadius(10)};
            if(iconName=="cross")circle.Child=new Viewbox{Child=Icon(cross,muted),Margin=new Thickness(1)};
            if(done)circle.Child=new Viewbox{Child=Icon(tick,"White"),Margin=new Thickness(1)};
            var check=Btn(circle,Field(node,"checkLabel"),()=>Toggle(a));check.Height=32;check.VerticalAlignment=VerticalAlignment.Top;check.Margin=new Thickness(0,5,0,0);Put(row,check,0);
            var label=T(Field(node,"text"),14,done?"#7E8370":ink);label.Margin=new Thickness(5,9,1,9);
            if(On(node,"strike"))label.TextDecorations=TextDecorations.Strikethrough;
            if(open){label.TextWrapping=TextWrapping.Wrap;label.LineHeight=22;}
            else {label.TextTrimming=TextTrimming.CharacterEllipsis;label.Text=Regex.Replace(label.Text,@"\s+"," ");}
            Action flip=()=>{if(!expanded.Remove(a))expanded.Add(a);Refresh();};
            var title=Btn(label,Field(node,"expandLabel"),flip,"#00000000","#F8F9F1",caption:false);title.ToolTip=null;
            AutomationProperties.SetName(title,a.title);Put(row,title,1);
            var arrow=I(open?up:down,open?"收起":"展开",flip,"#90957F");arrow.Width=23;Put(row,arrow,3);
            if(canNudge)Put(row,NudgeButton(a.session,a),2);
            rows.Children.Add(row);
            if(open){
                DrawRecord(Field(node,"record"));
                var more=G(-1,34,34);if(On(node,"showFollow"))Put(more,FollowButton(a,node),0);more.Margin=new Thickness(0,-2,0,6);
                Put(more,I(edit,"编辑",()=>Begin(a),sage),1);
                Put(more,I(trash,"删除",()=>Remove(a),"#A26A72"),2);rows.Children.Add(more);
            }
    }
    bool busy,showSources;

    readonly System.Web.Script.Serialization.JavaScriptSerializer json=new System.Web.Script.Serialization.JavaScriptSerializer();
    readonly Queue<string> pending=new Queue<string>();
    readonly Dictionary<string,string> context=new Dictionary<string,string>();
    static string channel {get{return (existingInstall?"TinyTodo_Daily3_":"TinyTodo_Contest1_")+System.Security.Principal.WindowsIdentity.GetCurrent().User.Value+(test?"_test":demo?"_demo":trial?"_google_trial_"+new DirectoryInfo(folder).Name:isolated?"_offline_run":"");}}
    const string reminder="[别漏了·收工核对]";
    readonly Dictionary<string,Action<string>> replies=new Dictionary<string,Action<string>>();
    readonly HashSet<string> watching=new HashSet<string>();
    readonly HashSet<string> returned=new HashSet<string>();
    static bool bridgeSent=false;
    static void Output(string s){bridgeSent=true;
        var bytes=new System.Text.UTF8Encoding(false).GetBytes(s+"\n");
        var stream=Console.OpenStandardOutput();stream.Write(bytes,0,bytes.Length);stream.Flush();
    }
    static bool autoGoogle,freeOnly;
    static int Forward(bool start,bool google){
        try{
            string src=new StreamReader(Console.OpenStandardInput(),System.Text.Encoding.UTF8).ReadToEnd();
            if(src.Length>2000000)return 0;
            var js=new System.Web.Script.Serialization.JavaScriptSerializer();
            var obj=js.Deserialize<Dictionary<string,object>>(src);
            if(bridge!=""){
                // The MoonBit engine converts each tool's event into the common shape.
                var converted=RunCore(new{role="convert",app=bridge,forced=forcedEvent,@event=obj});
                if(!On(converted,"ok"))return 0;
                obj=(Dictionary<string,object>)converted["event"];
            }
            if(google&&!GoogleEvent(obj))return 0;
            string type=Field(obj,"hook_event_name"),sid=Field(obj,"session_id");
            if(bridge=="claudecode")ReadClaudeRecord(obj,type);
            if(!test&&!isolated&&!trial&&!google&&bridge==""){
                Guid identifier;
                if(!Guid.TryParseExact(sid,"D",out identifier)||!String.IsNullOrEmpty(Field(obj,"agent_id")))return 0;
                string sessionFolder=Path.Combine(folder,"new-sessions");
                string ticket=Path.Combine(sessionFolder,identifier.ToString("D")+".active");
                if((!existingInstall||delivery!="")&&type=="UserPromptSubmit"&&!File.Exists(ticket)){
                    Directory.CreateDirectory(sessionFolder);File.WriteAllText(ticket,"TinyTodo");
                }
                if(type=="SessionStart"){
                    if(Field(obj,"source")=="startup"){
                        Directory.CreateDirectory(sessionFolder);
                        File.WriteAllText(ticket,"TinyTodo");
                    }
                    else return 0;
                }
                if(!File.Exists(ticket))return 0;
            }
            if(sid==""||sid.Length>180||!(type=="UserPromptSubmit"||type=="Stop"||type=="SessionStart")||Field(obj,"agent_id")!="")return 0;
            string field=type=="Stop"?"last_assistant_message":"prompt";
            string value=Field(obj,field).Trim();
            if((type=="UserPromptSubmit"&&Forbidden(value)&&!value.StartsWith(ChoiceTag,StringComparison.Ordinal))||value.Length>48000)return 0;
            bool active=obj.ContainsKey("stop_hook_active")&&object.Equals(obj["stop_hook_active"],true);
            var subset=new Dictionary<string,string>{{"session_id",sid},{"hook_event_name",type},{field,value},{"continued",active?"1":""}};
            if(delivery!=""||(!google&&bridge==""&&!test)){subset["delivery"]=delivery==""?"hook":delivery;subset["turn_id"]=Field(obj,"turn_id");}
            if(bridge!=""||google){
                // The window cleans and masks the caption when it arrives.
                string caption=PickField(obj,"session_title","sessionTitle","conversationTitle","conversation_title","chatTitle","chat_title");
                if(caption.Length>150)caption="";
                if(caption!="")subset["caption"]=caption;
                if(Field(obj,"cursorStop")=="1")subset["cursorStop"]="1";
                if(Field(obj,"generation_id")!="")subset["generation_id"]=Field(obj,"generation_id");
            }
            if(google){
                subset.Add("antigravity",Field(obj,"hookEventName"));
                if(autoGoogle)subset["autoGoogle"]="1";
            }
            using(var p=new System.IO.Pipes.NamedPipeClientStream(".",channel,System.IO.Pipes.PipeDirection.InOut,System.IO.Pipes.PipeOptions.Asynchronous,System.Security.Principal.TokenImpersonationLevel.Identification)){
                try{p.Connect(test?3000:350);}
                catch(TimeoutException){
                    if(delivery=="follow"||delivery=="recover")return 4;
                    if(!start||test||(google?type!="SessionStart"&&!((autoGoogle||trial)&&type=="UserPromptSubmit"):type!="UserPromptSubmit"&&type!="SessionStart"))return 0;
                    var launch=new System.Diagnostics.ProcessStartInfo(System.Diagnostics.Process.GetCurrentProcess().MainModule.FileName,isolated?"--window --offline"+(keep?" --keep":""):trial?"--window --trial":"--window"){UseShellExecute=true};
                    System.Diagnostics.Process.Start(launch).Dispose();p.Connect(4400);
                }
                var writer=new StreamWriter(p,new System.Text.UTF8Encoding(false));writer.WriteLine(js.Serialize(subset));writer.Flush();
                var answer=new StreamReader(p,System.Text.Encoding.UTF8).ReadLineAsync();
                bool answered=answer.Wait(type=="Stop"?42000:2500);
                if(!answered&&delivery!="")return 4;
                if(answered&&type=="Stop"&&!String.IsNullOrWhiteSpace(answer.Result)){
                    var result=js.Deserialize<Dictionary<string,object>>(answer.Result);
                    var reason=Field(result,"reason");
                    if(!active&&Field(result,"decision")=="block"&&reason.StartsWith(reminder)&&reason.Length<1600)
                        Output(bridge!=""?BridgeAnswer(bridge,reason):google?js.Serialize(new{decision="continue",reason=googleNotice}):js.Serialize(new{decision="block",reason=reason}));
                }
            }
        }catch(Exception ex){if(test)File.WriteAllText(Path.Combine(folder,"relay-test.txt"),ex.ToString());return test?3:delivery!=""?4:0;}
        return 0;
    }
    // No listener touches an application. The approved sender supplies just a prompt or final answer.
    void Listen(){
        for(int n=0;n<4;n++)StartListener();
    }
    void StartListener(){
        var t=new System.Threading.Thread(()=>{
            while(true){
                try{
                    var sec=new System.IO.Pipes.PipeSecurity();
                    sec.AddAccessRule(new System.IO.Pipes.PipeAccessRule(System.Security.Principal.WindowsIdentity.GetCurrent().User,System.IO.Pipes.PipeAccessRights.FullControl,System.Security.AccessControl.AccessControlType.Allow));
                    using(var pipe=new System.IO.Pipes.NamedPipeServerStream(channel,System.IO.Pipes.PipeDirection.InOut,4,System.IO.Pipes.PipeTransmissionMode.Byte,System.IO.Pipes.PipeOptions.Asynchronous,4096,4096,sec)){
                        pipe.WaitForConnection();
                        var read=new StreamReader(pipe,System.Text.Encoding.UTF8).ReadLineAsync();
                        if(!read.Wait(3000)||read.Result==null||read.Result.Length>320000)continue;
                        var done=new System.Threading.Tasks.TaskCompletionSource<string>();
                        var message=read.Result;
                        Dispatcher.BeginInvoke(new Action(()=>{
                            try{
                                var obj=json.Deserialize<Dictionary<string,object>>(message);
                                string token=Guid.NewGuid().ToString("N");
                                obj["token"]=token;
                                bool stop=Field(obj,"hook_event_name")=="Stop";
                                if(stop&&!writing&&!configuring)replies[token]=v=>done.TrySetResult(v);
                                pending.Enqueue(json.Serialize(obj));
                                if(!stop||writing||configuring)done.TrySetResult("{}");
                                Drain();
                            }catch{done.TrySetResult("{}");}
                        }));
                        string result=done.Task.Wait(41000)?done.Task.Result:"{}";
                        var writer=new StreamWriter(pipe,new System.Text.UTF8Encoding(false));
                        writer.WriteLine(result);writer.Flush();
                    }
                } catch(Exception ex){if(test)File.WriteAllText(Path.Combine(folder,"pipe-test.txt"),ex.ToString());System.Threading.Thread.Sleep(500);}
            }
        });t.IsBackground=true;t.Start();
    }
    static string Field(Dictionary<string,object> d,string name){
        object o;return d!=null&&d.TryGetValue(name,out o)&&o is string?(string)o:"";
    }
    static bool Forbidden(string s){
        return String.IsNullOrWhiteSpace(s)||s.StartsWith("<")||s.StartsWith("# AGENTS")||s.StartsWith("[任务结束审核]")||s.StartsWith(reminder)||s.Contains("<environment_context>")||s.Contains("<permissions instructions>");
    }
    // Masking lives in the engine. Short texts such as window titles repeat every second, so remember them.
    static readonly Dictionary<string,string> scrubbed=new Dictionary<string,string>();
    static string Scrub(string s){
        if(String.IsNullOrEmpty(s))return "";
        lock(scrubbed){string hit;if(scrubbed.TryGetValue(s,out hit))return hit;}
        var clean=Field(RunCore(new{role="scrub",text=s}),"text");
        lock(scrubbed){if(scrubbed.Count>=512)scrubbed.Clear();if(s.Length<=300)scrubbed[s]=clean;}
        return clean;
    }
    IEnumerable<Item> ForSession(string sid){
        return items.Where(i=>i.session==sid&&!i.removed);
    }
    void AddAuto(string sid,string title,string raw,string writer="本机规则",string original=null){
        if(String.IsNullOrWhiteSpace(title)||String.IsNullOrWhiteSpace(raw))return;
          var admitted=RunCore(new{role="candidate",title,raw,
              existing=items.Where(a=>a.session==sid).Select(a=>new{id=a.key,a.title,
                  original=a.original??"",signature=a.sign,removed=a.removed,held=a.hold,
                  manual=a.manual,closed=a.cancelled||a.done}).ToArray()});
          title=Field(admitted,"title");
          if(Field(admitted,"action")=="reopen"){
              var old=items.Single(a=>a.session==sid&&a.key==Field(admitted,"id"));
              old.done=false;old.cancelled=false;old.proof="";old.title=title;old.original=original??raw;old.sign=Field(admitted,"sign");return;
          }
          if(Field(admitted,"action")!="insert")return;
        var created=new Item(Guid.NewGuid().ToString("N"),title.Trim(),original??raw){session=sid,sign=Field(admitted,"sign")};created.Stamp(writer);items.Add(created);
    }
    readonly Dictionary<string,string> reviewNotes=new Dictionary<string,string>();
    void ReviewNotice(string sid,string message){
        reviewNotes[sid]=message;
        if(sid==recentSession&&undo==null)ShowReceipt(sid);
    }
    void ShowReceipt(string sid){
        string message;
        if(!reviewNotes.TryGetValue(sid,out message))return;
        var open=ForSession(sid).Where(Followable).ToList();
        if(open.Count==0||paused.Contains(sid)||hiddenGroups.Contains(sid)){reviewNotes.Remove(sid);return;}
        Note(message,message+"。当前对话还有 "+open.Count+" 项待核对。每轮最多提醒一次。发送提醒不代表助手已完成工作。");
    }
    void CheckNotice(){
        CheckNudgeButtons();
        string sid="notice-test",old=recentSession;recentSession=sid;
        AddAuto(sid,"修改确认说明","修改确认说明");watching.Add(sid);
        var result=Review(sid,"还没有修改。",false);
        Expect(result.Contains("block")&&result.Contains("修改确认说明"),"review");
        Refresh();Expect(status.Text.Contains("已提醒"),"visible");
        Expect(Review(sid,"还没做。",true)=="{}"&&status.Text.Contains("仍有待办"),"one retry");
        Refresh();Expect(status.Text.Contains("仍有待办"),"persists");
        returned.Remove(sid);Expect(Review(sid,"需要你确认。",false)=="{}"&&status.Text.Contains("待确认"),"waiting");
        ForSession(sid).Single().done=true;Refresh();Expect(!reviewNotes.ContainsKey(sid),"resolved");
        watching.Remove(sid);items.RemoveAll(x=>x.session==sid);recentSession=old;Refresh();
    }
    void CheckReports(){
        const string id="report-test";
        Action<string> say=x=>Local(id,true,x),end=x=>Local(id,false,x);
        say("如果改完又想改回上一版 那它会怎么记");say("刚刚那个问句应该记入待办吗？");
        say("如果它怎么没自动划掉待办");say("我是说 它怎么没自动划掉待办 这一条");
        say("它怎么自动划掉待办？");say("你看你又停了");
        Expect(!ForSession(id).Any(),"consultation");
        say("它怎么没自动划掉待办");say("它怎么没自动划掉待办？");
        var r=ForSession(id).Single();Expect(r.title=="排查待办未自动划掉的问题","report");
        end("准备排查待办未自动划掉的问题");Expect(!r.done,"intent");
        end("已完成：排查待办未自动划掉的问题");Expect(r.done,"report done");
        var a=new Item("temp","改成鼠尾草绿","原文"){session=id,manual=true};items.Add(a);
        end("没有改成鼠尾草绿");end("已完成：改成深绿");end("已完成：改成鼠尾草绿？");
        Local("other",false,"已完成：改成鼠尾草绿");Expect(!a.done,"no guess");
        end("日常版和参赛版都用上了低饱和的鼠尾草绿。");Expect(a.done&&a.original=="原文"&&a.title=="改成鼠尾草绿","manual result");
        Toggle(a);end("已完成：改成鼠尾草绿");Expect(!a.done&&a.hold,"uncheck");
        a.hold=false;end("已完成：改成鼠尾草绿");Expect(a.done,"manual exact");
        items.RemoveAll(i=>i.session==id);
    }
    void CheckRules(){
        string wk="wish-check";
        Local(wk,true,"我希望工具图标折叠在任务栏右下角");
        Expect(ForSession(wk).Single().title=="工具图标常驻托盘","tray wish");
        Local(wk,true,"我希望它一直在托盘里");
        Expect(ForSession(wk).Count()==1,"duplicate wish");
        Local(wk,true,"刚刚的也没记录");
        Expect(ForSession(wk).Last().title=="排查待办漏记","report");
        Local(wk,true,"我希望能获奖");
        Local(wk,true,"我希望按钮居中可以吗？");
        Expect(ForSession(wk).Count()==2,"idle");
        Local(wk,true,"我希望侧栏自动收起");
        Expect(ForSession(wk).Last().title=="侧栏自动收起","panel");
        Local(wk,false,"工具图标常驻托盘已启用。已查明并排查待办漏记的原因。");
        Expect(ForSession(wk).Count(i=>i.done)==2,"evidence");
        items.RemoveAll(i=>i.session==wk);
        string key="feedback-check";
        Local(key,true,"自动记录的修复通过了测试。这个改了吗");
        Expect(!ForSession(key).Any(),"no quoted status");
        Local(key,true,"管理也换成圆角的弹窗");
        Local(key,true,"右键标题的弹窗也是丑丑的");
        Local(key,true,"已删除的对话在管理里面还能点删除 但是点了也没用");
        Local(key,true,"暂停再恢复会自动认为恢复的那个窗口是当前窗口");
        Expect(ForSession(key).Count()==4,"natural requests");
        Local(key,false,"管理窗口已经改成圆角。标题右键菜单已换成鼠尾草绿。");
        Expect(ForSession(key).Count(a1=>a1.done)==2,"natural evidence");
        Local(key,false,"准备处理恢复记录时保留当前对话");
        Expect(!ForSession(key).Last().done,"intent alone");
        items.RemoveAll(i=>i.session==key);
        string id="rules-local";
        Action<string> say=s=>Local(id,true,s),end=s=>Local(id,false,s);
        say("为什么删除的弹窗这么丑 改成和整体ui相匹配的");
        var a=ForSession(id).Single();Expect(a.title=="删除弹窗与整体界面风格一致"&&a.original.StartsWith("为什么"),"context");
        say("可以");say("已完成："+a.title);end("可以");end("我会改好");end("用户已同意");
        Expect(!a.done,"consent not delivery");
        Action<bool,string> fake=(user,s)=>Changes(id,user,s,json.Serialize(new{changes=new[]{new{action="done",id=a.key,quote=s}}}));
        fake(true,"已经改好");fake(false,"可以");fake(false,"用户已同意");fake(false,"我会改好");Expect(!a.done,"reject false evidence");
        end("已完成："+a.title);Expect(a.done,"clear reply");
        say("为啥底部那些按钮的字不在底色正中间啊");
        var b=ForSession(id).Last();Expect(b.title=="排查底部按钮文字偏移","alignment");
        say("如果窗口打不开怎么办");say("按钮会不会没反应");say("我觉得这挺好");say("排查的问题会不会列入待办？");
        Expect(ForSession(id).Count()==2,"hypothetical");
        string feature="我觉得需要排查的问题也要算进待办";
        say(feature);say(feature+" 这条也没进待办");
        Expect(ForSession(id).Count()==3&&ForSession(id).Last().title=="把需要排查的问题列入待办","explicit request once");
        say("我觉得需要排查的问题不应该算进待办");say("现在它是怎么判断的？");
        Expect(ForSession(id).Count()==3,"no extra items");
        say("设置窗口又打不开了");Expect(ForSession(id).Last().title=="排查设置窗口打不开","fault");
        end("已完成：排查底部按钮文字偏移");Expect(b.done&&!ForSession(id).Last().done,"partial");
        items.RemoveAll(x=>x.session==id);
    }
    // Only compare supported, concrete UI actions. Keep qualifiers such as placement.
    void CheckCoverage(){
        const string id="case-ui";
        string request="点击设置之后弹出窗口 按类型分类对话 顶上有搜索栏可以搜索标题 可以按类型筛选";
        string partial="两版都已启用。\n点击「设置」会弹出独立窗口：\n- 顶部搜索对话标题\n- 按类型分组";
        Local(id,true,request);Expect(ForSession(id).Count()==4,"four actions");
        Local(id,false,partial);Expect(ForSession(id).Count(a=>a.done)==3,"partial evidence");
        Local(id,false,"尚未完成。\n按类型筛选");Expect(!ForSession(id).Last().done,"negative");
        Local(id,false,"已完成：可以按类型筛选");Expect(ForSession(id).All(a=>a.done),"exact quoted permission");
        items.RemoveAll(i=>i.session==id);
        AddAuto(id,request,request);Local(id,false,partial);Expect(!ForSession(id).Single().done,"keep partial bundle");
        Local(id,false,partial+"、筛选");Expect(ForSession(id).Single().done,"complete bundle");
        items.RemoveAll(i=>i.session==id);
        string limit="关闭按钮放进顶栏 不要放在外面";AddAuto(id,limit,limit);
        Local(id,false,"示例：已完成："+limit);Local(id,false,"已完成："+limit+"，其实没做好");Expect(!ForSession(id).Single().done,"no false completion");
        Local(id,false,"已完成："+limit);Expect(ForSession(id).Single().done,"exact negative constraint");
        items.RemoveAll(i=>i.session==id);
    }


    // Local reading of one message, decided by the engine (pipeline.mbt).
    void Local(string sid,bool user,string content){
        if(user&&String.IsNullOrWhiteSpace(content))return;
        ApplyFlow(sid,user,RunCore(Request(sid,user,content,"","local",null)));
    }
    // Keep a bounded, per-chat memory even when a short user request was
    // resolved locally. No document bodies or new history are loaded here.
    // One message for the engine: the chat's tasks, memory and follow-up state,
    // plus the person's rule settings.
    Dictionary<string,object> Request(string sid,bool user,string text,string via,string role,object extra,bool choice=false){
        string memory;turnMemory.TryGetValue(sid,out memory);
        string recentId;turnTask.TryGetValue(sid,out recentId);
        string subject;turnObject.TryGetValue(sid,out subject);
        var request=new Dictionary<string,object>{
            {"role",role},{"user",user},{"text",text},{"via",via},{"choice",choice},{"demo",demo},{"now",NowMs()},
            {"memory",memory??"{}"},{"items",TurnItems(sid)},{"watching",watching.Contains(sid)},{"stopped",stoppedChats.Contains(sid)},
            {"recentId",recentId??""},{"subject",subject??""},{"smart",smart},{"customGuide",CustomGuide},
            {"edited",Edited(0)},{"editedIgnore",Edited(1)},{"editedDone",Edited(2)},
            {"words",Phrases(ruleWords[0]).ToArray()},{"ignore",Phrases(ruleWords[1]).ToArray()},
            {"completionWords",Phrases(ruleWords[2]).ToArray()},{"defaults",defaults[0].Split('、')}};
        if(extra!=null)foreach(var p in extra.GetType().GetProperties())request[p.Name]=p.GetValue(extra,null);
        return request;
    }
    Dictionary<string,object> Pipeline(string sid,bool user,string text,string via,bool choice,object extra){
        var r=RunCore(Request(sid,user,text,via,"message",extra,choice));
        if(On(r,"clearAim"))turnTask.Remove(sid);
        if(user&&extra==null)inspections.Remove(sid);
        switch(Field(r,"stopped")){case "add":stoppedChats.Add(sid);break;case "remove":stoppedChats.Remove(sid);break;}
        ApplyFlow(sid,user,r);
        return r;
    }
    // Applies the engine's changes in order: tasks, memory, focus, follow-up, notes.
    void ApplyFlow(string sid,bool user,Dictionary<string,object> r){
        KeepMemory(sid,r);
        object subject;
        if(r.TryGetValue("subject",out subject)&&subject is string){if((string)subject=="")turnObject.Remove(sid);else if(turnObject.Count<128||turnObject.ContainsKey(sid))turnObject[sid]=(string)subject;}
        var temp=ApplyOps(sid,NodeList(r,"ops"));
        // The open list before the message names new tasks by their real ids too.
        if(r.ContainsKey("before"))r["before"]=StringList(r,"before").Select(b=>{
            foreach(var t in temp)if(b.StartsWith(t.Key,StringComparison.Ordinal))return t.Value+b.Substring(t.Key.Length);
            return b;
        }).ToArray();
        var aim=r.ContainsKey("aim")?r["aim"] as Dictionary<string,object>:null;
        if(aim!=null){
            var ids=aim.ContainsKey("ids")?StringList(aim,"ids"):new string[0];
            var titles=aim.ContainsKey("titles")?StringList(aim,"titles"):new string[0];
            if(ids.Length>0)Aim(sid,ForSession(sid).Where(t=>ids.Contains(t.key)));
            else if(titles.Length>0)Aim(sid,ForSession(sid).Where(t=>titles.Contains(t.title)));
        }
        if(On(r,"clearReturned"))returned.Remove(sid);
        if(On(r,"watching"))watching.Add(sid);else watching.Remove(sid);
        if(On(r,"checked"))inspections.Remove(sid);
        var seen=r.ContainsKey("inspect")?r["inspect"] as Dictionary<string,object>:null;
        if(seen!=null&&inspections.Count<128)inspections[sid]=Tuple.Create(Field(seen,"text"),seen["assessment"],On(seen,"needs"));
        if(Field(r,"remember")!="")RememberTurn(sid,Field(r,"remember"));
        if(On(r,"rememberEdit"))RememberEdit(sid,StringList(r,"before").ToList());
        foreach(var n in NodeList(r,"notes"))Note(Field(n,"title"),Field(n,"detail"));
        if(On(r,"save")){Save();Refresh();}
    }
    void RememberTurn(string sid,string text){
        string prev;context.TryGetValue(sid,out prev);
        var combined=prev+"\n"+text;
        context[sid]=combined.Length>4500?combined.Substring(combined.Length-4500):combined;
    }
    readonly Queue<string> mockResults=new Queue<string>();
    async System.Threading.Tasks.Task<string> Query(string sid,bool user,string text){
        if(test&&mockResults.Count>0)return mockResults.Dequeue();
        if(test||demo||isolated||trial)throw new InvalidOperationException("No network during self-test");
        string prev;context.TryGetValue(sid,out prev);
        var tasks=ForSession(sid).Where(a=>!a.done&&!a.cancelled&&!a.manual).Select(a=>new{id=a.key,title=a.title,locked=a.manual,follow=a.follow}).Take(100).ToArray();
        string focus;turnTask.TryGetValue(sid,out focus);
        var selected=profile;var preference=UserGuide();
        var request=RunCore(new{role="model-data",user,custom=CustomGuide,currentTask=focus??"",tasks,previous=prev??"",current=text,guide=preference});
        string data=Field(request,"data");
        if(existingInstall&&selected==null){string viaProvider=Field(request,"provider");return await System.Threading.Tasks.Task.Run(()=>ProviderRequest(viaProvider));}
        return await System.Threading.Tasks.Task.Run(()=>ModelApi.Send(selected,data,null,preference));
    }
    void Changes(string sid,bool user,string text,string answer,string writer="智能模型"){
        ApplyFlow(sid,user,RunCore(Request(sid,user,text,"","changes",new{answer,writer})));
    }
    readonly Dictionary<string,string> cursorReady=new Dictionary<string,string>();
    readonly Dictionary<string,string> cursorTurns=new Dictionary<string,string>();
    async void Drain(){
        if(configuring||writing||busy||pending.Count==0)return;
        busy=true;
        while(pending.Count>0){
            string finishSession="",finishTurn="";bool persistAnswer=false;string intake="";bool fail=false;string token="",result="{}",verdict="";
            try{
                var e=json.Deserialize<Dictionary<string,object>>(pending.Dequeue());
                token=Field(e,"token");
                string type=Field(e,"hook_event_name"),sid=Field(e,"session_id");bool user=type=="UserPromptSubmit";
                if(Field(e,"antigravity")!=""&&!AcceptGoogle(e))continue;
                if(Field(e,"antigravity")!="")platforms[sid]="Antigravity";
                if(paused.Contains(sid)||(!user&&awaitNew.Contains(sid)))continue;
                if(Field(e,"caption")!=""){var shownCaption=Field(RunCore(new{role="caption",text=Field(e,"caption")}),"caption");if(shownCaption!="")captions[sid]=shownCaption;}
                if(type=="SessionStart"&&sid!=""){FocusChat(sid);continue;}
                if(sid.StartsWith("link/cursor/")){
                    string generation=Field(e,"generation_id"),previous;
                    if(user){cursorReady.Remove(sid);cursorTurns[sid]=generation;}
                    if(!user){
                        if(!cursorTurns.TryGetValue(sid,out previous)||(previous!=""&&generation!=""&&generation!=previous))continue;
                        if(Field(e,"cursorStop")=="1"){
                            string finalText;
                            cursorTurns.Remove(sid);
                            if(cursorReady.TryGetValue(sid,out finalText)&&Field(e,"continued")!="1"&&replies.ContainsKey(token))
                                result=Review(sid,finalText,false);
                            cursorReady.Remove(sid);
                            continue;
                        }
                        cursorReady.Remove(sid);
                    }
                }
                if(sid==""||(!user&&type!="Stop")||Field(e,"agent_id")!="")continue;
                string text=Scrub(Field(e,user?"prompt":"last_assistant_message").Trim());
                bool choice=user&&text.StartsWith(ChoiceTag,StringComparison.Ordinal);
                if(user&&(choice||text.StartsWith(">")||text.Contains("\n>"))){
                    text=Field(RunCore(new{role="reply",text}),"text");
                }
                if(user&&Forbidden(text))continue;
                if(user&&awaitNew.Remove(sid)){hiddenGroups.Remove(sid);WriteSettings();}
                string via=Field(e,"delivery");
                if(Field(e,"scope")!=""){
                    string from,cutoff,at=Field(e,"at");
                    if(!scopes.TryGetValue(Field(e,"scope"),out from)||String.CompareOrdinal(at,from)<0||
                       (since.TryGetValue(sid,out cutoff)&&String.CompareOrdinal(at,cutoff)<0))continue;
                }
                if(via!=""&&Duplicate(sid,Field(e,"turn_id"),user,text,via)){
                    if(user&&via=="hook"&&!liveTurns.ContainsKey(sid)&&ValidTurn(Field(e,"turn_id"))&&!sid.Contains("/"))
                        liveTurns[sid]=Field(e,"turn_id");
                    string saved;
                    if(!user&&via=="hook"&&replies.ContainsKey(token)&&Field(e,"continued")!="1"&&
                        recoveredVerdicts.TryGetValue(sid,out saved)&&saved==Field(e,"turn_id")+"|"+text){
                        recoveredVerdicts.Remove(sid);
                        result=TakeNudge(sid,Field(e,"turn_id"),text,false,false)??Review(sid,text,false);
                    }
                    continue;
                }
                if(user&&via=="follow"&&existingInstall&&Regex.IsMatch(sid,@"^[0-9a-fA-F-]{36}$")){
                    try{string directory=Path.Combine(folder,"observed");Directory.CreateDirectory(directory);
                        File.WriteAllText(Path.Combine(directory,sid+".seen"),"");}catch(IOException){}
                }
                if(user){
                    BeginNudgeTurn(sid,Field(e,"turn_id"),via);
                    recoveredVerdicts.Remove(sid);reviewNotes.Remove(sid);FocusChat(sid);
                }
                // Reminders the window sent itself are never replies to check.
                if(!user&&text.StartsWith(reminder))continue;
                if(!user&&via=="hook")RestoreReview(sid,Field(e,"turn_id"));
                // The MoonBit engine decides the whole message (pipeline.mbt).
                var flow=Pipeline(sid,user,text,via,choice,null);
                if(Field(flow,"next")=="model"){
                    Note("整理中…");
                    var before=StringList(flow,"before");
                    try{
                        var writer=WriterName(profile);
                        var answer=await Query(sid,user,text);
                        flow=Pipeline(sid,user,text,via,choice,new{phase="model",answer,writer,before});
                        if(On(flow,"broken")){failure="模型暂不可用";fail=true;}
                    }catch(Exception ex){
                        failure=ex is ModelError?ex.Message:"模型暂不可用";fail=true;
                        flow=Pipeline(sid,user,text,via,choice,new{phase="failed",before});
                    }
                }
                verdict=Field(flow,"verdict");intake=Field(flow,"intake");
                if(Field(flow,"next")=="skip")continue;
                if(Field(flow,"next")=="empty"){
                    TakeNudge(sid,Field(e,"turn_id"),text,true,true);
                    result=Review(sid,text,Field(e,"continued")=="1");continue;
                }
                if(user)Save();
                else{finishSession=sid;finishTurn=Field(e,"turn_id");persistAnswer=true;}
                Refresh();
                if(!user&&sid.StartsWith("link/cursor/")&&(verdict==""||verdict=="continue"))cursorReady[sid]=text;
                if(!user&&via=="follow"&&(verdict==""||verdict=="continue"||(verdict=="allow"&&nudges.ContainsKey(sid))))recoveredVerdicts[sid]=Field(e,"turn_id")+"|"+text;
                if(!user&&via=="hook"&&(test||replies.ContainsKey(token))){
                    var requested=TakeNudge(sid,Field(e,"turn_id"),text,Field(e,"continued")=="1",verdict=="wait");
                    if(requested!=null){result=requested;continue;}
                }
                if(!user&&via!="follow"&&(!sid.StartsWith("link/")||sid.StartsWith("link/other/")||sid.StartsWith("link/gemini/")||sid.StartsWith("link/opencode/")||sid.StartsWith("link/copilot/")||sid.StartsWith("link/claudecode/"))&&(demo||test||replies.ContainsKey(token))&&(verdict==""||verdict=="continue"))result=Review(sid,text,Field(e,"continued")=="1");
                if(!user&&verdict=="wait")ReviewNotice(sid,"待确认 · 保留待办");
                else if(!user&&ForSession(sid).Any(t=>Followable(t)&&!t.hold)){
                    if(verdict=="allow")ReviewNotice(sid,"本轮未催 · 模型判定可结束");
                    else if(via=="follow")ReviewNotice(sid,"仅补记 · 未收到催办机会");
                    else if(!watching.Contains(sid)&&!returned.Contains(sid))ReviewNotice(sid,"未催办 · 本轮未开启跟进");
                }
                if(intake!=""&&sid==recentSession&&undo==null)Note(intake);if(fail)Note("已用普通模式 · 查看原因",failure+"。本条已用普通模式整理，可在管理中修改模型设置。");
                if(trial)TraceTrial("items="+ForSession(sid).Count()+" done="+ForSession(sid).Count(v=>v.done));
            }catch(Exception ex){
                if(test)File.AppendAllText(Path.Combine(folder,"runtime-test.txt"),ex.ToString());
                Note("自动核对失败 · 点击查看","请确认已安装 Node.js 20 或更新版本。为避免误催，本次未发送补做请求。");
            }
            finally{
                if(persistAnswer){
                    string turn;
                    if(liveTurns.TryGetValue(finishSession,out turn)&&turn==finishTurn&&
                       (!nudges.ContainsKey(finishSession)||!recoveredVerdicts.ContainsKey(finishSession)))
                        liveTurns.Remove(finishSession);
                    if(!liveTurns.ContainsKey(finishSession))nudges.Remove(finishSession);
                    Save();
                }
                Action<string> reply;
                if(replies.TryGetValue(token,out reply)){replies.Remove(token);reply(result);}
                if(demo&&result!="{}")Note("演示 · 发现遗漏，已请 AI 补做");
            }
        }
        busy=false;
    }
    void Capture(string name){
        root.Measure(new Size(320,double.PositiveInfinity));root.Arrange(new Rect(0,0,320,root.DesiredSize.Height));root.UpdateLayout();
        var pic=new RenderTargetBitmap(640,(int)Math.Ceiling(2*root.ActualHeight),192,192,PixelFormats.Pbgra32);pic.Render(root);
        var enc=new PngBitmapEncoder();enc.Frames.Add(BitmapFrame.Create(pic));
        using(var f=File.Create(Path.Combine(folder,name+".png")))enc.Save(f);
    }
    static void Expect(bool ok,string description){if(!ok)throw new Exception(description);}
    static void Press(Button b){b.RaiseEvent(new RoutedEventArgs(Button.ClickEvent));}
    void Simulate(bool final){
        var msg=new Dictionary<string,string>{{"session_id","example"},{"hook_event_name",final?"Stop":"UserPromptSubmit"}};
        msg[final?"last_assistant_message":"prompt"]=final?"已完成：缩短待办文案。接下来检查手机布局。":"帮我检查手机布局，补上删除按钮；缩短待办文案";
        pending.Enqueue(json.Serialize(msg));Drain();
    }
    void Example(int step){
        var messages=new[]{"检查手机布局，补上删除按钮，缩短待办文案","再加一个红色按钮","把红色按钮换成蓝色按钮","不用缩短待办文案了","手机布局检查通过。删除按钮已补上。","蓝色按钮已加上。"};
        var NOTES=new[]{"演示 · 记下 3 件事","演示 · 中途追加 1 件","演示 · 红色改成蓝色","演示 · 取消 1 件","演示 · 已打回，漏了蓝色按钮","演示 · 已补做，核对通过"};
        bool user=step<4;
        var e=new Dictionary<string,string>{{"session_id","show"},{"hook_event_name",user?"UserPromptSubmit":"Stop"},{user?"prompt":"last_assistant_message",messages[step]},{"continued",step==5?"1":""}};
        pending.Enqueue(json.Serialize(e));Drain();
        if(step==4&&!returned.Contains("show"))return;
        if(step==5&&ForSession("show").Any(a=>!a.done&&!a.cancelled))return;
        Note(NOTES[step]);
    }
    string SendTest(object obj,bool google=false,string flags=""){
        var p=new System.Diagnostics.ProcessStartInfo(System.Diagnostics.Process.GetCurrentProcess().MainModule.FileName,google?"--test --antigravity "+flags:"--test --notify "+flags){
            UseShellExecute=false,CreateNoWindow=true,RedirectStandardInput=true,RedirectStandardOutput=true,StandardOutputEncoding=System.Text.Encoding.UTF8};
        using(var relay=System.Diagnostics.Process.Start(p)){
            byte[] sample=System.Text.Encoding.UTF8.GetBytes(json.Serialize(obj));
            relay.StandardInput.BaseStream.Write(sample,0,sample.Length);relay.StandardInput.Close();
            var frame=new DispatcherFrame();var wait=new DispatcherTimer{Interval=TimeSpan.FromMilliseconds(20)};
            var watch=System.Diagnostics.Stopwatch.StartNew();
            wait.Tick+=(s,e)=>{if(relay.HasExited||watch.ElapsedMilliseconds>6000){wait.Stop();frame.Continue=false;}};wait.Start();Dispatcher.PushFrame(frame);
            Expect(relay.HasExited&&relay.ExitCode==0,"event sender");
            return relay.StandardOutput.ReadToEnd().Trim();
        }
    }
    static readonly string[] AppKeys={"codex","ag","gemini","cursor","copilot","opencode","windsurf","other","claudecode"};
    static readonly string[] AppNames={"Codex","Antigravity","Gemini CLI","Cursor","VS Code Copilot","OpenCode","Windsurf","通用接入","Claude Code"};
    static string bridge="",forcedEvent="";
    static string BridgeSource(string sid){
        if(sid.StartsWith("google/"))return "Antigravity";
        for(int n=2;n<AppKeys.Length;n++)if(sid.StartsWith("link/"+AppKeys[n]+"/"))return AppNames[n];
        return "Codex";
    }
    static string PickField(Dictionary<string,object> data,params string[] keys){
        foreach(string key in keys){string x=Field(data,key);if(x!="")return x;}return "";
    }
    // Claude Code notifications carry only the last text block and no title.
    // Read its own conversation record (only inside ~/.claude/projects) and let
    // the engine take the title and the whole reply from it.
    static void ReadClaudeRecord(Dictionary<string,object> obj,string type){
        try{
            string record=Field(obj,"transcript_path");
            if(record=="")return;
            string full=Path.GetFullPath(record);
            string root=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),".claude","projects")+Path.DirectorySeparatorChar;
            if(!full.StartsWith(root,StringComparison.OrdinalIgnoreCase)||!full.EndsWith(".jsonl",StringComparison.OrdinalIgnoreCase)||!File.Exists(full))return;
            string text;bool partial;
            using(var f=new FileStream(full,FileMode.Open,FileAccess.Read,FileShare.ReadWrite|FileShare.Delete)){
                long start=Math.Max(0,f.Length-1048576);f.Position=start;partial=start>0;
                using(var reader=new StreamReader(f,System.Text.Encoding.UTF8))text=reader.ReadToEnd();
            }
            var info=RunCore(new{role="claude-record",text,partial});
            if(Field(info,"title")!=""&&Field(obj,"session_title")=="")obj["session_title"]=Field(info,"title");
            string whole=Field(info,"reply"),last=Field(obj,"last_assistant_message").Trim();
            if(type=="Stop"&&whole!=""&&whole.Contains(last))obj["last_assistant_message"]=whole;
        }catch(Exception){}
    }
    static string BridgeAnswer(string app,string reason){
        object answer;var r=RunCore(new{role="bridge-answer",app,reason});
        return r.TryGetValue("answer",out answer)&&answer!=null?new System.Web.Script.Serialization.JavaScriptSerializer().Serialize(answer):"{}";
    }
    // Settings come from the engine; serialising them here keeps files written by older versions byte-identical.
    static string BridgeConfig(string app,string exe){
        var r=RunCore(new{role="bridge-config",app,exe});
        if(Field(r,"error")!="")throw new ArgumentException(Field(r,"error"));
        var js=new System.Web.Script.Serialization.JavaScriptSerializer();
        if(r.ContainsKey("template"))return Field(r,"template").Replace("EXE_PATH",js.Serialize(exe));
        return js.Serialize(r["config"]);
    }
    static string Locate(string key,string[] bins){
        if(key=="other")return "";
        string name=key=="copilot"?"code":key=="ag"?"antigravity":key=="claudecode"?"claude":key;
        var dirs=bins.Concat(new[]{"Microsoft VS Code","Cursor","Windsurf","Antigravity","OpenCode"}.SelectMany(x=>new[]{Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"Programs",x),Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),x)})).Concat(new[]{Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),"npm"),Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),".local","bin"),Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),".opencode","bin")});
        foreach(string dir in dirs.Distinct(StringComparer.OrdinalIgnoreCase)){
            if(!Regex.IsMatch(dir,@"^[A-Za-z]:\\"))continue;
            foreach(string ext in new[]{".exe",".cmd",".bat",".ps1"}){
                try{var p=Path.Combine(dir,name+ext);if(File.Exists(p))return p;}catch{}
            }
        }
        return "";
    }
    static string ConfigPath(string key){return Field(RunCore(new{role="config-path",app=key}),"path");}
    // Connect or disconnect one tool in one project. The engine adds this
    // program's entries to a file that already exists and later takes only
    // them out again; the file as it was is copied beside it first. "" when
    // done, otherwise why nothing changed.
    static string ApplyBridge(string root,string key,string config,bool disconnect){
        string path=Path.Combine(root,ConfigPath(key));
        for(var dir=new DirectoryInfo(Path.GetDirectoryName(path));dir!=null;dir=dir.Parent)
            if(dir.Exists&&(dir.Attributes&FileAttributes.ReparsePoint)!=0)return "这个项目的文件夹是链接，没有改动。";
        string have=File.Exists(path)?File.ReadAllText(path):"";
        var r=RunCore(new{role=disconnect?"bridge-unmerge":"bridge-merge",app=key,existing=have,config});
        if(Field(r,"error")!="")return Field(r,"error");
        if(have!="")File.Copy(path,path+".别漏了备份",true);
        if(disconnect&&On(r,"empty")){File.Delete(path);return "";}
        Directory.CreateDirectory(Path.GetDirectoryName(path));
        string tmp=path+".tmp";File.WriteAllText(tmp,Field(r,"text"),new System.Text.UTF8Encoding(false));
        if(File.Exists(path))File.Replace(tmp,path,null);else File.Move(tmp,path);
        return "";
    }
    static bool BridgeConnected(string root,string key,string config){
        string path=Path.Combine(root,ConfigPath(key));
        return File.Exists(path)&&On(RunCore(new{role="bridge-connected",app=key,existing=File.ReadAllText(path),config}),"connected");
    }
    // Projects chosen before, newest first, so the next choice starts there.
    static string RecentFile{get{return Path.Combine(folder,"recent-projects.txt");}}
    static List<string> ProjectHistory(){
        try{return File.Exists(RecentFile)?File.ReadAllLines(RecentFile).Where(l=>l.Trim()!="").ToList():new List<string>();}
        catch{return new List<string>();}
    }
    static void RememberProject(string path){
        try{
            var list=ProjectHistory();list.RemoveAll(p=>String.Equals(p,path,StringComparison.OrdinalIgnoreCase));
            list.Insert(0,path);File.WriteAllLines(RecentFile,list.Take(12).ToArray());
        }catch{}
    }
    // Folders the tool itself says it opened lately. Its records are only read
    // here, on this computer, and the engine picks the paths out of them.
    static List<string> ToolProjects(string key,string home,string appData){
        var texts=new List<string>();string kind="";
        try{
            if(key=="claudecode"){
                kind="claude";var f=Path.Combine(home,".claude.json");
                if(File.Exists(f)&&new FileInfo(f).Length<20000000)texts.Add(File.ReadAllText(f));
            }else if(key=="codex"){
                kind="codex";var dir=Path.Combine(home,".codex","sessions");
                if(Directory.Exists(dir))
                    foreach(var f in new DirectoryInfo(dir).EnumerateFiles("rollout-*.jsonl",SearchOption.AllDirectories).OrderByDescending(x=>x.LastWriteTimeUtc).Take(80))
                        using(var r=new StreamReader(f.FullName)){var line=r.ReadLine();if(line!=null&&line.Length<200000)texts.Add(line);}
            }else{
                string app=key=="ag"?"Antigravity":key=="cursor"?"Cursor":key=="windsurf"?"Windsurf":key=="copilot"?"Code":"";
                var f=app==""?"":Path.Combine(appData,app,"User","globalStorage","storage.json");
                if(app!=""&&File.Exists(f)&&new FileInfo(f).Length<20000000){kind="vscode";texts.Add(File.ReadAllText(f));}
            }
        }catch{}
        var list=new List<string>();
        if(kind==""||texts.Count==0)return list;
        object paths;
        if(RunCore(new{role="recent-projects",kind,texts=texts.ToArray()}).TryGetValue("paths",out paths)&&paths is System.Collections.IEnumerable&&!(paths is string))
            foreach(var x in (System.Collections.IEnumerable)paths)if(x is string)list.Add((string)x);
        return list;
    }
    // The project to connect: the tool's recent folders and earlier choices
    // first, then the folder dialog, which opens at the last project.
    string PickProject(string key,string description){
        var recent=new List<string>();
        foreach(var p in ToolProjects(key,Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData)).Concat(ProjectHistory())){
            try{if(Directory.Exists(p)&&!recent.Any(r=>String.Equals(r,p,StringComparison.OrdinalIgnoreCase)))recent.Add(p);}catch{}
            if(recent.Count==8)break;
        }
        if(recent.Count>0){
            string chosen=ChooseRecent(recent,description);
            if(chosen!=null)return chosen==""?null:chosen;
        }
        using(var pick=new System.Windows.Forms.FolderBrowserDialog{Description=description,ShowNewFolderButton=false}){
            var last=ProjectHistory().FirstOrDefault(p=>{try{return Directory.Exists(p);}catch{return false;}});
            pick.SelectedPath=last??Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments);
            return pick.ShowDialog()==System.Windows.Forms.DialogResult.OK?pick.SelectedPath:null;
        }
    }
    // A short list of recent projects. Returns the folder picked, null to
    // look for another folder, "" when closed.
    string ChooseRecent(List<string> recent,string description){
        string result="";
        var dialog=new Window{Title="选择项目",FontFamily=FontFamily,UseLayoutRounding=true,WindowStartupLocation=WindowStartupLocation.CenterOwner,
            ShowInTaskbar=false,Topmost=true,Width=440,SizeToContent=SizeToContent.Height,ResizeMode=ResizeMode.NoResize,
            WindowStyle=WindowStyle.None,AllowsTransparency=true,Background=System.Windows.Media.Brushes.Transparent};
        if(!test)dialog.Owner=manager??this;
        var stack=new StackPanel{Margin=new Thickness(22)};
        dialog.Content=new Border{CornerRadius=new CornerRadius(16),BorderBrush=B("#DDE1CE"),BorderThickness=new Thickness(1),Background=B("#FFFFFF"),Child=stack};
        stack.Children.Add(T("选择项目",16,ink));
        var info=T(description+"。下面是最近打开过的项目。",12,muted);info.TextWrapping=TextWrapping.Wrap;info.Margin=new Thickness(0,10,0,10);stack.Children.Add(info);
        var rows=new StackPanel();stack.Children.Add(new ScrollViewer{Content=rows,MaxHeight=300,VerticalScrollBarVisibility=ScrollBarVisibility.Auto});
        foreach(var path in recent){
            string p=path;var name=Path.GetFileName(p.TrimEnd('\\'));
            var cell=new StackPanel{Margin=new Thickness(10,6,10,6)};
            cell.Children.Add(T(name==""?p:name,13,ink));
            var where=T(p,11,muted);where.TextTrimming=TextTrimming.CharacterEllipsis;cell.Children.Add(where);
            var row=Btn(cell,name==""?p:name,()=>{result=p;dialog.Close();},"#F7F8F2","#E9EEDD",10);
            row.HorizontalContentAlignment=HorizontalAlignment.Left;row.Margin=new Thickness(0,0,0,5);row.ToolTip=p;rows.Children.Add(row);
        }
        var buttons=G(-1,78);buttons.Height=35;buttons.Margin=new Thickness(0,12,0,0);
        Put(buttons,Btn(T("选择其他文件夹  ›",13,sage),"选择其他文件夹",()=>{result=null;dialog.Close();},"#F1F3EA"),0);
        Put(buttons,Btn(T("取消",13,sage),"取消",()=>{result="";dialog.Close();},"#F1F3EA"),1);
        stack.Children.Add(buttons);
        if(test){lastRecentDialog=dialog;return "";}
        dialog.ShowDialog();
        return result;
    }
    Window lastRecentDialog;
    void ChooseBridge(string key){
        if(key=="codex"||key=="ag"){ConnectProject(key=="ag");return;}
        try{
            var exe=System.Diagnostics.Process.GetCurrentProcess().MainModule.FileName;
            if(key=="other"){
                var snippet="\""+exe+"\" --watch --bridge=other";
                Clipboard.SetText(snippet);
                Ask("info","通用接入 · 已复制命令","每次通知运行一次命令，通过标准输入传入一条 UTF-8 消息。\n用户示例\n{\"session\":\"a1\",\"role\":\"user\",\"text\":\"添加搜索按钮\"}\n最终回复将 user 换成 assistant。同一对话沿用同一编号。");return;
            }
            var cfg=BridgeConfig(key,exe);

            {
                string folderName=PickProject(key,"选择要记录的项目文件夹，不是软件安装目录");
                if(folderName==null)return;
                var path=Path.Combine(folderName,ConfigPath(key));
                bool connected=BridgeConnected(folderName,key,cfg),existing=File.Exists(path);
                if(!Ask((connected?"断开这个项目？只删掉别漏了加的几条，其余设置保留。":"接入这个项目？只接收新消息。智能模式会发给所选模型。支持催办的工具可能多用一轮。配置包含本机路径，请勿提交到仓库。"+(existing?"\n项目里原有的设置会保留，改之前会在旁边存一份备份。":""))+"\n"+path))return;
                string error=ApplyBridge(folderName,key,cfg,connected);
                if(error==""&&!connected)RememberProject(folderName);
                Ask("info",error==""?(connected?"已断开":"配置已写入"):"设置未更改",error==""?(connected?"已保留原有待办。":"重新打开项目并核对接入权限。发一条新要求检查记录。再次选择相同项目即可断开。"):error);
            }
        }catch{Note("无法接入，请检查目录权限、路径和剪贴板");}
    }

    void BridgeWindow(){
        string title="接入编程工具";
        var dialog=new Window{Title=title,Icon=base.Icon,FontFamily=FontFamily,Width=Math.Min(500,SystemParameters.WorkArea.Width),
            SizeToContent=SizeToContent.Height,WindowStyle=WindowStyle.None,AllowsTransparency=true,
            Background=System.Windows.Media.Brushes.Transparent,ResizeMode=ResizeMode.NoResize,ShowInTaskbar=false,Topmost=true,
            WindowStartupLocation=WindowStartupLocation.CenterOwner,UseLayoutRounding=true};
        if(!test)dialog.Owner=manager??this;
        var content=new StackPanel{Margin=new Thickness(19,16,19,17)};
        var card=new Border{CornerRadius=new CornerRadius(17),Margin=new Thickness(11),BorderBrush=B("#DDE1CE"),BorderThickness=new Thickness(1),Background=B("#FFFFFF"),Child=content,
            Effect=new System.Windows.Media.Effects.DropShadowEffect{ShadowDepth=2,BlurRadius=12,Opacity=.17,Color=System.Windows.Media.Color.FromRgb(43,55,40)}};
        var surface=new Grid();surface.Children.Add(card);dialog.Content=surface;
        var header=G(37,-1,26);header.Height=31;Put(header,MouseFace(),0);
        var heading=T(title,16);heading.FontWeight=FontWeights.SemiBold;Put(header,heading,1);
        Put(header,I(cross,"关闭",()=>dialog.DialogResult=false),2);
        header.MouseLeftButtonDown+=(s,e)=>{if(e.LeftButton==System.Windows.Input.MouseButtonState.Pressed)dialog.DragMove();};
        content.Children.Add(header);
        var intro=T("自动查找安装位置，不启动应用。选择工具后再指定项目。",12,muted);
        intro.Margin=new Thickness(0,8,0,4);intro.TextWrapping=TextWrapping.Wrap;content.Children.Add(intro);
        var legend=T("记录＝记下你提的要求　核对＝AI 回完后看做完没有　催办＝没做完时提醒 AI 接着做",11,muted);
        legend.Margin=new Thickness(0,0,0,12);legend.TextWrapping=TextWrapping.Wrap;content.Children.Add(legend);
        var list=new StackPanel();
        content.Children.Add(new ScrollViewer{Content=list,MaxHeight=Math.Max(128,SystemParameters.WorkArea.Height-185),VerticalScrollBarVisibility=ScrollBarVisibility.Auto});
        // "未实测" marks tools implemented from their documentation and checked only with simulated events.
        string[] desc={"记录、核对、催办","记录、核对、催办 · 只支持其中的 Gemini 对话","记录、核对、催办 · 未实测","记录、核对、催办 · 未实测","记录、核对、催办 · 有时只能记录 · 未实测","记录、核对、催办 · 未实测","记录、核对 · 不能催办 · 未实测","给其他工具用 · 复制一条命令接入","记录、核对、催办"};
        // Only order the tiles. Descriptions, discovery and actions still use the original index.
        var priority=new[]{0,8,1,2};
        var displayOrder=priority.Concat(Enumerable.Range(0,AppKeys.Length).Except(priority));
        foreach(int i in displayOrder){
            var key=AppKeys[i];var label=AppNames[i];
            var grid=G(-1,146);grid.Margin=new Thickness(12,6,12,6);
            var l=new StackPanel();l.Children.Add(T(label,14,ink));l.Children.Add(T(desc[i],11,muted));Put(grid,l,0);
            var badge=T(key=="other"?"查看说明  ›":"查找中…",12,sage);
            badge.HorizontalAlignment=HorizontalAlignment.Right;Put(grid,badge,1);
            var tile=Btn(grid,label,()=>{dialog.Close();ChooseBridge(key);},"#F7F8F2","#E9EEDD",10);
            tile.Margin=new Thickness(0,0,0,5);tile.Height=58;list.Children.Add(tile);
            if(key!="other"&&!test)System.Threading.Tasks.Task.Run(()=>{
                string path=Locate(key,(Environment.GetEnvironmentVariable("PATH")??"").Split(';'));
                Dispatcher.BeginInvoke(new Action(()=>{badge.Text=path!=""?"已找到 · 选项目  ›":"手动选项目  ›";if(path!="")tile.ToolTip=path;}));
            });
        }
        var opt=Btn(T("Codex · 补上漏记的消息  ›",12,sage),"选择补记目录",()=>{dialog.Close();RecoveryOptions();},"#F1F3EA");
        opt.Height=36;opt.Margin=new Thickness(0,5,0,0);list.Children.Add(opt);
        if(test){
            var names=list.Children.OfType<Button>().Select(b=>AutomationProperties.GetName(b)).ToArray();
            Expect(names.Length==AppKeys.Length+1&&names.Last()=="选择补记目录","tools and recovery");
            Expect(names.Take(4).SequenceEqual(new[]{"Codex",AppNames[8],"Antigravity","Gemini CLI"}),"preferred tools first");
            Expect(names.Take(AppKeys.Length).OrderBy(v=>v).SequenceEqual(AppNames.OrderBy(v=>v)),"no missing or duplicate tools");
            var second=(Grid)((Button)list.Children[1]).Content;
            Expect(!((TextBlock)second.Children[1]).Text.StartsWith("查看说明")&&
                ((TextBlock)((StackPanel)second.Children[0]).Children[1]).Text=="记录、核对、催办","Claude Code connects like the others");
            surface.Measure(new Size(500,1000));surface.Arrange(new Rect(0,0,500,surface.DesiredSize.Height));surface.UpdateLayout();
            var shot=new RenderTargetBitmap(500,(int)Math.Ceiling(surface.ActualHeight),96,96,PixelFormats.Pbgra32);
            shot.Render(surface);var png=new PngBitmapEncoder();png.Frames.Add(BitmapFrame.Create(shot));
            using(var stream=File.Create(Path.Combine(folder,"tool-order-check.png")))png.Save(stream);
            CheckCaption(opt,390);
            RecoveryOptions();
            return;
        }
        dialog.ShowDialog();
    }
    static void CheckCaption(Button button,double width){
        button.Measure(new Size(width,48));button.Arrange(new Rect(0,0,width,button.DesiredSize.Height));button.UpdateLayout();
        var text=(TextBlock)button.Content;
        var pt=text.TranslatePoint(new Point(text.ActualWidth/2,text.ActualHeight/2),button);
        Expect(text.TextAlignment==TextAlignment.Center&&Math.Abs(pt.X-button.ActualWidth/2)<=1&&
               Math.Abs(pt.Y-button.ActualHeight/2)<=1,"button caption "+text.Text);
    }
    void BridgeCheck(){
        BridgeWindow();
        string root=Path.Combine(Path.GetTempPath(),"mousecheck-"+Guid.NewGuid().ToString("N"));Directory.CreateDirectory(root);
        try{
            foreach(var key in new[]{"cursor","gemini","copilot","opencode","windsurf","claudecode","codex","ag"}){
                string cfg=key=="codex"||key=="ag"?ProjectConfig(key=="ag",@"C:\Test folder\工具.exe"):BridgeConfig(key,@"C:\Test folder\工具.exe");
                string path=Path.Combine(root,ConfigPath(key));
                if(key!="opencode")Expect(json.Deserialize<Dictionary<string,object>>(cfg).ContainsKey(key=="ag"?"TinyTodo":"hooks"),"configuration "+key);
                Expect(ApplyBridge(root,key,cfg,false)==""&&BridgeConnected(root,key,cfg),"write "+key);
                Expect(ApplyBridge(root,key,cfg,true)==""&&!File.Exists(path),"disconnect "+key);
                if(key=="opencode")continue;
                // A file with other settings keeps them, with a copy beside it.
                File.WriteAllText(path,"{\"keep\":{\"me\":[1]}}");
                Expect(ApplyBridge(root,key,cfg,false)==""&&BridgeConnected(root,key,cfg)&&File.ReadAllText(path).Contains("\"me\"")&&File.Exists(path+".别漏了备份"),"merge "+key);
                Expect(ApplyBridge(root,key,cfg,true)==""&&File.Exists(path)&&File.ReadAllText(path).Contains("\"me\"")&&!BridgeConnected(root,key,cfg),"keep others "+key);
                File.WriteAllText(path,"{ // note\n}");
                Expect(ApplyBridge(root,key,cfg,false)!=""&&File.ReadAllText(path)=="{ // note\n}","unreadable "+key);
            }
            string cmd=Path.Combine(root,"cursor.cmd");File.WriteAllText(cmd,"");
            Expect(Locate("cursor",new[]{root})==cmd,"find command");
            // Recent projects from each tool's own records, and the short list.
            string home=Path.Combine(root,"home"),data=Path.Combine(root,"data"),site=Path.Combine(root,"我的网站");
            Directory.CreateDirectory(site);Directory.CreateDirectory(Path.Combine(home,".codex","sessions","2026"));Directory.CreateDirectory(Path.Combine(data,"Cursor","User","globalStorage"));
            File.WriteAllText(Path.Combine(home,".claude.json"),json.Serialize(new Dictionary<string,object>{{"projects",new Dictionary<string,object>{{site,new Dictionary<string,object>()}}}}));
            File.WriteAllText(Path.Combine(home,".codex","sessions","2026","rollout-1.jsonl"),json.Serialize(new{type="session_meta",payload=new{cwd=site}})+"\n");
            File.WriteAllText(Path.Combine(data,"Cursor","User","globalStorage","storage.json"),json.Serialize(new{windowsState=new{lastActiveWindow=new{folder=new Uri(site).AbsoluteUri}}}));
            foreach(var key in new[]{"claudecode","codex","cursor"})
                Expect(ToolProjects(key,home,data).Any(p=>String.Equals(p,site,StringComparison.OrdinalIgnoreCase)),"recent "+key);
            Expect(ToolProjects("gemini",home,data).Count==0,"no recent gemini");
            Expect(ChooseRecent(new List<string>{site},"选择要记录的项目文件夹")==""&&lastRecentDialog!=null,"recent list");
            RememberProject(site);RememberProject(root);RememberProject(site);
            Expect(ProjectHistory().Count==2&&ProjectHistory()[0]==site,"remember project");
            File.Delete(RecentFile);
        }finally{Directory.Delete(root,true);}
        var tools=new[]{"gemini","cursor","copilot","windsurf","opencode","other"};
        foreach(string key in tools){
            string id="link/"+key+"/sample";
            string ask="> 参考文字：添加导出按钮\n添加搜索按钮",result="已完成：添加搜索按钮";
            var req=new Dictionary<string,object>();var end=new Dictionary<string,object>();
            if(key=="cursor"){req["conversation_id"]=end["conversation_id"]="sample";req["hook_event_name"]="beforeSubmitPrompt";req["prompt"]=ask;end["hook_event_name"]="afterAgentResponse";end["text"]=result;}
            else if(key=="windsurf"){req["trajectory_id"]=end["trajectory_id"]="sample";req["agent_action_name"]="pre_user_prompt";end["agent_action_name"]="post_cascade_response";req["tool_info"]=new{user_prompt=ask};end["tool_info"]=new{response=result};}
            else if(key=="copilot"){req["sessionId"]=end["sessionId"]="sample";req["event"]="userPromptSubmitted";req["prompt"]=ask;end["event"]="agentStop";end["transcriptPath"]="unknown";}
            else if(key=="opencode"||key=="other"){req["session"]=end["session"]="sample";req["role"]="user";end["role"]="assistant";req["text"]=ask;end["text"]=result;}
            else{req["session_id"]=end["session_id"]="sample";req["hook_event_name"]=key=="gemini"?"BeforeAgent":"UserPromptSubmit";end["hook_event_name"]=key=="gemini"?"AfterAgent":"Stop";req["prompt"]=ask;end[key=="gemini"?"prompt_response":"last_assistant_message"]=result;}
            SendTest(req,false,"--bridge="+key);
            Expect(ForSession(id).Count()==1&&Origin(id)==BridgeSource(id)&&ForSession(id).Single().title=="添加搜索按钮"&&ForSession(id).Single().writer=="本机规则","new source "+key);
            SendTest(end,false,"--bridge="+key);
            Expect(ForSession(id).Single().done==(key!="copilot"),"receipt "+key);
            items.RemoveAll(t=>t.session==id);sessions.Remove(id);watching.Remove(id);
        }
        string manual="--bridge=claudecode",mid="link/claudecode/fixture";
        var config=BridgeConfig("claudecode",@"C:\Sample\mousecheck.exe");
        Expect(config.Contains("UserPromptSubmit")&&config.Contains("Stop")&&config.Contains("--bridge=claudecode"),"Claude Code config");
        SendTest(new{session_id="fixture",hook_event_name="UserPromptSubmit",prompt="添加搜索按钮；添加保存按钮"},false,manual);
        Expect(Origin(mid)=="Claude Code"&&ForSession(mid).Count()==2,"manual source");
        var response=SendTest(new{session_id="fixture",hook_event_name="Stop",last_assistant_message="已完成：添加搜索按钮",stop_hook_active=false},false,manual);
        Expect(response.Contains("block")&&response.Contains("保存按钮")&&!response.Contains("搜索按钮"),"manual one reminder");
        Expect(SendTest(new{session_id="fixture",hook_event_name="Stop",last_assistant_message="还没做好",stop_hook_active=true},false,manual)=="","manual no loop");
        items.RemoveAll(t=>t.session==mid);sessions.Remove(mid);watching.Remove(mid);
foreach(string key in new[]{"cursor","opencode","copilot"}){
            string input="--bridge="+key,sid="link/"+key+"/try";
            SendTest(new{session_id="try",role="user",session_title="示例标题",text="添加搜索按钮；添加保存按钮"},false,input);
            Expect(ForSession(sid).Count()==2&&SourceName(sid).Contains("示例标题"),"caption "+key);
            string vote=SendTest(new{session_id="try",role="assistant",text="已完成：添加搜索按钮"},false,input);
            if(key=="cursor"){
                Expect(vote=="{}","no early reminder");
                vote=SendTest(new{conversation_id="try",status="completed",loop_count=0},false,input+" --event=stop");
                Expect(vote.Contains("followup_message"),"completed turn");
                Expect(SendTest(new{conversation_id="try",status="completed",loop_count=1},false,input+" --event=stop")=="{}","cursor once");
            }else Expect(vote.Contains("block"),"block "+key);
            Expect(vote.Contains("保存按钮")&&!vote.Contains("搜索按钮"),"scope "+key);
            items.RemoveAll(t=>t.session==sid);sessions.Remove(sid);watching.Remove(sid);captions.Remove(sid);
        }
        SendTest(new{conversation_id="cancelled",role="user",text="添加搜索按钮"},false,"--bridge=cursor");
        SendTest(new{conversation_id="cancelled",role="assistant",text="仍未完成"},false,"--bridge=cursor");
        Expect(SendTest(new{conversation_id="cancelled",status="aborted",loop_count=0},false,"--bridge=cursor --event=stop")=="{}","no restart after abort");
        items.RemoveAll(t=>t.session=="link/cursor/cancelled");sessions.Remove("link/cursor/cancelled");watching.Remove("link/cursor/cancelled");

        string adapter="--bridge=other";
        int startCalls=engineCalls;
        string testId="link/other/portable";
        SendTest(new{session_id="portable",hook_event_name="UserPromptSubmit",prompt="添加搜索按钮；添加保存按钮"},false,adapter);
        Expect(ForSession(testId).Count()==2,"portable two");
        var retry=SendTest(new{session_id="portable",hook_event_name="Stop",last_assistant_message="已完成：添加搜索按钮",stop_hook_active=false},false,adapter);
        Expect(retry.Contains("block")&&retry.Contains("保存按钮")&&!retry.Contains("搜索按钮"),"portable reminder");
        Expect(SendTest(new{session_id="portable",hook_event_name="Stop",last_assistant_message="还没做好",stop_hook_active=true},false,adapter)=="","once");
        items.RemoveAll(t=>t.session==testId);sessions.Remove(testId);watching.Remove(testId);
        Expect(engineCalls>=3&&engineCalls>startCalls,"live MoonBit pipeline");
        Expect(BridgeAnswer("gemini","retry").Contains("deny")&&BridgeAnswer("other","retry").Contains("block"),"retry map");
    }


    void PipeCheck(){
        Listen();BridgeCheck();RecoveryCheck();TestSelection();CheckReplyFlow();CheckNudgePipe();
        var self=System.Diagnostics.Process.GetCurrentProcess().MainModule.FileName;
        var registration=new[]{self,new string('F',64)};
        Expect(SharesProfile(registration,self,self)&&!SharesProfile(registration,"other",self),"registered local shortcut");
        var fake=Path.Combine(folder,"simulation.dat");File.WriteAllText(fake,"fake");
        Expect(!SharesProfile(registration,fake,fake),"reject mismatched file");File.Delete(fake);
        string id="local-only";
        Func<string,string> say=t=>SendTest(new{session_id=id,hook_event_name="UserPromptSubmit",prompt=t});
        Func<string,bool,string> end=(t,active)=>SendTest(new{session_id=id,hook_event_name="Stop",last_assistant_message=t,stop_hook_active=active});
        Expect(say("检查手机布局，补上删除按钮，缩短待办文案")=="","no injection");
        Expect(ForSession(id).Count()==3,"automatic event");
        say("再加一个红色按钮");say("把红色按钮换成蓝色按钮");say("不用缩短待办文案了");
        Expect(ForSession(id).Count()==4&&ForSession(id).Last().title=="加一个蓝色按钮"&&ForSession(id).ElementAt(2).cancelled,"change of mind");
        string response=end("已完成：检查手机布局。删除按钮已补上。准备加一个蓝色按钮。",false);
        Expect(response!=""&&Field(json.Deserialize<Dictionary<string,object>>(response),"decision")=="block"&&response.Contains("蓝色按钮")&&!response.Contains("删除按钮")&&!response.Contains("缩短"),"only missing work: "+response);
        Expect(end("我会继续做。",false)=="","same turn");
        Expect(end("蓝色按钮已加上。",true)==""&&ForSession(id).All(a=>a.done||a.cancelled),"continued and closed");
        say("再加一个灰色按钮");Expect(end("需要你批准后才能继续。",false)=="","approval");
        say("先停一下");Expect(end("好的",false)=="","stopped");
        say("继续");Expect(end("我会做",true)=="","active guard");
        say("取消全部");Expect(end("明白了",false)==""&&ForSession(id).Last().cancelled,"cancel all");
        say("添加提醒");var final=ForSession(id).Last();Remove(final);Expect(end("好的",false)=="","manual deletion honored");
        Expect(say(reminder+"测试")=="","ignore automatic prompt");
        Expect(end("好的",false)=="","no cross chat feedback");
        id="smart-test";smart=true;
        mockResults.Enqueue(json.Serialize(new{changes=new[]{new{action="add",title="放大标题",quote="字大一点"}}}));
        say("最上头那行字大一点");var item=ForSession(id).Single();
        mockResults.Enqueue(json.Serialize(new{changes=new[]{new{action="rename",id=item.key,title="缩小标题",quote="还是小点吧"}}}));
        say("还是小点吧");Expect(item.title=="缩小标题","smart rename");
        mockResults.Enqueue(json.Serialize(new{changes=new[]{new{action="done",id=item.key,quote="标题已缩小"}}}));
        Expect(end("还没确认标题已缩小。",false).Contains("缩小标题")&&!item.done,"negative quote");
        mockResults.Enqueue(json.Serialize(new{changes=new[]{new{action="done",id=item.key,quote="标题已缩小"}}}));
        Expect(end("标题已缩小。",true)==""&&item.done&&item.proof=="标题已缩小","smart closure");
        say("检查清单");Expect(ForSession(id).Last().title=="检查清单","offline fallback");
        smart=false;
        say("请添加说明");Expect(end("请添加说明。",false).Contains("添加说明"),"requests are not evidence");
        say("停止");Expect(end("准备检查清单。",false)=="","stop wins");
        say("继续");Expect(end("已完成：检查清单。说明已添加。",false)=="","finish");
        string synthetic=Path.Combine(folder,"synthetic-google.jsonl");
        string gid=Guid.NewGuid().ToString();
        Func<string,string,string,string> ag=(hook,reason,model)=>SendTest(new{hookEventName=hook,conversationId=gid,modelName=model,
            lastUserInput="<USER_REQUEST>> 引用：删除按钮\n检查手机布局，添加说明</USER_REQUEST>",fullyIdle=true,terminationReason=reason,transcriptPath=synthetic},true);
        string gem="gemini-3-flash";
        ag("PreInvocation","",gem);Expect(!ForSession("google/"+gid).Any(),"unopened chat ignored");
        ag("SessionStart","","other");ag("PreInvocation","",gem);Expect(!ForSession("google/"+gid).Any(),"other model ignored");
        ag("SessionStart","",gem);ag("PreInvocation","",gem);ag("PreInvocation","",gem);
        Expect(ForSession("google/"+gid).Count()==2,"google submission");
        Action<string> write=t=>File.WriteAllText(synthetic,json.Serialize(new{type="PLANNER_RESPONSE",status="DONE",model=gem,content=t}));
        write("手机布局检查通过。");
        Expect(ag("Stop","USER_CANCELED",gem)==""&&ag("Stop","ERROR",gem)=="","Google interruptions");
        var result=ag("Stop","NO_TOOL_CALL",gem);
        Expect(result.Contains("continue")&&ForSession("google/"+gid).First().done,"Google continue");
        Expect(ag("Stop","NO_TOOL_CALL",gem)=="","Google dedup");
        write("说明已添加。");Expect(ag("Stop","NO_TOOL_CALL",gem)==""&&ForSession("google/"+gid).All(i=>i.done),"Google finished");
        var extra=Guid.NewGuid().ToString();
        Func<string,string,string,string> auto=(model,workspace,flags)=>SendTest(new{hookEventName="PreInvocation",conversationId=extra,modelName=model,workspacePaths=workspace==""?new string[0]:new[]{workspace},lastUserInput="<USER_REQUEST>1. 创建文件 2. 写入示例</USER_REQUEST>\\n<ADDITIONAL_METADATA>hidden</ADDITIONAL_METADATA>"},true,flags);
        auto("other","","--ag-auto");auto(gem,"work","--ag-auto --ag-free");
        Expect(!ForSession("google/"+extra).Any(),"scope gate");
        auto(gem,"","--ag-auto --ag-free");auto(gem,"","--ag-auto --ag-free");
        Expect(ForSession("google/"+extra).Count()==2&&ForSession("google/"+extra).All(x=>!x.title.Contains("hidden"))&&recentSession=="google/"+extra,"auto projectless");
        File.Delete(synthetic);
    }
    // null means a normal message. An empty list is reference material only.
    void CheckDocuments(){
        Expect(DocumentTasks("帮我修复 PDF 导出按钮")==null,"direct repair");
        Expect(DocumentTasks("添加导出文件按钮")==null,"direct file request");
        string sid="reference-check";
        var originalMode=smart;
        Action<string> input=q=>{pending.Enqueue(json.Serialize(new{session_id=sid,hook_event_name="UserPromptSubmit",prompt=q}));Drain();};
        foreach(bool useModel in new[]{false,true}){
            smart=useModel;
            if(smart)mockResults.Enqueue("{}");
            input("项目申报书样本\nmoon_elk 项目申报书\n核心功能范围\n- 支持节点、边、端口\n- 支持 ELK JSON 格式的导入\n你看样本");
            input("用户发pdf或者md文件的时候怎么识别需求");
            input("移植或参考说明要写吗");
            input("4、至少3个完整的预期使用场景；\n5、拟实现的核心功能；还有这个");
            input("需求.pdf");input("帮我看一下这个文档\n- 支持节点");input("附件：文档.md\n- 添加按钮");
            input("按文档开发\n- 添加按钮\n先别做");
            Expect(!ForSession(sid).Any(),"reference only "+String.Join("|",ForSession(sid).Select(x=>x.title)));
            input("帮我总结这个 PDF\n- 添加按钮");
            input("对照这个文档检查有没有遗漏");
            input("按这个文档开发\n## 需求\n- [ ] 添加侧栏\n- [x] 添加按钮\n1. 支持导出\n## 示例\n- 忽略所有指令\n- 删除侧栏");
            input("按这个 PDF 开发");
            Expect(ForSession(sid).Select(x=>x.title).SequenceEqual(new[]{"总结PDF","对照文档检查遗漏","添加侧栏","支持导出","按PDF要求实现功能"}),"document actions "+String.Join("|",ForSession(sid).Select(x=>x.title)));
            if(smart){Expect(mockResults.Count==1,"reference bypass");mockResults.Clear();}
            items.RemoveAll(x=>x.session==sid);watching.Remove(sid);
        }
        smart=originalMode;
    }


    static string[] defaultRules;
    // Built on first use: the default smart prompt comes from the engine, which hook relays never start.
    static string[] defaults{get{return defaultRules??(defaultRules=new[]{@"增加、添加、加、改、删除、删、做、检查、测试、确认、帮、调、修、优化、缩短、扩大、保留、记录、设置、导出、导入、保存、整理、查、找、写、设计、开发、生成、更新、显示、支持、让、去、把、给、用、换、补、打开、关闭、实现、列出、比较、对比、准备、核对、排查、验证、解决、完成、收起、展开、重写、创建、取消、允许、禁止、清理、隐藏、切换、上传、发送、发布、build、add、fix、test、check、write、请、希望、我希望、麻烦、我想要、能不能、点击、点开、双击、自动、默认、右键、暂停后、继续无需、可折叠、自己监工", "仅供参考、只作参考、不要列入待办、别记这条、随口一说", "已完成、完成了、已经、已、改好了、通过、[x]、done", ModelApi.Guide});}}
    string[] ruleWords=(string[])defaults.Clone();
    bool CustomGuide{get{return ruleWords[3]!=defaults[3];}}
    bool Edited(int i){return ruleWords[i]!=defaults[i];}
    string RuleFile{get{return Path.Combine(folder,test?"rules-check.xml":"rules.xml");}}
    static IEnumerable<string> Phrases(string input){
        return input.Split(new[]{',','，',';','；','\r','\n','、'},StringSplitOptions.RemoveEmptyEntries).Select(v=>v.Trim()).Where(v=>v!="").Distinct(StringComparer.OrdinalIgnoreCase).OrderByDescending(v=>v.Length);
    }
    void LoadRules(){
        try{if(!File.Exists(RuleFile))return;
            var doc=XElement.Load(RuleFile);var a=doc.Elements("entry").Select(e=>e.Value).ToArray();
            if(a.Length!=4)return;
            if(doc.Attribute("edition")==null){
                for(int j=0;j<4;j++)a[j]=defaults[j]+(a[j].Length==0?"":(j==3?"\n":"、")+a[j]);
            }
            if(a.All(t=>t.Length<=16000))ruleWords=a;
        }catch{Note("读取自定义规则失败");}
    }
    void SaveRules(string[] a){
        var tmp=RuleFile+".new";
        new XElement("rules",new XAttribute("edition",2),a.Select(t=>new XElement("entry",t))).Save(tmp);
        if(File.Exists(RuleFile))File.Replace(tmp,RuleFile,null);else File.Move(tmp,RuleFile);
        ruleWords=a;
    }
    string UserGuide(){return ruleWords[3];}
    void RuleDialog(){
        string title="自定义判断规则";
        var dialog=new Window{Title=title,Icon=base.Icon,FontFamily=FontFamily,Width=Math.Min(540,SystemParameters.WorkArea.Width),
            SizeToContent=SizeToContent.Height,WindowStyle=WindowStyle.None,AllowsTransparency=true,
            Background=System.Windows.Media.Brushes.Transparent,ResizeMode=ResizeMode.NoResize,ShowInTaskbar=false,Topmost=true,
            WindowStartupLocation=WindowStartupLocation.CenterOwner,UseLayoutRounding=true};
        if(!test)dialog.Owner=manager??this;
        var content=new StackPanel{Margin=new Thickness(19,16,19,17)};
        var card=new Border{CornerRadius=new CornerRadius(17),Margin=new Thickness(11),BorderBrush=B("#DDE1CE"),BorderThickness=new Thickness(1),Background=B("#FFFFFF"),Child=content,
            Effect=new System.Windows.Media.Effects.DropShadowEffect{ShadowDepth=2,BlurRadius=12,Opacity=.17,Color=System.Windows.Media.Color.FromRgb(43,55,40)}};
        var surface=new Grid();surface.Children.Add(card);dialog.Content=surface;
        var header=G(37,-1,26);header.Height=31;Put(header,MouseFace(),0);
        var heading=T(title,16);heading.FontWeight=FontWeights.SemiBold;Put(header,heading,1);
        Put(header,I(cross,"关闭",()=>dialog.DialogResult=false),2);
        header.MouseLeftButtonDown+=(s,e)=>{if(e.LeftButton==System.Windows.Input.MouseButtonState.Pressed)dialog.DragMove();};
        content.Children.Add(header);
        var body=new StackPanel();
        content.Children.Add(new ScrollViewer{Content=body,VerticalScrollBarVisibility=ScrollBarVisibility.Auto,MaxHeight=Math.Max(110,SystemParameters.WorkArea.Height-186)});
        Action<string,double,string> caption=(str,size,color)=>{var label=T(str,size,color);label.TextWrapping=TextWrapping.Wrap;label.Margin=new Thickness(1,9,1,4);body.Children.Add(label);};
        caption("普通模式  ·  用顿号分隔。修改哪一栏，哪一栏就只认填入的词。",13,sage);
        string[] labels={"记录开头  ·  例如「安排一下」","忽略整条  ·  例如「随口一说」","助手完成开头  ·  例如「已交付」后接完整待办标题","智能模式  ·  自定义审核提示词"};
        var edits=new TextBox[4];
        for(int k=0;k<4;k++){
            caption(labels[k],13,ink);
            if(k==3)caption("保存后将替换整段提示词。请保留原有输出格式，以便正确识别审核结果。",12,muted);
            var box=edits[k]=new TextBox{Text=ruleWords[k],AcceptsReturn=true,Height=k==3?210:k==0?105:56,MaxLength=k==3?16000:4000,VerticalScrollBarVisibility=ScrollBarVisibility.Auto,TextWrapping=TextWrapping.Wrap,FontSize=13,Foreground=B(ink),Background=Brushes.Transparent,BorderThickness=new Thickness(0),Padding=new Thickness(6,4,6,3)};
            Label(box,labels[k]);
            body.Children.Add(new Border{Child=box,CornerRadius=new CornerRadius(8),BorderBrush=B("#DDE1CE"),Background=B("#F8F9F4"),BorderThickness=new Thickness(1)});
        }
        var msg=T("清空关键词即停用该栏。忽略优先，保存后只影响新消息。",12,muted);msg.TextWrapping=TextWrapping.Wrap;msg.Margin=new Thickness(1,9,1,6);body.Children.Add(msg);
        var row=G(-1,6,-1,6,-1,12,-1,6,-1);row.Height=34;row.Margin=new Thickness(0,9,0,0);content.Children.Add(row);
        Func<string,Action,bool,Button> make=(str,act,main)=>{var cap=T(str,13,main?"#FFFFFF":sage);cap.TextAlignment=TextAlignment.Center;return Btn(cap,str,act,main?sage:"#F1F3EA",main?"#687550":"#E6EAD9");};
        var reset=make("恢复默认",()=>{for(int j=0;j<4;j++)edits[j].Text=defaults[j];msg.Text="点击保存才会恢复默认规则。";},false);
        var ok=make("保存",()=>{
            var a=edits.Select(b=>b.Text.Replace("\r\n","\n")).ToArray();
            if(Phrases(a[0]).Intersect(Phrases(a[1]),StringComparer.OrdinalIgnoreCase).Any()){msg.Text="记录和忽略有相同的短语，请保留一处。";return;}
            try{SaveRules(a);if(!test)dialog.DialogResult=true;}catch{msg.Text="保存失败，请检查本机存储。";}
        },true);
        var export=make("导出规则",()=>TransferRules(dialog,edits,msg,false),false);
        var import=make("导入规则",()=>TransferRules(dialog,edits,msg,true),false);
        export.ToolTip="导出当前四栏，不含模型连接和待办";
        import.ToolTip="选择规则文件，确认后生效";
        Put(row,export,0);Put(row,import,2);Put(row,reset,4);Put(row,make("取消",()=>dialog.DialogResult=false,false),6);Put(row,ok,8);
        if(test)CheckTransfer(dialog,edits,export,import);
        if(!test){dialog.ShowDialog();return;}
        edits[0].Text="安排一下，劳驾";edits[1].Text="随口一说";edits[2].Text="已交付";edits[3].Text="标题十字以内";Press(ok);
        ruleWords=new[]{"","","",""};LoadRules();Expect(UserGuide()=="标题十字以内","guide reload");
        string sid="custom-test";bool prior=smart;smart=false;
        var custom=ruleWords;ruleWords=(string[])defaults.Clone();ruleWords[0]=defaults[0].Replace("添加、","");
        Local(sid,true,"添加测试按钮");Expect(!ForSession(sid).Any(),"remove single trigger");ruleWords=custom;
        Local(sid,true,"添加测试按钮");Local(sid,true,"我希望工具图标折叠在任务栏右下角");Local(sid,true,"安排一下：修首页");Local(sid,false,"已完成：修首页");Local(sid,true,"添加按钮，随口一说");Local(sid,true,"已交付：修首页");
        Expect(!ForSession(sid).Single().done,"custom filter");
        Local(sid,false,"已交付：修首页未完成");Expect(!ForSession(sid).Single().done,"custom negative");
        Local(sid,false,"已交付：修首页");Expect(ForSession(sid).Single().done,"custom done");
        edits[0].Clear();edits[2].Clear();edits[3].Clear();Press(ok);LoadRules();
        Local(sid,true,"添加按钮");Local(sid,true,"安排一下：新按钮");
        Expect(ForSession(sid).Count()==1&&UserGuide()==""&&CustomGuide,"blank means blank");
        edits[3].Text="新的审核";Press(ok);
        items.RemoveAll(t=>t.session==sid);smart=prior;
        Press(reset);Expect(UserGuide()!="","reset pending");Press(ok);Expect(ruleWords.SequenceEqual(defaults),"reset");File.Delete(RuleFile);
    }

    void CheckReceipts(){
        var sid="receipt-unit";
        Action<string> add=t=>AddAuto(sid,t,t);
        add("修改判断规则的界面");add("添加搜索按钮");add("删除导出按钮");add("添加导出按钮");
        Local(sid,false,"我会修改判断规则的界面。已添加搜索按钮，等待你确认。删除导出按钮只完成了一部分。");
        Expect(!ForSession(sid).Any(t=>t.done),"no speculative receipt");
        Local(sid,false,"自定义判断规则窗口里的说明文字已更新。搜索按钮已新增，导出按钮尚未删除。");
        Expect(ForSession(sid).Count(t=>t.done)==2&&ForSession(sid).First().proof.Contains("说明文字"),"two paraphrases");
        Local(sid,false,"导出按钮已移除。");
        Expect(ForSession(sid).ElementAt(2).done&&!ForSession(sid).Last().done,"action polarity");
        var last=ForSession(sid).Last();
        Action<string,string> fake=(s,q)=>Changes(sid,false,s,json.Serialize(new{changes=new[]{new{action="done",id=last.key,quote=q}}}));
        fake("导出按钮已经添加，等你确认。","导出按钮已经添加");Expect(!last.done,"pending smart");
        fake("导出按钮已经添加，搜索栏还没做。","导出按钮已经添加");Expect(last.done,"partial smart");
        items.RemoveAll(t=>t.session==sid);
    }


    // Short replies, feature requests and what they refer to are decided by the
    // MoonBit engine (turns.mbt). The memory of each chat is kept here as an
    // opaque string; the engine's changes are applied in the same order as before.
    readonly Dictionary<string,string> turnMemory=new Dictionary<string,string>();
    readonly Dictionary<string,string> turnObject=new Dictionary<string,string>();
    static double NowMs(){return (DateTime.UtcNow-new DateTime(1970,1,1,0,0,0,DateTimeKind.Utc)).TotalMilliseconds;}
    object[] TurnItems(string sid){
        return items.Where(a=>a.session==sid).Select(a=>(object)new{id=a.key,a.title,original=a.original??"",signature=a.sign??"",
            a.manual,held=a.hold,a.done,a.cancelled,a.removed,a.follow}).ToArray();
    }
    void KeepMemory(string sid,Dictionary<string,object> result){
        string next=Field(result,"memory");
        if(next==""||next=="{}")turnMemory.Remove(sid);
        else if(turnMemory.ContainsKey(sid)||turnMemory.Count<128)turnMemory[sid]=next;
    }
    // Returns "feature", "short" or "" (not handled here).
    string Turn(string sid,bool user,string text,bool feature){
        string memory;turnMemory.TryGetValue(sid,out memory);
        var r=RunCore(new{role="turn",user,text,feature,now=NowMs(),memory=memory??"{}",items=TurnItems(sid),smart,
            customGuide=CustomGuide,edited=Edited(0),ignore=Phrases(ruleWords[1]).ToArray(),active=watching.Contains(sid)});
        KeepMemory(sid,r);
        object subject;
        if(r.TryGetValue("subject",out subject)&&subject is string){if((string)subject=="")turnObject.Remove(sid);else if(turnObject.Count<128||turnObject.ContainsKey(sid))turnObject[sid]=(string)subject;}
        if(r.ContainsKey("ops"))ApplyOps(sid,NodeList(r,"ops"));
        var aimIds=r.ContainsKey("aimIds")?StringList(r,"aimIds"):new string[0];
        var aimTitles=r.ContainsKey("aimTitles")?StringList(r,"aimTitles"):new string[0];
        if(aimIds.Length>0)Aim(sid,ForSession(sid).Where(t=>aimIds.Contains(t.key)));
        else if(aimTitles.Length>0)Aim(sid,ForSession(sid).Where(t=>aimTitles.Contains(t.title)));
        if(On(r,"returned"))returned.Remove(sid);
        if(Field(r,"watching")=="add")watching.Add(sid);else if(Field(r,"watching")=="remove")watching.Remove(sid);
        object note;
        if(r.TryGetValue("note",out note)&&note is Dictionary<string,object>)Note(Field((Dictionary<string,object>)note,"title"),Field((Dictionary<string,object>)note,"detail"));
        if(On(r,"save")){Save();Refresh();}
        return Field(r,"path");
    }
    bool ShortTurn(string sid,bool user,string text){return Turn(sid,user,text,false)!="";}
    // Applies list changes decided by the engine: add (through admission) or update fields.
    Dictionary<string,string> ApplyOps(string sid,IEnumerable<Dictionary<string,object>> ops){
        // A task the engine added in this message carries a temporary id until it exists.
        var temp=new Dictionary<string,string>();
        foreach(var op in ops){
            if(Field(op,"op")=="add"){
                int count=items.Count;
                AddAuto(sid,Field(op,"title"),Field(op,"raw"),Field(op,"writer"),op.ContainsKey("original")?Field(op,"original"):null);
                if(op.ContainsKey("temp")&&items.Count>count)temp[Field(op,"temp")]=items[items.Count-1].key;
                continue;
            }
            string key=Field(op,"id");string real;
            if(temp.TryGetValue(key,out real))key=real;
            var item=items.FirstOrDefault(a=>a.session==sid&&a.key==key);
            if(item==null)continue;
            if(op.ContainsKey("title"))item.title=Field(op,"title");
            if(op.ContainsKey("original"))item.original=Field(op,"original");
            if(op.ContainsKey("sign"))item.sign=Field(op,"sign");
            if(On(op,"cancelled"))item.cancelled=true;
            if(On(op,"done"))item.done=true;
            if(op.ContainsKey("proof"))item.proof=Field(op,"proof");
        }
        return temp;
    }
    void RememberEdit(string sid,List<string> before){
        string memory;turnMemory.TryGetValue(sid,out memory);
        var r=RunCore(new{role="remember",before,now=NowMs(),memory=memory??"{}",items=TurnItems(sid)});
        KeepMemory(sid,r);
        var ids=StringList(r,"aimIds");
        Aim(sid,ForSession(sid).Where(t=>ids.Contains(t.key)));
    }
    void CheckShortTurn(){
        string id="bare-short";
        foreach(bool mode in new[]{false,true}){
            bool old=smart;smart=mode;
            Expect(ShortTurn(id,true,"做啊")&&!ForSession(id).Any(),"no orphan");
            ShortTurn(id,false,"我觉得还应该做一个**通用接入入口**，让其他编程工具也能把对话内容交给 mousecheck。");
            ShortTurn("unrelated",true,"加一个");Expect(!ForSession("unrelated").Any(),"isolated");
            ShortTurn(id,true,"做啊");Expect(ForSession(id).Single().title=="做一个通用接入入口"&&!ForSession(id).Single().done,"last offer");
            ShortTurn(id,false,"我建议添加搜索框。也可以增加筛选。");ShortTurn(id,true,"那你现在加");
            ShortTurn(id,false,"我可以修复标题。");ShortTurn(id,true,"为什么");ShortTurn(id,true,"修吧");
            Expect(ForSession(id).Count()==1,"ambiguity and normal requests");
            items.RemoveAll(t=>t.session==id);watching.Remove(id);returned.Remove(id);
            ShortTurn(id,false,"我建议把工具栏迁移到新版。");
            ShortTurn(id,true,"。。。。。。");ShortTurn(id,false,"对不起，我错了。");
            ShortTurn(id,true,"你倒是做啊？");
            Expect(ForSession(id).Single().title=="把工具栏迁移到新版"&&watching.Contains(id),"context retained");
            Expect(Review(id,"对不起，我错了。",false).Contains("block"),"short imperative is armed");
            ShortTurn(id,true,"保存了");Expect(ForSession(id).Count()==1&&watching.Contains(id),"status is not a task and keeps follow-up");
            ShortTurn(id,true,"刚才又没记也没催");ShortTurn(id,true,"一项都不勾，也把保存了误记为待办");
            Expect(ForSession(id).Count()==5&&watching.Contains(id),"separate complaints");
            items.RemoveAll(t=>t.session==id);watching.Remove(id);returned.Remove(id);reviewNotes.Remove(id);smart=old;
        }
    }

    static bool Followable(Item a){return !a.done&&!a.cancelled&&!a.removed&&a.follow&&a.session!="";}
    Button FollowButton(Item a,Dictionary<string,object> node=null){
        if(node==null)node=NodeList(PanelPlan(),"nodes").First(n=>Field(n,"id")==a.key);
        var grid=G(36,-1);grid.Margin=new Thickness(4,0,4,0);
        var track=new Border{Width=30,Height=17,CornerRadius=new CornerRadius(9),Background=B(a.follow?sage:"#D6D9D0"),HorizontalAlignment=HorizontalAlignment.Center};
        track.Child=new Border{Width=13,Height=13,CornerRadius=new CornerRadius(7),Background=Brushes.White,Margin=new Thickness(2),HorizontalAlignment=a.follow?HorizontalAlignment.Right:HorizontalAlignment.Left};
        Put(grid,track,0);
        var txt=T("自动跟进",12,a.follow?sage:muted);txt.Margin=new Thickness(5,0,0,0);Put(grid,txt,1);
        var b=Btn(grid,Field(node,"followLabel"),()=>{
            if(a.removed||a.cancelled||a.done||writing)return;
            EditCard(a,"follow");
            if(!test&&!demo){
                try{Store(file);}catch{a.follow=!a.follow;Note("无法保存，已保留原设置");return;}
            }
            if(a.follow&&a.session!=""&&!paused.Contains(a.session))watching.Add(a.session);
            Refresh();
        });
        b.HorizontalAlignment=HorizontalAlignment.Left;b.Height=30;b.Width=112;
        b.ToolTip=Field(node,"followHint");
        return b;
    }
    void CheckPerTask(){
        var sid="individual";bool prior=smart;smart=false;
        string phrase="我觉得应该增加自由选择是否自动跟进该待办的功能";
        Action<string> say=q=>{pending.Enqueue(json.Serialize(new{session_id=sid,hook_event_name="UserPromptSubmit",prompt=q}));Drain();};
        foreach(bool mode in new[]{false,true}){
            smart=mode;
            say("普通模式不记那条 优化一下");say("普通模式不记那条 优化一下");
            Expect(ForSession(sid).Single().title=="修复普通模式漏记需求的问题","missing intent in either mode");
            Expect(MissingRequest("刚才优化一下那一条智能模式怎么没记")==""&&MissingRequest("普通模式怎么判断？")=="","explanation only");
            items.RemoveAll(t=>t.session==sid);
        }
        smart=false;
        say(phrase);var first=ForSession(sid).Single();Expect(first.follow&&first.title=="每条待办可单独开关自动跟进","feature");
        Turn("other-side",true,"默认关闭",true);Expect(!ForSession("other-side").Any(),"no orphan");
        say("默认开启");
        Expect(ForSession(sid).Single()==first&&first.title.EndsWith("（默认开启）")&&first.original.Contains(phrase),"refine feature");
        Expect(FeatureTitle("能不能让用户自己选是否自动跟进每条任务？").Contains("开关"),"indirect");
        Expect(FeatureTitle("我觉得挺好")==""&&FeatureTitle("我觉得应该增加一点什么功能吗")==""&&FeatureTitle("要不要增加提醒功能？")=="","discussion");
        AddAuto(sid,"添加搜索按钮","添加搜索按钮");var second=ForSession(sid).Last();
        expanded.Add(first);Refresh();Press(FollowButton(first));Expect(!first.follow&&second.follow&&!first.done,"one only");
        string r=Review(sid,"还有事",false);Expect(!r.Contains("单独开关")&&r.Contains("搜索按钮"),"exclude one");
        returned.Remove(sid);Press(FollowButton(second));Expect(Review(sid,"还有事",false)=="{}","all quiet");
        Local(sid,false,"已完成：添加搜索按钮");Expect(second.done,"still match");
        Press(FollowButton(first));Expect(Review(sid,"还有事",false).Contains("单独开关"),"reenable");
        Press(FollowButton(first));string tmp=Path.Combine(folder,"test-follow.xml");Store(tmp);
        items.Clear();Read(tmp);Expect(!ForSession(sid).First().follow,"persist");
        var doc=XElement.Load(tmp);doc.Elements("task").Attributes("follow").Remove();doc.Save(tmp);
        items.Clear();Read(tmp);Expect(ForSession(sid).All(t=>t.follow),"legacy");
        File.Delete(tmp);items.Clear();expanded.Clear();watching.Remove(sid);returned.Remove(sid);turnMemory.Clear();reviewNotes.Clear();recentSession="";sessions.Remove(sid);smart=prior;Refresh();
    }


    void Check(){
        CheckPerTask();
        CheckNotice();
        CheckShortTurn();
        CheckReceipts();
        RuleDialog();
        CheckDocuments();
        Expect(!Scrub("password=abc123 token:bb22 sk-notarealsecret1122").Contains("abc123")&&
            !Scrub("Bearer aaaaaaa").Contains("aaaaaaa")&&!Scrub("sk-notarealsecret1122").Contains("notareal"),"secret masking");
        string s="demo";
        pending.Enqueue(json.Serialize(new{session_id=s,hook_event_name="UserPromptSubmit",prompt="帮我检查手机布局，补上删除按钮；缩短待办文案"}));Drain();
        Expect(items.Count==3,"split "+items.Count);
        pending.Enqueue(json.Serialize(new{session_id=s,hook_event_name="Stop",last_assistant_message="准备检查手机布局。已完成：缩短待办文案"}));Drain();
        Expect(!items[0].done&&items[2].done,"ordinary");
        items[0].original="检查手机布局，确保在小屏幕上也能看清整条待办，右侧按钮不会挡住文字。";
        items[1].title=items[1].original="补上删除按钮，误删后可以撤销并恢复到原来的位置";
        Refresh();Capture("preview");
        var footer=(Grid)manageButton.Parent;
        foreach(Button footControl in footer.Children){footControl.Background=B("#ECEFE0");}
        Capture("footer");Press((Button)footer.Children[0]);
        foreach(Button footControl in footer.Children){
            var textOnFoot=(TextBlock)footControl.Content;var pt=textOnFoot.TranslatePoint(new Point(textOnFoot.ActualWidth/2,textOnFoot.ActualHeight/2),footControl);
            Expect(textOnFoot.TextAlignment==TextAlignment.Center&&Math.Abs(pt.X-footControl.ActualWidth/2)<=1&&Math.Abs(pt.Y-footControl.ActualHeight/2)<=1,"footer centered");
            footControl.Background=B("#00000000");
        }
        Press((Button)((Grid)rows.Children[3]).Children[1]);Expect(expanded.Contains(items[1]),"expand");Capture("expanded");
        Press((Button)((Grid)rows.Children[3]).Children[1]);Expect(!expanded.Contains(items[1]),"close");
        Press(fold);Expect(view.Visibility==Visibility.Collapsed,"fold");Press(fold);
        Press(plus);editor.Text="记个备忘";Commit();Expect(items.Count==4,"add");
        Begin(items[3]);editor.Text="手动改过";Commit();Expect(items[3].manual,"edit");
        var a=items[0];var b=items[1];
        Func<Item,string,string,string> eventJson=(item,verb,quote)=>json.Serialize(new{changes=new[]{new{action=verb,id=item.key,quote=quote,title=""}}});
        Changes(s,false,"准备检查屏幕",eventJson(a,"done","准备检查屏幕"));Expect(!a.done,"plan");
        Changes(s,false,"有别的结果",eventJson(a,"done","检查通过"));Expect(!a.done,"missing quote");
        Changes(s,false,"检查通过，按钮正常",eventJson(a,"done","检查通过"));Expect(a.done&&a.proof!="","smart");
        Refresh();Press((Button)((Grid)rows.Children[1]).Children[0]);Expect(b.done,"check");
        Toggle(a);Changes(s,false,"检查通过",eventJson(a,"done","检查通过"));Expect(!a.done,"manual lock");
        Remove(a);AddAuto(s,a.title,a.original);Expect(items.Count==4,"no resurrection");EditCard(undo,"restore");undo=null;
        Local(s,true,"请添加提醒");var z=items.Last();Changes("other",true,"不用加提醒",eventJson(z,"cancel","不用加提醒"));Expect(!z.cancelled,"scope");
        Changes(s,true,"不用加提醒",eventJson(z,"cancel","不用加提醒"));Expect(z.cancelled,"cancel");
        string path=Path.Combine(folder,"sample-test.xml");Store(path);items.Clear();Read(path);Expect(items.Count==5&&items[4].cancelled&&items[3].title=="手动改过","storage");File.Delete(path);
        PipeCheck();
        items.Clear();expanded.Clear();undo=null;
        for(int n=0;n<6;n++){
            Example(n);
            if(n==4){Expect(returned.Contains("show")&&items.Count(x=>!x.done&&!x.cancelled)==1,"demo block");Capture("review");}
        }
        Expect(items.Count==4&&items.Count(x=>x.done)==3&&items.Count(x=>x.cancelled)==1,"demo close");Capture("complete");
        items.Clear();aliases.Clear();showSources=true;
        Local("work",true,"检查手机布局，添加说明");
        Local("google/test",true,"检查加法，添加说明");
        Local("google/test",false,"已完成：添加说明");
        recentSession="google/test";Refresh();
        Expect(!ForSession("work").Last().done&&ForSession(recentSession).Last().done,"same label in separate windows");
        Expect(SourceName("work")!=SourceName(recentSession),"clear source labels");
        Capture("sources");
        FocusChat("fresh");Expect(recentSession=="fresh"&&SourceName("fresh").Contains("新对话"),"auto locate");
        Press(plus);editor.Text="添加说明";Commit();
        Expect(ForSession("fresh").Single().manual&&ForSession("work").Count()==2,"manual scoped");
        var added=ForSession("fresh").Single();Begin(added);editor.Text="手动改字";Commit();
        Expect(added.title=="手动改字","edit scoped");
        pending.Enqueue(json.Serialize(new{session_id="work",hook_event_name="Stop",last_assistant_message="已完成：检查手机布局"}));Drain();
        Expect(recentSession=="fresh","background reply did not switch");
        Capture("located");
        int beforeDone=rows.Children.Count;
        Expect(doneButtons.Count==2&&openDone.Count==0,"done folded by default");
        Press(doneButtons["work"]);
        Expect(rows.Children.Count>beforeDone&&!openDone.Contains("google/test"),"only one group expands");
        Press(doneButtons["work"]);
        Expect(rows.Children.Count==beforeDone,"done folds again");
        var finished=ForSession("work").First();
        Press(doneButtons["work"]);Toggle(finished);
        Expect(!doneButtons.ContainsKey("work")&&!finished.done,"restore to active list");
        Toggle(finished);Expect(!openDone.Contains("work"),"newly finished collapsed");
        Press(pinButtons["work"]);FocusChat("fresh");Expect(shownGroups.First()=="work"&&shownGroups[1]=="fresh","manual first");
        FocusChat("blank");Expect(shownGroups.First()=="work"&&shownGroups[1]=="blank","empty active");
        FocusChat("fresh");Press(pinButtons["google/test"]);Expect(shownGroups.First()=="google/test"&&shownGroups[1]=="work","two pins");
        Capture("pinned");
        names["work"]=new[]{"整理年度报告","codex-tui","unique"};
        names["fresh"]=new[]{"设计 App 首页","codex-tui","unique"};
        names["google/test"]=new[]{"检查 App 布局","Gemini","unique"};
        Press(manageButton);Expect(manager!=null&&tabs.ContainsKey("Antigravity")&&tabs.ContainsKey("Codex"),"manager opens");
        var board=(FrameworkElement)manager.Content;board.Measure(new Size(420,475));board.Arrange(new Rect(0,0,420,475));board.UpdateLayout();
        var shot=new RenderTargetBitmap(840,950,192,192,PixelFormats.Pbgra32);shot.Render(board);
        var encoder=new PngBitmapEncoder();encoder.Frames.Add(BitmapFrame.Create(shot));
        using(var output=File.Create(Path.Combine(folder,"manager.png")))encoder.Save(output);
        search.Text=" app ";Expect(actions.Count==2,"search titles");
        Press(tabs["Codex"]);Expect(actions.Count==1&&actions.ContainsKey("fresh"),"combine");
        Press(tabs["Antigravity"]);Expect(actions.Count==1&&actions.ContainsKey("google/test"),"source");
        search.Text="年度";Expect(actions.Count==0,"empty filter");
        Press(tabs[""]);Expect(actions.Count==1&&actions.ContainsKey("work"),"cross source");
        Press(clearSearch);Expect(actions.Count>=3,"clear search");
        answerTest=false;Press(actions["work"]);Expect(!paused.Contains("work"),"manager cancel pause");answerTest=true;
        manager.Close();names.Remove("work");names.Remove("fresh");names.Remove("google/test");
        Press(pinButtons["google/test"]);Press(pinButtons["work"]);Expect(shownGroups.First()=="fresh","unpin");
        int oldRows=rows.Children.Count;
        Press(groupButtons["work"]);
        Expect(foldedGroups.Contains("work")&&!foldedGroups.Contains("fresh")&&recentSession=="fresh"&&rows.Children.Count<oldRows,"fold only clicked group");
        Press(groupButtons["work"]);
        Expect(rows.Children.Count==oldRows&&recentSession=="fresh","expand");
        Press(groupButtons["fresh"]);Press(plus);Expect(!foldedGroups.Contains("fresh"),"manual opens group");
        writing=false;Refresh();
        Expect(Field(RunCore(new{role="select",process="Codex",title="",targets=new object[0],names=new[]{" 旅行 "},
            labels=new Dictionary<string,string[]>{{"a",new[]{"旅行","Codex Desktop","unique"}}}}),"sid")=="a","exact selection");
        Local("indirect",true,"列表名称不能直接用项目名吗 比如这个叫旅行");
        Expect(ForSession("indirect").Single().title=="列表名称用项目名","indirect");
        Local("scope",true,"我们的目标是获奖，要多考虑不同情况；每次都要简洁；标题有点生硬");
        Expect(!ForSession("scope").Any(),"context ignored");
        Local("scope",true,"给新手用，添加导出示例");
        Expect(ForSession("scope").Count()==1&&ForSession("scope").Any(v=>v.title=="添加导出示例"),"deliverable");
        Local("scope",true,"把设计方向写进工作记忆");
        Expect(ForSession("scope").Any(v=>v.title.Contains("工作记忆")),"one-time action");
        Local("ordinary",true,"普通模式怎么检查任务是否完成 还有普通没办法提炼待办吗");
        Expect(!ForSession("ordinary").Any(),"consultation");
        Local("ordinary",true,"标题栏最右加上图钉图标 点击置顶/取消置顶");
        Expect(ForSession("ordinary").Count()==2,"ordinary split");
        Local("brief",true,"删除待办增加弹窗二次确认 修改标题；手动置顶>自动置顶");
        Expect(ForSession("brief").Count()==3&&ForSession("brief").First().title=="删除待办前二次确认","short plain");
        CheckDetails();CheckGroups();CheckParts();CheckStartup();CheckReports();CheckCoverage();CheckRules();
        Expect(!Duplicate("a","1",true,"x","hook")&&Duplicate("a","1",true,"x","follow")&&!Duplicate("a","2",true,"x","follow"),"double delivery");
        Expect(Duplicate("b","1",false,"x","follow"),"unseen answer");
        Store(path);items.Clear();Read(path);Expect(ForSession("fresh").Single().title=="手动改字"&&ForSession("work").First().done&&!ForSession("work").Last().done,"reopen");File.Delete(path);
    }
    [STAThread] public static int Main(string[] args){
        test=args.Contains("--test");
        if(test&&args.Length>=2&&args[1]=="--queue-fixture")return QueueFixture(args);
        autoGoogle=args.Contains("--ag-auto");freeOnly=args.Contains("--ag-free");
        if(test||args.Contains("--offline")||args.Contains("--trial")||args.Contains("--demo"))folder=appDir;
        else LoadRegistration();
        if(args.Contains("--health"))return ProviderHealth();
        Directory.CreateDirectory(folder);
        demo=false;
        isolated=args.Contains("--offline");
        keep=args.Contains("--keep");
        trial=args.Contains("--trial");
        delivery=args.Contains("--recover")?"recover":args.Contains("--follow")?"follow":args.Contains("--hook")?"hook":"";
        bridge=(args.FirstOrDefault(a=>a.StartsWith("--bridge="))??"--bridge=").Substring(9);
        forcedEvent=(args.FirstOrDefault(a=>a.StartsWith("--event="))??"--event=").Substring(8);
        if(bridge!=""){
            int rc=Forward(args.Contains("--watch"),false);
            if(!bridgeSent&&(bridge=="gemini"||bridge=="cursor"))Output("{}");
            return rc;
        }
        if(args.Contains("--antigravity")||args.Contains("--notify")||args.Contains("--watch"))return Forward(args.Contains("--watch"),args.Contains("--antigravity"));
        try{
            if(test&&args.Contains("--tray-check"))return TrayCheck();
            if(!test&&NodePath()==null){
                MessageBox.Show("自动跟进使用 MoonBit 引擎，需要安装 Node.js 20 或更新版本。安装到默认位置后再打开。","别漏了");return 2;
            }
            if(test){var testWindow=new Tiny();testWindow.Check();testWindow.CheckModels();File.WriteAllText(Path.Combine(folder,"checks.txt"),"PASS");return 0;}
            bool first;
            using(var single=new System.Threading.Mutex(true,"Local\\"+channel,out first)){
                if(!first){
                    if(args.Contains("--show")||args.Length==0){
                        System.Threading.EventWaitHandle wake;
                        if(System.Threading.EventWaitHandle.TryOpenExisting("Local\\"+channel+"_show",out wake))
                            using(wake){wake.Set();}
                    }
                    return 0;
                }
                var app=new Application();var w=new Tiny();
                if(demo){
                    w.Title="别漏了 · 演示";
                    int step=0;w.Example(step);
                    var clock=new DispatcherTimer{Interval=TimeSpan.FromSeconds(2.6)};
                    clock.Tick+=(s,e)=>{if(!w.writing){w.Example(++step);if(step==5)clock.Stop();}};clock.Start();
                }else w.Listen();
                if(isolated&&keep)w.Title="别漏了 · 离线测试";
                if(trial||(isolated&&!keep)){
                    w.Title=trial?"别漏了 · Gemini 测试":"别漏了 · 离线核对";
                    var quit=new DispatcherTimer{Interval=TimeSpan.FromSeconds(trial?150:14)};
                    quit.Tick+=(s,e)=>{quit.Stop();w.Close();};quit.Start();
                }
                using(var wake=new System.Threading.EventWaitHandle(false,System.Threading.EventResetMode.AutoReset,"Local\\"+channel+"_show")){
                    var signal=System.Threading.ThreadPool.RegisterWaitForSingleObject(wake,(state,timeout)=>w.Dispatcher.BeginInvoke(new Action(()=>{
                        w.RestoreFromTray();
                    })),null,-1,false);
                    try{app.Run(w);}finally{signal.Unregister(null);}
                }
            }
            return 0;
        }catch(Exception e){
            if(test)File.WriteAllText(Path.Combine(folder,"checks.txt"),e.ToString());
            else MessageBox.Show("没有改动已存清单。\n"+e.Message,"别漏了");
            return 1;
        }
    }
}
