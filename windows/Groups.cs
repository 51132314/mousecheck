using System;
using System.Linq;
using System.Collections.Generic;
using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Xml.Linq;
using System.Text.RegularExpressions;
partial class Tiny {
    readonly Dictionary<string,string> since=new Dictionary<string,string>();
    readonly HashSet<string> paused=new HashSet<string>();
    readonly HashSet<string> hiddenGroups=new HashSet<string>();
    readonly HashSet<string> awaitNew=new HashSet<string>();
    readonly Dictionary<string,ContextMenu> menus=new Dictionary<string,ContextMenu>();
    static string settingsFile{get{return Path.Combine(folder,"recording.xml");}}
    bool LiveSettings{get{return !test&&!demo&&!isolated&&!trial;}}
    bool answerTest=true;
    bool Ask(string kind,string subject,string note="",Window owner=null){
        bool copying=kind=="copy",importing=kind=="import"||copying;
        bool pause=kind=="pause",group=kind=="group";
        bool progress=kind=="progress",isInfo=kind=="info"||progress;
        string title=copying?"催办未发送":importing?"导入判断规则？":progress?"待办进度":isInfo?"别漏了":pause?"暂停记录这个对话？":group?"删除这组待办？":"删除这条待办？";
        string action=copying?"复制催办内容":importing?"确认导入":pause?"暂停记录":group?"全部删除":"删除";
        var dialog=new Window{Title=title,Icon=base.Icon,FontFamily=FontFamily,Width=Math.Min(347,SystemParameters.WorkArea.Width),
            SizeToContent=SizeToContent.Height,WindowStyle=WindowStyle.None,AllowsTransparency=true,
            Background=System.Windows.Media.Brushes.Transparent,ResizeMode=ResizeMode.NoResize,ShowInTaskbar=false,Topmost=true,
            WindowStartupLocation=WindowStartupLocation.CenterOwner,UseLayoutRounding=true};
        if(!test)dialog.Owner=owner??manager??this;
        var content=new StackPanel{Margin=new Thickness(19,16,19,17)};
        var card=new Border{CornerRadius=new CornerRadius(17),Margin=new Thickness(11),BorderBrush=B("#DDE1CE"),BorderThickness=new Thickness(1),Background=B("#FFFFFF"),Child=content,
            Effect=new System.Windows.Media.Effects.DropShadowEffect{ShadowDepth=2,BlurRadius=12,Opacity=.17,Color=System.Windows.Media.Color.FromRgb(43,55,40)}};
        var surface=new Grid();surface.Children.Add(card);dialog.Content=surface;
        var header=G(37,-1,26);header.Height=31;Put(header,MouseFace(),0);
        var heading=T(title,16);heading.FontWeight=FontWeights.SemiBold;Put(header,heading,1);
        Put(header,I(cross,"关闭",()=>dialog.DialogResult=false),2);
        header.MouseLeftButtonDown+=(s,e)=>{if(e.LeftButton==System.Windows.Input.MouseButtonState.Pressed)dialog.DragMove();};
        content.Children.Add(header);
        if(progress){
            var stats=RunCore(new{role="progress",items=items.Select(t=>new{t.done,t.cancelled,t.removed}).ToArray()});
            int processed=int.Parse(Field(stats,"processed")),remaining=int.Parse(Field(stats,"remaining"));
            var summary=new StackPanel{Margin=new Thickness(14,12,14,12)};
            var top=G(-1,69);var lineText=T(Field(stats,"label"),14,ink);lineText.FontWeight=FontWeights.SemiBold;
            Put(top,lineText,0);
            var percent=T(Field(stats,"percent"),14,sage);
            percent.HorizontalAlignment=HorizontalAlignment.Right;percent.FontWeight=FontWeights.SemiBold;Put(top,percent,1);
            summary.Children.Add(top);
            var track=new Grid{Height=8,Margin=new Thickness(0,10,0,14)};
            track.ColumnDefinitions.Add(new ColumnDefinition{Width=new GridLength(processed,GridUnitType.Star)});
            track.ColumnDefinitions.Add(new ColumnDefinition{Width=new GridLength(remaining,GridUnitType.Star)});
            var bg=new Border{Background=B("#E1E6D6"),CornerRadius=new CornerRadius(4)};Grid.SetColumnSpan(bg,2);track.Children.Add(bg);
            Put(track,new Border{Background=B("#829664"),CornerRadius=new CornerRadius(4)},0);summary.Children.Add(track);
            var nums=G(-1,-1,-1);
            var types=StringList(stats,"types");var values=StringList(stats,"counts");
            for(int k=0;k<3;k++){
                var cell=new StackPanel();
                var value=T(values[k].ToString(),18,k==0?sage:ink);value.TextAlignment=TextAlignment.Center;value.FontWeight=FontWeights.SemiBold;
                var label=T(types[k],11.5,muted);label.TextAlignment=TextAlignment.Center;
                cell.Children.Add(value);cell.Children.Add(label);Put(nums,cell,k);
            }
            summary.Children.Add(nums);
            content.Children.Add(new Border{Background=B("#F6F7F1"),CornerRadius=new CornerRadius(11),Margin=new Thickness(0,12,0,0),Child=summary});
        }else{
        var subjectLine=T(subject,13);subjectLine.TextWrapping=TextWrapping.Wrap;subjectLine.LineHeight=20;
        var scroll=new ScrollViewer{Content=subjectLine,MaxHeight=Math.Min(126,SystemParameters.WorkArea.Height*.28),VerticalScrollBarVisibility=ScrollBarVisibility.Auto,HorizontalScrollBarVisibility=ScrollBarVisibility.Disabled};
        content.Children.Add(new Border{Child=scroll,CornerRadius=new CornerRadius(9),Background=B("#F4F6EF"),Padding=new Thickness(12,10,12,10),Margin=new Thickness(0,13,0,0)});
        }
        if(note!=""){var info=T(note,12,muted);info.TextWrapping=TextWrapping.Wrap;info.LineHeight=18;info.Margin=new Thickness(3,9,2,0);content.Children.Add(info);}
        var bar=G(-1,10,-1);bar.Margin=new Thickness(0,17,0,0);content.Children.Add(bar);
        var back=T(isInfo?"知道了":"取消",13,sage);back.HorizontalAlignment=HorizontalAlignment.Center;
        var cancel=Btn(back,back.Text,()=>dialog.DialogResult=false,"#E8EDD5","#DBE4C4",9);cancel.Height=34;cancel.IsCancel=true;Put(bar,cancel,0);
        var go=T(action,13,(pause||importing)?"#FFFFFF":"#8A4147");go.HorizontalAlignment=HorizontalAlignment.Center;go.FontWeight=FontWeights.SemiBold;
        var accept=Btn(go,action,()=>dialog.DialogResult=true,(pause||importing)?sage:"#F7E8E7",(pause||importing)?"#455331":"#F2DADB",9);accept.Height=34;if(isInfo)Grid.SetColumnSpan(cancel,3);else Put(bar,accept,2);
        dialog.ContentRendered+=(s,e)=>{cancel.Focus();};
        if(test){
            dialog.Opacity=0;dialog.ShowActivated=false;dialog.Topmost=false;
            dialog.Loaded+=(s,e)=>dialog.Dispatcher.BeginInvoke(new Action(()=>{
                if(kind=="single"||kind=="group"||progress||importing){
                    surface.UpdateLayout();
                    var pic=new System.Windows.Media.Imaging.RenderTargetBitmap((int)Math.Ceiling(surface.ActualWidth*2),(int)Math.Ceiling(surface.ActualHeight*2),192,192,System.Windows.Media.PixelFormats.Pbgra32);
                    pic.Render(surface);var enc=new System.Windows.Media.Imaging.PngBitmapEncoder();enc.Frames.Add(System.Windows.Media.Imaging.BitmapFrame.Create(pic));
                    using(var f=File.Create(Path.Combine(folder,"confirm-"+kind+".png")))enc.Save(f);
                }
                Press(!isInfo&&answerTest?accept:cancel);
            }));
        }
        return dialog.ShowDialog()==true;
    }

