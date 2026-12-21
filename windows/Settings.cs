using System;
using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Input;
using System.Windows.Automation;
using System.Windows.Media.Imaging;
partial class Tiny {
    ModelProfile profile;
    bool configuring;
    string failure="";
    static string modelFile{get{return Path.Combine(folder,"model.dat");}}
    void LoadModel(){
        if(test||demo||isolated||trial)return;
        if(existingInstall&&!File.Exists(modelFile)){smart=!File.Exists(localFlag);return;}
        try{profile=ModelProfile.Read(modelFile);smart=profile!=null&&profile.Enabled;}
        catch{profile=null;smart=false;failure="请重新设置模型";}
    }
    void SwitchMode(){
        if(demo||isolated||trial||test){Note("离线演示使用普通模式");return;}
        if(busy||writing||configuring){Note("请先结束当前操作");return;}
        if(existingInstall&&profile==null&&!File.Exists(modelFile)){ToggleExisting();return;}
        if(!smart){Configure();return;}
        profile.Enabled=false;
        try{profile.Save(modelFile);}
        catch{profile.Enabled=true;Note("切换失败，请检查存储空间");return;}
        smart=false;context.Clear();Refresh();Note("普通模式 · 仅本机整理");
    }
    void Configure(){
        if(busy||writing||configuring){Note("请先结束当前操作");return;}
        configuring=true;
        try{
            var dlg=new SettingsPanel(profile){Owner=this,WindowStartupLocation=WindowStartupLocation.CenterOwner,Topmost=true};
            if(dlg.ShowDialog()!=true)return;
            profile=dlg.Value;smart=profile!=null&&profile.Enabled;
            context.Clear();failure="";Refresh();Note(smart?"智能 · "+ModelProfile.Names[profile.Kind]:"普通模式 · 仅本机整理");
        }finally{configuring=false;Drain();}
    }
    sealed class SettingsPanel:Window {
        public ModelProfile Value;
        readonly ComboBox provider=new ComboBox();
        readonly TextBox address=new TextBox(),model=new TextBox();
        readonly PasswordBox key=new PasswordBox();
        readonly TextBlock info=T("",12,muted),error=T("",12,"#963D4B"),keyLabel=T("调用密钥  ·  API Key",12,ink);
        readonly StackPanel box=new StackPanel{Margin=new Thickness(23,20,23,19)};
        readonly Button save;
        readonly ModelProfile saved;
        bool keep;
        static void StyleInput(Control c,string title){
            c.Height=34;c.Padding=new Thickness(8,5,8,4);c.FontSize=13;c.Margin=new Thickness(0,4,0,10);
            c.VerticalContentAlignment=VerticalAlignment.Center;c.BorderBrush=B("#D1D8BF");c.Background=B("#FBFBF6");c.Foreground=B(ink);
            AutomationProperties.SetName(c,title);
        }
        static Button ActionButton(string title,Action click,bool primary=false){
            var t=T(title,13,primary?"#FFFFFF":sage);t.HorizontalAlignment=HorizontalAlignment.Center;
            var b=Btn(t,title,click,primary?sage:"#E8EDD5",primary?"#455331":"#D8E0C2");b.Height=35;return b;
        }
        public SettingsPanel(ModelProfile existing){
            saved=existing;
            Title="别漏了 · 模型设置";Width=425;SizeToContent=SizeToContent.Height;ResizeMode=ResizeMode.NoResize;
            MaxHeight=Math.Max(300,SystemParameters.WorkArea.Height-24);Background=Brushes.White;
            FontFamily=new FontFamily("Microsoft YaHei UI");UseLayoutRounding=true;ShowInTaskbar=false;
            Content=new ScrollViewer{Content=box,VerticalScrollBarVisibility=ScrollBarVisibility.Auto};
            var head=G(43,-1);
            Put(head,MouseFace(),0);
            var title=T("模型设置",19,ink);title.FontWeight=FontWeights.SemiBold;Put(head,title,1);
            box.Children.Add(head);
            var intro=T("普通模式只在本机整理。启用智能模式后，下列服务会收到当前消息、同一对话的近期片段和未完成的自动待办。",12,muted);
            intro.TextWrapping=TextWrapping.Wrap;intro.LineHeight=19;intro.Margin=new Thickness(0,9,0,15);box.Children.Add(intro);
            StyleInput(provider,"服务商");provider.ItemsSource=ModelProfile.Names;provider.Padding=new Thickness(6,2,6,2);
            box.Children.Add(T("服务商",12));box.Children.Add(provider);
            StyleInput(model,"模型名称");box.Children.Add(T("模型名称",12));box.Children.Add(model);
            StyleInput(address,"完整对话地址");address.FontSize=12;box.Children.Add(T("完整对话地址",12));box.Children.Add(address);
            StyleInput(key,"调用密钥");box.Children.Add(keyLabel);box.Children.Add(key);
            info.TextWrapping=TextWrapping.Wrap;info.LineHeight=18;info.Margin=new Thickness(0,2,0,0);box.Children.Add(info);
            error.TextWrapping=TextWrapping.Wrap;error.MinHeight=25;box.Children.Add(error);
            var buttons=G(94,-1,74,9,126);
            if(saved!=null)Put(buttons,ActionButton("清除配置",ClearSaved),0);
            var cancel=ActionButton("取消",()=>DialogResult=false);cancel.IsCancel=true;Put(buttons,cancel,2);
            save=ActionButton("保存并启用",SaveSettings,true);Put(buttons,save,4);box.Children.Add(buttons);
            provider.SelectionChanged+=(s,e)=>SelectProvider();
            address.TextChanged+=(s,e)=>{if(keep&&saved!=null&&address.Text!=saved.Endpoint){keep=false;key.Clear();keyLabel.Text="调用密钥  ·  API Key";}};
            provider.SelectedIndex=existing==null?0:existing.Kind;
            // No plaintext key is ever populated from the stored profile.
            if(existing!=null){
                model.Text=existing.Model;address.Text=existing.Endpoint;keep=true;
                if(existing.Kind!=3)keyLabel.Text="调用密钥  ·  留空沿用已保存的密钥";
            }
        }
        void SelectProvider(){
            int k=provider.SelectedIndex;if(k<0)return;
            keep=false;key.Clear();error.Text="";
            keyLabel.Text="调用密钥  ·  API Key";model.Text=ModelProfile.Defaults[k];
            address.IsReadOnly=k<2;address.Text=ModelProfile.Addresses[k];
            key.Visibility=keyLabel.Visibility=k==3?Visibility.Collapsed:Visibility.Visible;
            info.Text=k==3?"本地模式请先启动本机模型服务，填入已下载的模型名称。只连接本机，不发送密钥。请选择离线模型。":
                (k==2?"填写兼容 OpenAI 的完整 HTTPS 地址，以 /chat/completions 结尾。仅使用你信任的服务。":"从服务商的开发者平台获取密钥，调用费用由该账户承担。")+
                " 配置由当前 Windows 账户加密保存在本机。保存时不发测试消息。";
        }
        ModelProfile Collect(){
            var p=new ModelProfile{Kind=provider.SelectedIndex,Model=model.Text.Trim(),Endpoint=address.Text.Trim(),Key=key.Password.Trim(),Enabled=true};
            if(keep&&p.Key==""&&p.Kind==saved.Kind&&p.Endpoint==saved.Endpoint)p.Key=saved.Key;
            p.Validate();return p;
        }
        void SaveSettings(){
            try{var p=Collect();p.Save(modelFile);Value=p;DialogResult=true;}
            catch(ModelError ex){error.Text=ex.Message;}
            catch{error.Text="无法保存，请检查本机存储权限。";}
        }
        void ClearSaved(){
            if(MessageBox.Show(this,"清除已保存的模型和密钥，切回普通模式？待办会保留。","别漏了",MessageBoxButton.YesNo,MessageBoxImage.Question,MessageBoxResult.No)!=MessageBoxResult.Yes)return;
            try{if(existingInstall)File.WriteAllText(localFlag,"local");if(File.Exists(modelFile))File.Delete(modelFile);key.Clear();Value=null;DialogResult=true;}
            catch{error.Text="无法清除，请检查本机存储权限。";}
        }
        public void CheckFields(){
            Expect(Collect().Key==saved.Key,"retain saved key");
            key.Password="temporary";provider.SelectedIndex=2;
            Expect(!keep&&key.Password.Length==0,"no credential reuse");
            provider.SelectedIndex=3;model.Text="local-model";Expect(Collect().Key==""&&key.Visibility==Visibility.Collapsed,"local form");
            provider.SelectedIndex=0;
            Press(save);Expect(error.Text.Length>0,"invalid input");error.Text="";
            ((ScrollViewer)Content).Content=null;
            var preview=new Border{Child=box,Background=Brushes.White};
            preview.Measure(new Size(405,double.PositiveInfinity));preview.Arrange(new Rect(0,0,405,preview.DesiredSize.Height));preview.UpdateLayout();
            var bmp=new RenderTargetBitmap(810,(int)Math.Ceiling(preview.ActualHeight*2),192,192,PixelFormats.Pbgra32);
            bmp.Render(preview);var png=new PngBitmapEncoder();png.Frames.Add(BitmapFrame.Create(bmp));
            using(var f=File.Create(Path.Combine(folder,"settings.png")))png.Save(f);
        }
    }
}
