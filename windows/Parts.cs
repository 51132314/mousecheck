using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.RegularExpressions;
partial class Tiny {
    const string Act=@"(?:在[^，。；\n]{1,25}?(?:新建|建个|创建|保存|写入|添加|放置|生成)|新建|创建|建一个|写入|写上|写个|写一|写到|输入|填入|插入|改名|重命名|移动|缩短|扩大|精简|保留|复制|粘贴|删除|删掉|移除|保存|导出|导入|增加|添加|加上|修改|改成|换成|取消|打开|关闭|读取|检查|测试|验证|修复|调整|整理|记录|查找|发送|生成|下载|上传|安装|更新|实现|支持|显示|隐藏|设置|补充|补上|给我|帮我|把|将|运行|执行|打印|输出|绘制|做一个|create\b|add\b|write\b|save\b|delete\b|test\b|check\b|export\b)";
    static readonly Regex Numbered=new Regex(@"(?:^|[\s:：,，;；。])(?:[（(][0-9一二三四五六七八九十]{1,2}[）)]|[0-9一二三四五六七八九十]{1,2}[.．、)）](?!\d))\s*",RegexOptions.Multiline);
    static readonly Regex StartsAction=new Regex(@"^(?:请你|请|麻烦|先|再|还要|同时|然后|最后|并且)*"+Act,RegexOptions.IgnoreCase);
    // null: ordinary sentence. Empty array: a list that should not become tasks.
    static readonly Regex ListMark=new Regex(@"(?<![0-9.．])(?:[（(](?<n>[0-9]{1,2}|[一二三四五六七八九十]{1,2})[）)]|(?<n>[0-9]{1,2}|[一二三四五六七八九十]{1,2})[.．、)）](?![0-9]))");
    static int Ordinal(string s){
        int n;if(int.TryParse(s,out n))return n;
        const string digits="零一二三四五六七八九十";
        if(s.Length==1)return digits.IndexOf(s);
        if(s[0]=='十')return 10+digits.IndexOf(s[1]);
        return s[1]=='十'?10*digits.IndexOf(s[0]):-1;
    }
    static string[] NumberList(string input){
        if(input.Length>48000||input.Contains("```"))return null;
        var mask=Regex.Replace(input,@"“[^”\n]*”|「[^」\n]*」|""[^""\n]*""|‘[^’\n]*’|\x60[^\x60\n]*\x60",m=>new string('_',m.Length));
        var marks=ListMark.Matches(mask);
        if(marks.Count<2)return null;
        var first=marks[0];string prefix=mask.Substring(0,first.Index).Trim();
        if(first.Index>0&&!Regex.IsMatch(mask.Substring(first.Index-1,1),@"[\s:：,，;；。]")&&!Regex.IsMatch(prefix,@"(?:要求|任务|待办|如下|几点|件事|修改|改动)$"))return null;
        if(marks.Count>60||prefix.Length>100||Regex.IsMatch(prefix,@"举例|示例|比如|例如|格式|原文|原样|照抄|引用|选项|选择|哪个好|比较|区别|正文|文案|候选|如下内容|以下内容|只回复|只输出|请问|假如|如果|为什么|怎么|是否|不要|先别|不用|取消|仅讨论|已有|已完成|[？?]")||Regex.IsMatch(input,@"(?:选哪个|哪个好|二选一|三选一|哪一种|哪个更|会记吗|标出来的)"))return new string[0];
        var parts=new List<string>();
        int previous=-1;
        for(int i=0;i<marks.Count;i++){
            var m=marks[i];int num=Ordinal(m.Groups["n"].Value);
            if(previous>=0&&num!=previous+1)return null;
            previous=num;
            int start=m.Index+m.Length,end=i+1<marks.Count?marks[i+1].Index:input.Length;
            var piece=input.Substring(start,end-start).Trim(' ','\t','\r','\n','，',',','。','；',';','、');
            if(piece.Length==0||piece.Length>300||piece.Contains("://"))return new string[0];
            if(Regex.IsMatch(piece,@"[？?]$|^(?:怎么|为什么|是否|可以吗|仅供参考|先别|不用做|不要执行|不用执行|已完成|已取消|取消任务|忽略这条)|(?:吗|怎么办|是什么|不做了|不用做了)$"))continue;
            parts.Add(piece);
        }
        return parts.ToArray();
    }