    // Lets the person set the source and title shown for one conversation.
    // Empty title and "自动判断" go back to the automatic rules.
    void RenameChat(string sid){
        if(writing||busy){Note("请先结束当前编辑或整理");return;}
        var label=ChatLabel(sid);
        string[] own;chatNames.TryGetValue(sid,out own);
        var dialog=new Window{Title="修改来源和标题",Icon=base.Icon,FontFamily=FontFamily,Width=Math.Min(347,SystemParameters.WorkArea.Width),
            SizeToContent=SizeToContent.Height,WindowStyle=WindowStyle.None,AllowsTransparency=true,
            Background=System.Windows.Media.Brushes.Transparent,ResizeMode=ResizeMode.NoResize,ShowInTaskbar=false,Topmost=true,
            WindowStartupLocation=WindowStartupLocation.CenterOwner,UseLayoutRounding=true};
        if(!test)dialog.Owner=manager??this;
        var content=new StackPanel{Margin=new Thickness(19,16,19,17)};
        var card=new Border{CornerRadius=new CornerRadius(17),Margin=new Thickness(11),BorderBrush=B("#DDE1CE"),BorderThickness=new Thickness(1),Background=B("#FFFFFF"),Child=content,
            Effect=new System.Windows.Media.Effects.DropShadowEffect{ShadowDepth=2,BlurRadius=12,Opacity=.17,Color=System.Windows.Media.Color.FromRgb(43,55,40)}};
        var surface=new Grid();surface.Children.Add(card);dialog.Content=surface;
        var header=G(37,-1,26);header.Height=31;Put(header,MouseFace(),0);
        var heading=T("修改来源和标题",16);heading.FontWeight=FontWeights.SemiBold;Put(header,heading,1);
        Put(header,I(cross,"关闭",()=>dialog.DialogResult=false),2);
        header.MouseLeftButtonDown+=(s,e)=>{if(e.LeftButton==System.Windows.Input.MouseButtonState.Pressed)dialog.DragMove();};
        content.Children.Add(header);
        var titleCaption=T("标题（留空则自动）",12,muted);titleCaption.Margin=new Thickness(3,13,0,5);content.Children.Add(titleCaption);
        var titleBox=new TextBox{Text=own==null||own[1]==""?Field(label,"title"):own[1],FontSize=14,Padding=new Thickness(8,6,8,6),MaxLength=40};
        Label(titleBox,"标题");content.Children.Add(titleBox);
        var sourceCaption=T("来源",12,muted);sourceCaption.Margin=new Thickness(3,11,0,5);content.Children.Add(sourceCaption);
        var choices=StringList(label,"choices");
        var sourceBox=new ComboBox{FontSize=14,Padding=new Thickness(8,5,8,5)};
        foreach(var c in choices)sourceBox.Items.Add(c==""?"自动判断（现在是 "+SourceLabel(sid)+"）":c);
        int current=own==null?0:Array.IndexOf(choices,own[0]);sourceBox.SelectedIndex=current<0?0:current;
        Label(sourceBox,"来源");content.Children.Add(sourceBox);
        var bar=G(-1,10,-1);bar.Margin=new Thickness(0,17,0,0);content.Children.Add(bar);
        var back=T("取消",13,sage);back.HorizontalAlignment=HorizontalAlignment.Center;
        var cancel=Btn(back,"取消",()=>dialog.DialogResult=false,"#E8EDD5","#DBE4C4",9);cancel.Height=34;cancel.IsCancel=true;Put(bar,cancel,0);
        var go=T("保存",13,"#FFFFFF");go.HorizontalAlignment=HorizontalAlignment.Center;go.FontWeight=FontWeights.SemiBold;
        var accept=Btn(go,"保存",()=>dialog.DialogResult=true,sage,"#455331",9);accept.Height=34;accept.IsDefault=true;Put(bar,accept,2);
        dialog.ContentRendered+=(s,e)=>{titleBox.Focus();titleBox.SelectAll();};
        if(test){dialog.Opacity=0;dialog.ShowActivated=false;dialog.Topmost=false;dialog.Loaded+=(s,e)=>dialog.Dispatcher.BeginInvoke(new Action(()=>Press(answerTest?accept:cancel)));}
        if(dialog.ShowDialog()!=true)return;
        string chosen=sourceBox.SelectedIndex>0?choices[sourceBox.SelectedIndex]:"";
        string typed=titleBox.Text.Trim();
        // Keeping the automatic title unchanged does not pin it.
        if(own==null&&typed==Field(label,"title"))typed="";
        if(chosen==""&&typed=="")chatNames.Remove(sid);else chatNames[sid]=new[]{chosen,typed};
        Save();Refresh();
    }
    bool Ask(string question){
        if(test)return answerTest;
        return MessageBox.Show(manager??this,question,"别漏了",MessageBoxButton.YesNo,MessageBoxImage.Question,MessageBoxResult.No)==MessageBoxResult.Yes;
    }
    void ReadSettings(){
        if(!LiveSettings||!File.Exists(settingsFile))return;
        foreach(var g in XElement.Load(settingsFile).Elements("chat")){
            string sid=(string)g.Attribute("id");
            if(g.Attribute("since")!=null)since[sid]=(string)g.Attribute("since");
            if((bool)g.Attribute("paused"))paused.Add(sid);
            if((bool)g.Attribute("hidden"))hiddenGroups.Add(sid);
            if((bool)g.Attribute("wait"))awaitNew.Add(sid);
        }
        if(hiddenGroups.Contains(recentSession))recentSession="";
    }
    void WriteSettings(){
        if(!LiveSettings)return;
        var state=new XElement("recording",paused.Union(hiddenGroups).Union(awaitNew).Select(x=>new XElement("chat",
            new XAttribute("id",x),new XAttribute("since",since.ContainsKey(x)?since[x]:""),new XAttribute("paused",paused.Contains(x)),new XAttribute("hidden",hiddenGroups.Contains(x)),new XAttribute("wait",awaitNew.Contains(x)))));
        state.Save(settingsFile+".new");
        if(File.Exists(settingsFile))File.Replace(settingsFile+".new",settingsFile,null);else File.Move(settingsFile+".new",settingsFile);
    }
    void ChangeGroup(string sid,string action){
        if(writing||busy){Note("请先结束当前编辑或整理");return;}
        var state=GroupState(sid,action);
        if(!On(state,"allowed"))return;
        string confirm=Field(state,"confirm");
        if(confirm!=""&&!Ask(confirm,SourceName(sid),Field(state,"note").Replace("{count}",ForSession(sid).Count().ToString())))return;
        liveTurns.Remove(sid);nudges.Remove(sid);savedReviews.Remove(sid);
        watching.Remove(sid);returned.Remove(sid);context.Remove(sid);turnObject.Remove(sid);turnMemory.Remove(sid);inspections.Remove(sid);turnTask.Remove(sid);
        lastDelivery.Remove(sid+"/user");lastDelivery.Remove(sid+"/answer");
        activeTurns.RemoveWhere(t=>t.StartsWith(sid,StringComparison.Ordinal));
        awaitNew.Add(sid);
        since[sid]=DateTime.UtcNow.ToString("yyyy-MM-ddTHH:mm:ss.fffZ",System.Globalization.CultureInfo.InvariantCulture);
        if(On(state,"paused"))paused.Add(sid);else paused.Remove(sid);
        if(On(state,"hidden"))hiddenGroups.Add(sid);else hiddenGroups.Remove(sid);
        cursorTurns.Remove(sid);cursorReady.Remove(sid);
        if(On(state,"remove")){
            captions.Remove(sid);
            items.RemoveAll(a=>a.session==sid);
            if(undo!=null&&undo.session==sid)undo=null;
            foldedGroups.Remove(sid);expanded.RemoveWhere(a=>a.session==sid);
            if(pins.Contains(sid))ChangePin(sid);
            if(recentSession==sid)recentSession="";
            Save();
        }
        WriteSettings();Refresh();
    }
    MenuItem Option(string text,Action act){
        var m=new MenuItem{Header=text,Padding=new Thickness(8,6,12,6)};
        m.Click+=(s,e)=>act();return m;
    }
    MenuItem ChatOption(string text,string symbol,bool danger,Action click){
        var item=Option(text,click);Label(item,text);item.ToolTip=null;
        var box=new FrameworkElementFactory(typeof(Border),"highlight");
        box.SetValue(Border.CornerRadiusProperty,new CornerRadius(8));
        box.SetValue(Border.BackgroundProperty,B("#00000000"));
        box.SetValue(Border.PaddingProperty,new Thickness(11,0,13,0));
        box.SetValue(FrameworkElement.HeightProperty,35.0);
        var row=new FrameworkElementFactory(typeof(StackPanel));row.SetValue(StackPanel.OrientationProperty,Orientation.Horizontal);
        var icon=new FrameworkElementFactory(typeof(System.Windows.Shapes.Path));
        icon.SetValue(System.Windows.Shapes.Path.DataProperty,System.Windows.Media.Geometry.Parse(symbol));
        icon.SetValue(System.Windows.Shapes.Shape.StrokeProperty,B(danger?"#984F55":sage));
        icon.SetValue(System.Windows.Shapes.Shape.StrokeThicknessProperty,1.6);
        icon.SetValue(System.Windows.Shapes.Shape.StrokeLineJoinProperty,System.Windows.Media.PenLineJoin.Round);
        icon.SetValue(System.Windows.Shapes.Shape.StrokeStartLineCapProperty,System.Windows.Media.PenLineCap.Round);
        icon.SetValue(System.Windows.Shapes.Shape.StrokeEndLineCapProperty,System.Windows.Media.PenLineCap.Round);
        icon.SetValue(FrameworkElement.WidthProperty,16.0);icon.SetValue(FrameworkElement.HeightProperty,16.0);
        icon.SetValue(FrameworkElement.VerticalAlignmentProperty,VerticalAlignment.Center);row.AppendChild(icon);
        var label=new FrameworkElementFactory(typeof(TextBlock));label.SetValue(TextBlock.TextProperty,text);
        label.SetValue(TextBlock.ForegroundProperty,B(danger?"#90484F":ink));label.SetValue(TextBlock.FontSizeProperty,13.0);
        label.SetValue(FrameworkElement.MarginProperty,new Thickness(10,0,0,0));label.SetValue(FrameworkElement.VerticalAlignmentProperty,VerticalAlignment.Center);
        row.AppendChild(label);box.AppendChild(row);
        var template=new ControlTemplate(typeof(MenuItem)){VisualTree=box};
        var highlight=new Trigger{Property=MenuItem.IsHighlightedProperty,Value=true};
        highlight.Setters.Add(new Setter(Border.BackgroundProperty,B(danger?"#F9EEEE":"#E8EDD5"),"highlight"));
        template.Triggers.Add(highlight);item.Template=template;return item;
    }
    ContextMenu PopupMenu(){
        var menu=new ContextMenu{FontFamily=FontFamily,Background=B("#00000000"),HasDropShadow=false};
        var box=new FrameworkElementFactory(typeof(Border));
        box.SetValue(Border.BackgroundProperty,B("#FFFFFF"));box.SetValue(Border.CornerRadiusProperty,new CornerRadius(13));
        box.SetValue(Border.BorderBrushProperty,B("#DDE1CE"));box.SetValue(Border.BorderThicknessProperty,new Thickness(1));
        box.SetValue(Border.PaddingProperty,new Thickness(5));box.SetValue(FrameworkElement.MarginProperty,new Thickness(6));
        box.SetValue(UIElement.EffectProperty,new System.Windows.Media.Effects.DropShadowEffect{ShadowDepth=1,BlurRadius=7,Opacity=.16,Color=System.Windows.Media.Color.FromRgb(43,55,40)});
        box.AppendChild(new FrameworkElementFactory(typeof(ItemsPresenter)));
        menu.Template=new ControlTemplate(typeof(ContextMenu)){VisualTree=box};return menu;
    }
    Dictionary<string,object> GroupState(string sid,string action){
        return RunCore(new{role="group",sid,action,paused=paused.Contains(sid),hidden=hiddenGroups.Contains(sid),populated=ForSession(sid).Any()});
    }
    ContextMenu MenuFor(string sid,Dictionary<string,object> state=null){
        if(state==null)state=GroupState(sid,"");
        var menu=PopupMenu();
        var op=Field(state,"toggle");
        if(op!="")menu.Items.Add(ChatOption(Field(state,"label"),op=="resume"?"M 4,2.8 L 13,8 L 4,13.2 Z":"M 5,3 V 13 M 11,3 V 13",false,()=>ChangeGroup(sid,op)));
        if(On(state,"canRename"))menu.Items.Add(ChatOption("修改来源和标题",pencil,false,()=>RenameChat(sid)));
        if(On(state,"canDelete"))menu.Items.Add(ChatOption("删除",trash,true,()=>ChangeGroup(sid,"delete")));
        return menu;
    }
    void TestMenu(string id,bool resume){
        var menu=menus[id];menu.ApplyTemplate();menu.Measure(new Size(260,200));menu.Arrange(new Rect(menu.DesiredSize));menu.UpdateLayout();
        var cell=(MenuItem)menu.Items[0];Expect(cell.ActualWidth>90&&cell.ActualHeight>=32,"menu size");
        var pic=new System.Windows.Media.Imaging.RenderTargetBitmap((int)Math.Ceiling(menu.ActualWidth*2),(int)Math.Ceiling(menu.ActualHeight*2),192,192,System.Windows.Media.PixelFormats.Pbgra32);
        pic.Render(menu);var enc=new System.Windows.Media.Imaging.PngBitmapEncoder();enc.Frames.Add(System.Windows.Media.Imaging.BitmapFrame.Create(pic));
        using(var f=File.Create(Path.Combine(folder,resume?"resume.png":"pause.png")))enc.Save(f);
        cell.RaiseEvent(new RoutedEventArgs(MenuItem.ClickEvent));
    }

