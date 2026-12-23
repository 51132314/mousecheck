using System;
using System.Linq;
using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Xml;
using System.Xml.Linq;
using Microsoft.Win32;

partial class Tiny {
    const string RuleFilter="mousecheck 判断规则 (*.xml)|*.xml";
    static string[] RuleDraft(TextBox[] boxes){
        return boxes.Select(b=>b.Text.Replace("\r\n","\n")).ToArray();
    }
    static void ValidateRules(string[] fields){
        if(fields.Length!=4)throw new InvalidDataException("需要四项完整的判断规则。");
        for(int i=0;i<4;i++){
            if(fields[i].Length>(i==3?16000:4000))throw new InvalidDataException("规则超过编辑框的长度限制。");
        }
        if(Phrases(fields[0]).Intersect(Phrases(fields[1]),StringComparer.OrdinalIgnoreCase).Any())
            throw new InvalidDataException("记录和忽略有相同的短语，请保留一处。");
    }
    static void WriteCopy(string path,string[] fields){
        ValidateRules(fields);
        if(fields.Any(s=>Scrub(s)!=s))throw new InvalidDataException("规则中可能含有密钥，请先移除。");
        var root=new XElement("rules",new XAttribute("edition",2),fields.Select(t=>new XElement("entry",t)));
        using(var buffer=new MemoryStream()){
            root.Save(buffer);
            File.WriteAllBytes(path,buffer.ToArray());
        }
    }
    static string[] ReadCopy(string path){
        var settings=new XmlReaderSettings{DtdProcessing=DtdProcessing.Prohibit,XmlResolver=null,MaxCharactersInDocument=160000};
        XElement root;
        using(var input=File.OpenRead(path)){
            if(input.Length>262144)throw new InvalidDataException("所选文件过大，请选择导出的规则文件。");
            using(var reader=XmlReader.Create(input,settings))root=XElement.Load(reader,LoadOptions.PreserveWhitespace);
        }
        if(root.Name!="rules"||(string)root.Attribute("edition")!="2"||root.Attributes().Count()!=1||
            root.Elements().Any(x=>x.Name!="entry"||x.HasElements||x.HasAttributes)||
            root.Nodes().OfType<XText>().Any(x=>!String.IsNullOrWhiteSpace(x.Value)))
            throw new InvalidDataException("请选择由本工具导出的判断规则。");
        var fields=root.Elements().Select(x=>x.Value).ToArray();
        ValidateRules(fields);
        return fields;
    }
    bool ConfirmImport(Window owner,string path,TextBox[] boxes){
        var fields=ReadCopy(path);
        var names=new[]{"记录开头","忽略整条","助手完成开头","智能审核提示词"};
        var draft=RuleDraft(boxes);
        var changes=Enumerable.Range(0,4).Where(i=>fields[i]!=ruleWords[i]||fields[i]!=draft[i])
            .Select(i=>names[i]+(fields[i]==""?"（清空）":"")).ToArray();
        var summary=changes.Length==0?"四项规则均与当前设置相同。":"将替换 "+String.Join("、",changes);
        string note="确认后立即保存，只影响新消息。当前未保存的编辑将被替换，待办和模型连接保持不变。";
        if(!Ask("import",summary,note,owner))return false;
        SaveRules(fields);
        for(int i=0;i<4;i++)boxes[i].Text=fields[i];
        return true;
    }
    void TransferRules(Window owner,TextBox[] boxes,TextBlock msg,bool load){
        try{
            if(load){
                var picker=new OpenFileDialog{Title="导入判断规则",Filter=RuleFilter,Multiselect=false,CheckFileExists=true};
                if(picker.ShowDialog(owner)!=true)return;
                msg.Text=ConfirmImport(owner,picker.FileName,boxes)?"已导入并保存，下一条消息起生效。":"已取消，原有规则和编辑未变。";
            }else{
                var picker=new SaveFileDialog{Title="导出判断规则",Filter=RuleFilter,FileName="mousecheck-判断规则.xml",DefaultExt=".xml",AddExtension=true,OverwritePrompt=true};
                if(picker.ShowDialog(owner)!=true)return;
                if(Path.GetDirectoryName(Path.GetFullPath(picker.FileName)).Equals(Path.GetFullPath(folder).TrimEnd('\\'),StringComparison.OrdinalIgnoreCase)){
                    msg.Text="请导出到文档或桌面等其他文件夹。";return;
                }
                WriteCopy(picker.FileName,RuleDraft(boxes));
                msg.Text="已导出当前四栏。未更改已生效的设置。";
            }
        }catch(InvalidDataException ex){msg.Text=ex.Message;}
        catch(XmlException){msg.Text="无法识别规则文件，原设置未更改。";}
        catch(Exception){msg.Text=load?"无法导入，请检查文件和保存权限。":"导出失败，请检查保存位置。";}
    }
    void CheckTransfer(Window dialog,TextBox[] boxes,Button export,Button import){
        var path=Path.Combine(folder,"transfer-test.xml");
        var previous=ruleWords.ToArray();
        var draft=RuleDraft(boxes);
        var fields=new[]{"安排、调整","讨论","","简短归纳\n保留 < > & 引号"};
        WriteCopy(path,fields);
        Expect(ReadCopy(path).SequenceEqual(fields),"transfer unicode and empty");
        answerTest=false;
        Expect(!ConfirmImport(dialog,path,boxes)&&previous.SequenceEqual(ruleWords)&&draft.SequenceEqual(RuleDraft(boxes)),"import rejected without changes");
        answerTest=true;
        Expect(ConfirmImport(dialog,path,boxes)&&fields.SequenceEqual(RuleDraft(boxes)),"confirmed transfer");
        ruleWords=new[]{"","","",""};LoadRules();
        Expect(fields.SequenceEqual(ruleWords),"rule import reload");
        File.WriteAllText(path,"<rules edition=\"2\"><entry>incomplete</entry></rules>");
        try{ConfirmImport(dialog,path,boxes);throw new Exception("invalid import accepted");}catch(InvalidDataException){}
        Expect(fields.SequenceEqual(ruleWords),"invalid import kept rules");
        WriteCopy(path,previous);
        Expect(ReadCopy(path).SequenceEqual(previous),"default rule roundtrip");
        SaveRules(previous);for(int i=0;i<4;i++)boxes[i].Text=draft[i];
        File.Delete(path);
        CheckCaption(export,82);CheckCaption(import,82);
    }
}
