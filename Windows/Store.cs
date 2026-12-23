using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace TickTape;

record Row(Guid Id,string Text,string Time="",bool Done=false,double Rank=0,bool Removed=false,double Stamp=0,string? SourceKey=null);
record Sheet(string Date,List<Row> Items);
record Draft(string Text,string Time);
record Incoming(string Request,Entry[] Tasks);
record Entry(string Title,string? Time);
sealed class Settings {
    public int Theme {get;set;}
    public int Font {get;set;}
    public bool Pin {get;set;} = true;
    public bool ClickOnly {get;set;}
    public bool Pause {get;set;}
    public int NoticePosition {get;set;} = 8;
    public int NoticeSeconds {get;set;} = 8;
    public double Scale {get;set;} = 1;
    public double? X {get;set;}
    public double? Y {get;set;}
    public int Edge {get;set;}
    public string? Sync {get;set;}
    public Guid Device {get;set;} = Guid.NewGuid();
}
sealed class Store {
    static readonly JsonSerializerOptions Json = new(){PropertyNamingPolicy=JsonNamingPolicy.CamelCase};
    public static string Today => DateTime.Now.ToString("yyyy-MM-dd",System.Globalization.CultureInfo.InvariantCulture);
    // Swift JSONEncoder encodes Date as seconds since 2001-01-01 UTC.
    static double Now => (DateTime.UtcNow-DateTime.UnixEpoch).TotalSeconds-978307200;
    public readonly string Root;
    public readonly Settings Pref;
    public Dictionary<Guid,Draft> Drafts {get;}
    public Guid? Editing;
    record Scratch(Guid? Active,Dictionary<Guid,Draft> Entries);
    Sheet sheet;
    public List<Row> Rows {get;private set;} = [];
    readonly List<List<Row>> past=[],future=[];
    public bool CanUndo => past.Count>0;
    public bool CanRedo => future.Count>0;
    public bool NewDay => sheet.Date!=Today;