    Window manager;
    TextBox search;
    StackPanel results,filters;
    ScrollViewer browser;
    TextBlock resultCount;
    Button clearSearch,openSettings;
    string chosen="";
    readonly Dictionary<string,Button> tabs=new Dictionary<string,Button>(), actions=new Dictionary<string,Button>();
    string Origin(string id){return SourceLabel(id);}
    string ChatTitle(string id){return Field(ChatLabel(id),"title");}
    Button Pill(string title,Action click,bool on){
        var t=T(title,12,on?sage:muted);t.Margin=new Thickness(12,0,12,0);t.HorizontalAlignment=HorizontalAlignment.Center;
        if(on)t.FontWeight=FontWeights.SemiBold;
        var b=Btn(t,title,click,on?"#E3E9CE":"#F4F6F0","#E9EDE0",14);b.Height=28;return b;
    }
    void ShowManager(){
        if(manager!=null){manager.WindowState=WindowState.Normal;manager.Activate();search.Focus();return;}
        var w=manager=new Window{Title="别漏了 · 管理对话",Icon=base.Icon,FontFamily=FontFamily,Width=Math.Min(460,SystemParameters.WorkArea.Width),Height=Math.Min(540,SystemParameters.WorkArea.Height),
            MinWidth=Math.Min(370,SystemParameters.WorkArea.Width),MinHeight=Math.Min(300,SystemParameters.WorkArea.Height),WindowStartupLocation=WindowStartupLocation.CenterScreen,Background=B("#FFFFFF"),ShowInTaskbar=false,Topmost=true};
        if(!test)w.Owner=this;
        chosen="";
        var panel=new DockPanel{Background=B("#FFFFFF"),Margin=new Thickness(18,14,18,14)};
        w.WindowStyle=WindowStyle.None;w.AllowsTransparency=true;w.Background=B("#00000000");w.ResizeMode=ResizeMode.CanResizeWithGrip;
        var wrap=new Grid();
        wrap.Children.Add(new Border{Child=panel,Background=B("#FFFFFF"),BorderBrush=B("#DDE1CE"),BorderThickness=new Thickness(1),CornerRadius=new CornerRadius(19),Margin=new Thickness(10),
        Effect=new System.Windows.Media.Effects.DropShadowEffect{ShadowDepth=2,BlurRadius=12,Opacity=.18,Color=System.Windows.Media.Color.FromRgb(43,55,40)}});
        w.Content=wrap;
        var header=G(39,-1,84,36);header.Height=35;Put(header,MouseFace(),0);
        var title=T("管理对话",18);title.FontWeight=FontWeights.SemiBold;Put(header,title,1);
        openSettings=Pill("设置 ▾",()=>{
            var m=ManagerOptions();m.PlacementTarget=openSettings;m.Placement=System.Windows.Controls.Primitives.PlacementMode.Bottom;m.IsOpen=true;
        },false);
        openSettings.HorizontalAlignment=HorizontalAlignment.Right;
        if(LiveSettings||test)Put(header,openSettings,2);
        var closeManager=I(cross,"关闭管理",()=>w.Close());closeManager.HorizontalAlignment=HorizontalAlignment.Right;Put(header,closeManager,3);
        header.MouseLeftButtonDown+=(s,e)=>{if(e.LeftButton==System.Windows.Input.MouseButtonState.Pressed)w.DragMove();};
        DockPanel.SetDock(header,Dock.Top);panel.Children.Add(header);
        var bar=G(34,-1,33);var glass=Icon("M 12,6.8 A 5.2,5.2 0 1 1 1.6,6.8 A 5.2,5.2 0 1 1 12,6.8 M 10.6,10.6 L 14.8,14.8",muted);
        glass.VerticalAlignment=VerticalAlignment.Center;glass.HorizontalAlignment=HorizontalAlignment.Center;Put(bar,glass,0);
        var hint=T("搜索对话标题",13,muted);hint.IsHitTestVisible=false;hint.Margin=new Thickness(2,0,0,0);Put(bar,hint,1);
        search=new TextBox{BorderThickness=new Thickness(0),Background=B("#00000000"),VerticalContentAlignment=VerticalAlignment.Center,FontSize=13,Foreground=B(ink),CaretBrush=B(sage)};
        System.Windows.Automation.AutomationProperties.SetName(search,"搜索对话标题");Put(bar,search,1);
        clearSearch=I(cross,"清空搜索",()=>{search.Clear();search.Focus();});clearSearch.Visibility=Visibility.Collapsed;Put(bar,clearSearch,2);
        var frame=new Border{Child=bar,Height=37,Margin=new Thickness(0,13,0,11),CornerRadius=new CornerRadius(9),Background=B("#F6F7EF"),BorderBrush=B("#DDE1CE"),BorderThickness=new Thickness(1)};
        DockPanel.SetDock(frame,Dock.Top);panel.Children.Add(frame);
        filters=new StackPanel{Orientation=Orientation.Horizontal};
        var strip=new ScrollViewer{Content=filters,HorizontalScrollBarVisibility=ScrollBarVisibility.Auto,VerticalScrollBarVisibility=ScrollBarVisibility.Disabled,Margin=new Thickness(0,0,0,7)};
        DockPanel.SetDock(strip,Dock.Top);panel.Children.Add(strip);
        resultCount=T("",11.5,muted);resultCount.Margin=new Thickness(3,9,0,0);DockPanel.SetDock(resultCount,Dock.Bottom);panel.Children.Add(resultCount);
        results=new StackPanel();browser=new ScrollViewer{Content=results,VerticalScrollBarVisibility=ScrollBarVisibility.Auto,HorizontalScrollBarVisibility=ScrollBarVisibility.Disabled};panel.Children.Add(browser);
        search.TextChanged+=(s,e)=>{hint.Visibility=search.Text==""?Visibility.Visible:Visibility.Collapsed;clearSearch.Visibility=search.Text==""?Visibility.Collapsed:Visibility.Visible;browser.ScrollToTop();DrawManager();};
        w.PreviewKeyDown+=(s,e)=>{if(e.Key==System.Windows.Input.Key.Escape){if(search.Text!="")search.Clear();else w.Close();e.Handled=true;}};
        w.Closed+=(s,e)=>{manager=null;tabs.Clear();actions.Clear();search=null;results=null;filters=null;browser=null;openSettings=null;clearSearch=null;resultCount=null;};
        DrawManager();
        if(!test){w.Show();search.Focus();}
    }
    void DrawManager(){
        if(manager==null)return;
        var groups=items.Where(i=>!i.removed).ToLookup(i=>i.session);
        var ids=groups.Select(g=>g.Key).Concat(sessions.Where(s=>names.ContainsKey(s))).Concat(paused)
            .Concat(new[]{recentSession}.Where(s=>s!="")).Distinct();
        var display=RunCore(new{role="manager",current=recentSession,pins=pins.ToArray(),chosen,query=search.Text,
            chats=ids.Select(id=>new{sid=id,name=ChatTitle(id),source=Origin(id),hidden=hiddenGroups.Contains(id),
                paused=paused.Contains(id),hasItems=groups.Contains(id),count=groups[id].Count(t=>!t.done&&!t.cancelled).ToString()}).ToArray()});
        var sources=StringList(display,"sources");
        chosen=Field(display,"chosen");
        if(!tabs.Keys.SequenceEqual(new[]{""}.Concat(sources))||(string)filters.Tag!=chosen){
            filters.Children.Clear();tabs.Clear();filters.Tag=chosen;
            foreach(var src in new[]{""}.Concat(sources)){
                string key=src;var button=Pill(key==""?"全部":key,()=>{chosen=key;browser.ScrollToTop();DrawManager();},key==chosen);
                button.Margin=new Thickness(0,0,6,0);tabs[key]=button;filters.Children.Add(button);
            }
        }
        results.Children.Clear();actions.Clear();
        foreach(var group in NodeList(display,"blocks")){
            var caption=T(Field(group,"caption"),12,sage);caption.FontWeight=FontWeights.SemiBold;caption.Margin=new Thickness(6,12,0,5);results.Children.Add(caption);
            foreach(var entry in NodeList(group,"entries")){
                string sid=Field(entry,"sid"),name=Field(entry,"name");bool stopped=On(entry,"paused");
                var row=G(-1,66,33);row.Height=52;
                var labels=new StackPanel{Margin=new Thickness(8,0,4,0),VerticalAlignment=VerticalAlignment.Center};
                var label=T(name,13.5);label.TextTrimming=TextTrimming.CharacterEllipsis;labels.Children.Add(label);
                var detail=T(Field(entry,"detail"),11.5,muted);labels.Children.Add(detail);
                var jump=Btn(labels,name,()=>{
                    if(writing||busy){resultCount.Text="请先结束当前编辑或整理";return;}
                    if(hiddenGroups.Contains(sid))return;
                    foldedGroups.Remove(sid);SetFold(false);FocusChat(sid);manager.Close();
                    Dispatcher.BeginInvoke(new Action(()=>{if(groupButtons.ContainsKey(sid))groupButtons[sid].BringIntoView();}));
                });
                jump.IsEnabled=On(entry,"jump");
                Put(row,jump,0);
                if(Field(entry,"button")!=""){
                    var action=Pill(Field(entry,"button"),()=>{if(writing||busy){resultCount.Text="请先结束当前编辑或整理";return;}ChangeGroup(sid,stopped?"resume":"pause");DrawManager();},stopped);
                    Label(action,(stopped?"继续记录":"暂停记录")+" · "+name);actions[sid]=action;Put(row,action,1);
                }
                Button more=null;more=I("M 3,8 h .5 M 7.7,8 h .5 M 12.5,8 h .5","更多操作 · "+name,()=>{var m=MenuFor(sid);m.PlacementTarget=more;m.IsOpen=true;});
                if(On(entry,"menu"))Put(row,more,2);
                results.Children.Add(new Border{Child=row,BorderBrush=B(line),BorderThickness=new Thickness(0,0,0,1)});
            }
        }
        if(Field(display,"empty")!=""){var empty=T(Field(display,"empty"),14,muted);empty.HorizontalAlignment=HorizontalAlignment.Center;empty.Margin=new Thickness(0,40,0,0);results.Children.Add(empty);}
        resultCount.Text=Field(display,"count");
    }


