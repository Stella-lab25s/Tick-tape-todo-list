using System;
using System.IO;
using System.Linq;
using TickTape;
static void Check(bool ok){if(!ok)throw new Exception("Regression");}
var root=Directory.CreateTempSubdirectory("TickTape-").FullName;
try{
    var a=new Store(Path.Combine(root,"a"));
    Check(Store.Clock("１９００")=="19:00"&&Store.Clock("930")=="09:30"&&Store.Clock("2400")==null);
    a.Editing=Guid.Empty;a.Drafts[Guid.Empty]=new("草稿","19:");a.SaveDrafts();
    const string batch="""{"request":"demo","tasks":[{"title":"设计","time":"09:00"},{"title":"Review"}]}""";
    Check(a.Import(batch,out var rows)=="ADDED 2"&&rows.Count==2);
    Check(a.Import(batch,out _)=="DUPLICATE");
    Check(a.Import("""{"request":"bad","tasks":[{"title":"a"},{"title":"b","time":"25:00"}]}""",out _)=="INVALID"&&a.Rows.Count==2);
    var again=new Store(a.Root);
    Check(again.Rows.Count==2&&again.Drafts[Guid.Empty].Time=="19:"&&again.Editing==Guid.Empty);
    a.Change(a.Rows.Skip(1));a.History(false);Check(a.Rows.Count==2);
    a.History(true);Check(a.Rows.Count==1);
    a.History(false);a.Change(a.Rows.AsEnumerable().Reverse());Check(!a.CanRedo);
    var b=new Store(Path.Combine(root,"b"));
    a.Pref.Sync=b.Pref.Sync=root;a.Sync();b.Sync();
    Check(a.Rows.SequenceEqual(b.Rows));
    b.Change(b.Rows.Take(1));b.Sync();a.Sync();Check(a.Rows.Count==1);
    a.Pref.Pause=true;Check(a.Import(batch,out _)=="PAUSED");
    Console.WriteLine("PASS clock, drafts, atomic import, deduplication, history, sync, pause");
}finally{Directory.Delete(root,true);}