    public Store(string root){
        Directory.CreateDirectory(root);
        Root=root;
        Pref=Load<Settings>("settings.json")??new();
        var saved=Load<Scratch>("drafts.json");
        Drafts=saved?.Entries??[];
        Editing=saved?.Active;
        sheet=Load<Sheet>("today.json")??new(Today,[]);
        Roll();
        Refresh();
    }
    T? Load<T>(string name) where T:class {
        var path=Path.Combine(Root,name);
        return File.Exists(path)?JsonSerializer.Deserialize<T>(File.ReadAllBytes(path),Json)??throw new InvalidDataException(name):null;
    }
    static void Write<T>(string path,T model){
        byte[] bytes=JsonSerializer.SerializeToUtf8Bytes(model,Json);
        if(File.Exists(path)&&File.ReadAllBytes(path).AsSpan().SequenceEqual(bytes))return;
        var tmp=path+".tmp";
        File.WriteAllBytes(tmp,bytes);
        File.Move(tmp,path,true);
    }
    void Refresh(){
        Rows=sheet.Items.Where(r=>!r.Removed).OrderBy(r=>r.Rank).ToList();
        foreach(var id in Drafts.Keys.ToArray())
            if(id!=Guid.Empty&&!Rows.Any(r=>r.Id==id))Drafts.Remove(id);
    }
    public void SaveSettings()=>Write(Path.Combine(Root,"settings.json"),Pref);
    public void SaveDrafts()=>Write(Path.Combine(Root,"drafts.json"),new Scratch(Editing,Drafts));
    static Row Deleted(Row row)=>row with{Removed=true,Text="",Time="",Stamp=Now};
    static Sheet Advance(Sheet s)=>new(Today,s.Items.Select(x=>x.Done&&!x.Removed?Deleted(x):x).ToList());
    public void Roll(){
        if(string.CompareOrdinal(sheet.Date,Today)>=0)return;
        if(!DateOnly.TryParseExact(sheet.Date,"yyyy-MM-dd",out _))throw new InvalidDataException("Date");
        Write(Path.Combine(Root,sheet.Date+".json"),sheet);
        Replace(Advance(sheet));past.Clear();future.Clear();
    }
    void Replace(Sheet next){
        Write(Path.Combine(Root,"today.json"),next);
        sheet=next;Refresh();
    }
    public void Change(IEnumerable<Row> source,bool history=true){
        var before=Rows;
        var target=source.ToList();
        if(before.SequenceEqual(target))return;
        var all=sheet.Items.ToDictionary(r=>r.Id);
        var keep=target.Select(x=>x.Id).ToHashSet();
        foreach(var r in before)if(!keep.Contains(r.Id))all[r.Id]=Deleted(r);
        for(int i=0;i<target.Count;i++){
            var r=target[i] with{Rank=i,Removed=false};
            if(!all.TryGetValue(r.Id,out var old)||old!=r)all[r.Id]=r with{Stamp=Now};
        }
        Replace(new(sheet.Date,all.Values.ToList()));
        if(history){
            past.Add(before);if(past.Count>30)past.RemoveAt(0);
            future.Clear();
        }
    }
    public void History(bool redo){
        var (take,give)=redo?(future,past):(past,future);
        if(take.Count==0)return;
        var before=Rows;
        Change(take[^1],false);give.Add(before);take.RemoveAt(take.Count-1);
    }
    public static string? Clock(string raw){
        var s=raw.Normalize(NormalizationForm.FormKC).Trim();
        if(s=="")return "";
        var m=Regex.Match(s,@"^([0-9]{1,2}):?([0-9]{2})$");
        if(!m.Success)return null;
        var h=int.Parse(m.Groups[1].Value);var min=int.Parse(m.Groups[2].Value);
        return h<24&&min<60?$"{h:00}:{min:00}":null;
    }
    public string Import(string json,out List<Row> added){
        added=[];
        if(Pref.Pause)return "PAUSED";
        if(Encoding.UTF8.GetByteCount(json)>32768)return "INVALID";
        Incoming? batch;
        try {batch=JsonSerializer.Deserialize<Incoming>(json,Json);}catch(JsonException){return "INVALID";}
        if(batch?.Tasks is not {Length:>=1 and <=20}||!Regex.IsMatch(batch.Request??"",@"\A[-a-zA-Z0-9_]{1,80}\z"))return "INVALID";
        var key=Today+"-"+batch.Request;
        var parsed=new List<Row>();
        foreach(var item in batch.Tasks){
            if(item==null||string.IsNullOrWhiteSpace(item.Title)||item.Title.Length>180||item.Title.Any(char.IsControl))return "INVALID";
            var time=Clock(item.Time??"");
            if(time==null)return "INVALID";
            parsed.Add(new(Guid.NewGuid(),item.Title.Trim(),time,SourceKey:key));
        }
        Roll();
        if(sheet.Items.Any(x=>x.SourceKey==key))return "DUPLICATE";
        Change(Rows.Concat(parsed));added=parsed;
        return "ADDED "+added.Count;
    }
    public bool Sync(){
        Roll();
        if(string.IsNullOrEmpty(Pref.Sync))return false;
        if(!Directory.Exists(Pref.Sync))throw new IOException("同步目录当前不可用");
        var folder=Directory.CreateDirectory(Path.Combine(Pref.Sync,"TickTape-Sync")).FullName;
        var all=sheet.Items.ToDictionary(r=>r.Id);
        foreach(var path in Directory.EnumerateFiles(folder,"tasks-*.json")){
            var other=JsonSerializer.Deserialize<Sheet>(File.ReadAllBytes(path),Json)??throw new InvalidDataException(path);
            if(string.CompareOrdinal(other.Date,Today)>0)continue;
            if(other.Date!=Today)other=Advance(other);
            foreach(var row in other.Items)
                if(!all.TryGetValue(row.Id,out var old)||row.Stamp>old.Stamp)all[row.Id]=row;
        }
        var before=Rows;
        Replace(new(Today,all.Values.ToList()));
        bool changed=!before.SequenceEqual(Rows);
        if(changed){past.Clear();future.Clear();}
        Write(Path.Combine(folder,"tasks-"+Pref.Device+".json"),sheet);
        return changed;
    }
}