    static string[] Parts(string input){
        if(input.Length>48000||input.Contains("```"))return new string[0];
        string masked=Regex.Replace(input,@"“[^”\n]*”|「[^」\n]*」|""[^""\n]*""|‘[^’\n]*’|\x60[^\x60\n]*\x60",m=>new string('_',m.Length));
        var markers=Numbered.Matches(masked);
        bool list=markers.Count>=2;
        if(list){
            var prefix=masked.Substring(0,markers[0].Index).TrimEnd('：',':',' ');
            if(Regex.IsMatch(prefix,@"(?:举例|示例|比如|例如|格式|原文|只回复|只输出|以下内容|照抄|不要执行|引用|原样|正文|文案)"))return new string[0];
        }
        var cuts=new List<Tuple<int,int>>();
        if(list)foreach(Match m in markers)cuts.Add(Tuple.Create(m.Index,m.Length));
        var join=@"[\r\n；;。]+|(?:[，,、]\s*|\s+|(?:然后再|再帮我|然后|最后|并且|并将|顺便|接着|同时|再|并|以及|还有|另外|和)\s*|\s+and\s+)(?=(?:再|先|然后|接着|最后|并且|还要|同时)*"+Act+")";
        foreach(Match m in Regex.Matches(masked,join,RegexOptions.IgnoreCase))cuts.Add(Tuple.Create(m.Index,m.Length));
        var result=new List<string>();int pos=0;
        foreach(var c in cuts.OrderBy(x=>x.Item1).ThenByDescending(x=>x.Item2).Concat(new[]{Tuple.Create(input.Length,0)})){
            if(c.Item1<pos)continue;
            string part=input.Substring(pos,c.Item1-pos).Trim(' ','，',',','、','\t','：',':');
            pos=c.Item1+c.Item2;
            if(list&&c.Item1<=markers[0].Index)continue;
            part=Regex.Replace(part,@"^(?:先|再|然后|最后|接着|并且|同时)(?="+Act+")","");
            part=Regex.Replace(part,@"^(?:请|麻烦)?(?:帮我)?(?:完成以下任务|做两件事|测试功能|要求|任务)[:：]\s*","");
            if(part.Length>=2)result.Add(part);
            if(result.Count>60)return new string[0];
        }
        return result.ToArray();
    }
    static string[] Independent(string text){
        var numbered=NumberList(text);if(numbered!=null)return numbered;
        if(Regex.IsMatch(text,@"^(?:怎么|怎样|如何|为什么|是否|比如|例如|假如|如果|不要|不需要|不用|请问|能否解释|仅讨论|先别)|(?:^举例|^示例|只回复|只输出|原样|不要执行|照抄)"))return new string[0];
        var ui=UiParts(text);if(ui.Length>0)return ui;
        var a=Parts(text);
        return a.Length>=2&&a.All(p=>p.Length<300&&StartsAction.IsMatch(p)&&!Regex.IsMatch(p,@"(?:不需要|不用|不要|^取消|[?？]$|://)"))?a:new string[0];
    }
    void CheckParts(){
        string[] sample={"标题居中","按钮变小","背景换成绿色"};
        var inputs=new[]{"1. 标题居中 2. 按钮变小 3. 背景换成绿色","1.标题居中2.按钮变小3.背景换成绿色","1. 标题居中\n2. 按钮变小\n3. 背景换成绿色","要求：一、标题居中 二、按钮变小 三、背景换成绿色","（1）标题居中（2）按钮变小（3）背景换成绿色"};
        int number=0;
        foreach(var raw in inputs){
            string group="list"+(++number);Local(group,true,raw);
            Expect(ForSession(group).Select(x=>x.title).SequenceEqual(sample),"numbered fragment "+number);
            Local(group,false,"已完成：按钮变小");
            Expect(ForSession(group).Single(x=>x.done).title=="按钮变小","individual check");
            items.RemoveAll(x=>x.session==group);
        }
        Expect(Independent("1. 添加搜索框 2. 标题居中 3. 删除按钮").Length==3,"mixed actions");
        Expect(Independent("1. 搜索框 2. 标题 3. 按钮").Length==3,"noun list");
        Expect(Independent("1. 更新到 1.2.3 版本 2. 字号 12.5").Length==2,"decimal values");
        foreach(var raw in new[]{"1. 2. 3. 标出来的会记吗","请原样写入：1. 新建文档 2. 修改内容","选项：1. 蓝色 2. 红色","1. 哪个好？ 2. 会记录吗？","版本 1.2.3 和 2.0.1"}){
            Local("skip-list",true,raw);Expect(!ForSession("skip-list").Any(),"skip example or question");
        }
        Local("mixed-list",true,"1. 标题居中 2. 为什么？");Expect(ForSession("mixed-list").Single().title=="标题居中","one task and one question");
        items.RemoveAll(x=>x.session=="mixed-list");


        string[] examples={"测试功能：1. 在桌面新建一个文件 2. 写上示例值","1、创建文件夹\n2、导出图片","先新建文档再写入内容","创建文件，写入标题","新建文档并写上日期","新建文档 写入标题","打开窗口并检查布局"};
        int i=0;
        foreach(var example in examples){
            string sid="parts"+(++i);Local(sid,true,example);
            Expect(ForSession(sid).Count()==2,"split "+i+" count "+ForSession(sid).Count());
            var first=ForSession(sid).First();
            Local(sid,false,"已完成："+first.title);
            Expect(first.done&&!ForSession(sid).Last().done,"partial check");
            string alt=sid+"-merged";
            Changes(alt,true,example,json.Serialize(new{changes=new[]{new{action="add",quote=example,title="合并项"}}}));
            Expect(ForSession(alt).Count()==2,"reject merge");
        }
        Expect(Independent("请原样写入：1. 新建文件 2. 删除文件").Length==0,"quoted");
        Expect(Independent("更新到 1.2.3 版本").Length==0,"version number");
        Expect(Independent("新建文档并命名为报告").Length==0,"constraint");
    }
}