    ContextMenu ManagerOptions(){
        var m=PopupMenu();m.MaxHeight=380;
        if(LiveSettings||test){
            m.Items.Add(ChatOption("快速上手","M2 3 Q5 2 8 4 Q11 2 14 3 V13 Q11 12 8 14 Q5 12 2 13 Z M8 4 V14",false,()=>{if(manager!=null)manager.Close();ShowGuide();}));
            var opt=test?StartupOption(()=>null,x=>{}):StartupOption(ReadRun,ChangeRun);
            var option=ChatOption("开机自启动",opt.IsChecked?"M2 8 L6 12 L14 3":"M3 3 H13 V13 H3 Z",false,()=>{});
            opt.Template=option.Template;opt.Foreground=B(sage);m.Items.Add(opt);
            m.Items.Add(ChatOption("自定义判断规则","M2 4 H14 M2 12 H14 M6 1 V7 M10 9 V15",false,RuleDialog));
        }
        if(LiveSettings||test){
            m.Items.Add(ChatOption("模型设置","M2 5 H14 M2 11 H14 M5 3 V7 M11 9 V13",false,()=>{manager.Close();Configure();}));
            m.Items.Add(ChatOption("接入编程工具…","M5 4 L1 8 L5 12 M11 4 L15 8 L11 12",false,()=>{manager.Close();BridgeWindow();}));

            m.Items.Add(ChatOption("Antigravity 无项目对话…","M2 2 H14 V11 H7 L3 14 V11 H2 Z",false,()=>{manager.Close();FreeGoogle();}));


        }
        return m;
    }
    void CheckGroups(){
        var options=ManagerOptions();options.ApplyTemplate();options.Measure(new Size(310,360));options.Arrange(new Rect(options.DesiredSize));options.UpdateLayout();
        Expect(options.Items.OfType<MenuItem>().Any(v=>v.IsCheckable),"startup option");
        var shot=new System.Windows.Media.Imaging.RenderTargetBitmap((int)Math.Ceiling(options.ActualWidth*2),(int)Math.Ceiling(options.ActualHeight*2),192,192,System.Windows.Media.PixelFormats.Pbgra32);
        shot.Render(options);var sink=new System.Windows.Media.Imaging.PngBitmapEncoder();sink.Frames.Add(System.Windows.Media.Imaging.BitmapFrame.Create(shot));
        using(var fileOut=File.Create(Path.Combine(folder,"options.png")))sink.Save(fileOut);
        var q="example-menu";Local(q,true,"请帮我添加按钮");FocusChat(q);
        var item=ForSession(q).Single();item.original="这是更长的用户原话";
        Begin(item);Expect(editor.Text==item.title,"edit short title");editor.Text="按钮加图标";Commit();
        Expect(item.original=="这是更长的用户原话","keeps original");
        answerTest=false;Remove(item);Expect(!item.removed,"cancel delete");
        ChangeGroup(q,"pause");Expect(!paused.Contains(q),"cancel pause");
        answerTest=true;FocusChat("other-active");var savedPins=pins.ToArray();
        TestMenu(q,false);TestMenu(q,true);
        Expect(!paused.Contains(q)&&recentSession=="other-active"&&pins.SequenceEqual(savedPins),"resume leaves focus and pins");
        ChangeGroup(q,"pause");Expect(paused.Contains(q)&&(string)((MenuItem)menus[q].Items[0]).Header=="继续记录该窗口","pause menu");
        pending.Enqueue(json.Serialize(new{session_id=q,hook_event_name="UserPromptSubmit",prompt="添加一条不应该记录的内容"}));Drain();
        Expect(ForSession(q).Count()==1,"pause skip");
        answerTest=false;ChangeGroup(q,"delete");Expect(ForSession(q).Any(),"cancel group deletion");
        answerTest=true;ChangeGroup(q,"delete");FocusChat(q);
        Expect(!shownGroups.Contains(q)&&paused.Contains(q)&&!ForSession(q).Any(),"hidden paused");
        answerTest=false;Expect(!MenuFor(q).Items.Cast<MenuItem>().Any(i=>(string)i.Header=="删除"),"no duplicate delete");ShowManager();Expect(actions.ContainsKey(q),"paused searchable");Press(actions[q]);manager.Close();
        Expect(!paused.Contains(q)&&!hiddenGroups.Contains(q)&&recentSession=="other-active"&&pins.SequenceEqual(savedPins),"manager resume keeps focus");
        answerTest=true;pending.Enqueue(json.Serialize(new{session_id=q,hook_event_name="UserPromptSubmit",prompt="添加提醒"}));Drain();
        Expect(ForSession(q).Single().title=="添加提醒","resume future only");
    }
}
