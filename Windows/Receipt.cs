using System.Diagnostics;
using System.Windows.Controls.Primitives;
using System.Windows.Interop;

namespace TickTape;

partial class Receipt {
    readonly Store db;
    Settings P=>db.Pref;
    readonly bool smoke;
    bool folded,dark,sliding,menuOpen,unread,moving;
    Canvas page=null!;
    ScrollViewer scroll=null!;
    StackPanel list=null!;
    Canvas add=null!;
    DispatcherTimer? hover,saveTimer,footTimer;
    Forms.NotifyIcon? tray;
    int edge=>P.Edge;
    double offset;
    double scale=1;
    readonly DispatcherTimer maintenance=new(){Interval=TimeSpan.FromMinutes(1)};
    static Rect Work(Window host){
        var source=PresentationSource.FromVisual(host);
        if(source?.CompositionTarget==null)return SystemParameters.WorkArea;
        var r=Forms.Screen.FromHandle(new WindowInteropHelper(host).Handle).WorkingArea;
        var m=source.CompositionTarget.TransformFromDevice;
        return new(r.Left*m.M11,r.Top*m.M22,r.Width*m.M11,r.Height*m.M22);
    }
    public Receipt(Store store,bool test){
        db=store;smoke=test;
        Title="Tick Tape";WindowStyle=WindowStyle.None;AllowsTransparency=true;Background=Brushes.Transparent;
        ShowInTaskbar=false;ResizeMode=ResizeMode.NoResize;Topmost=P.Pin;
        Width=348;Height=530;WindowStartupLocation=WindowStartupLocation.Manual;
        Left=P.X??(SystemParameters.WorkArea.Width-Width)/2;Top=P.Y??90;
        UseLayoutRounding=true;
        SourceInitialized+=(_,_)=>{
            if(!smoke){
                tray=new Forms.NotifyIcon{Icon=new System.Drawing.Icon(Path.Combine(Assets,"TickTape.ico")),Text=Title,Visible=true};
                tray.MouseClick+=(_,e)=>Dispatcher.InvokeAsync(()=>{if(e.Button==Forms.MouseButtons.Right)Menu();else{Expand();Activate();}});
            }
            folded=edge!=0&&!db.Editing.HasValue;
            Build();
        };
        Loaded+=(_,_)=>{
            if(db.Editing is Guid id&&db.Drafts.ContainsKey(id))Edit(id);
            if(smoke)Dispatcher.InvokeAsync(Smoke);
            else {db.SaveSettings();Maintain();maintenance.Tick+=(_,_)=>Maintain();maintenance.Start();}
        };
        Closing+=(_,e)=>{
            try{SaveDraft();Remember();}catch(Exception error){Warn(error);e.Cancel=true;}
        };
        Closed+=(_,_)=>{maintenance.Stop();tray?.Dispose();note?.Close();};
        MouseRightButtonUp+=(_,_)=>Menu();
        MouseEnter+=(_,_)=>{
            hover?.Stop();
            if(folded&&!P.ClickOnly)hover=Once(350,()=>{if(IsMouseOver)Expand();});
        };
        MouseLeave+=(_,_)=>AutoHide();
        PreviewKeyDown+=Keys;
    }
    void Warn(Exception e)=>MessageBox.Show(this,e.Message,"Tick Tape",MessageBoxButton.OK,MessageBoxImage.Warning);
    void Remember(){P.X=Left;P.Y=Top;db.SaveSettings();}
    void Maintain(){
        if(editing!=null||sliding||moving||menuOpen)return;
        try{
            var changed=db.NewDay;
            if(db.Sync()||changed){ResetHint();Build();}
        }catch(Exception e){if(tray!=null)tray.Text="Tick Tape · 同步暂停";System.Diagnostics.Debug.WriteLine(e);}
    }
    void Mount(Canvas child,double factor,double margin){
        double center=Left+Width/2,middle=Top+Height/2;
        var work=Work(this);
        Width=Math.Ceiling(child.Width*factor+2*margin);
        Height=Math.Ceiling(child.Height*factor+2*margin);
        var host=new Canvas{ClipToBounds=true};
        child.RenderTransform=new ScaleTransform(factor,factor);
        At(host,child,margin,margin);Content=host;
        double x=edge switch{-1=>work.Left,1=>work.Right-Width,2=>center-Width/2,_=>Left};
        double y=edge switch{2=>work.Top,0=>Top,_=>middle-Height/2};
        Left=Math.Clamp(x,work.Left,Math.Max(work.Left,work.Right-Width));
        Top=Math.Clamp(y,work.Top,Math.Max(work.Top,work.Bottom-Height));
    }
    void Build(Guid? animate=null){
        if(scroll!=null)offset=scroll.VerticalOffset;
        dark=Dark;
        ink=Paint(dark?"#FAEED7":"#352E2A");accent=Paint(dark?"#FF946D":"#BE4627");
        if(folded){DrawTab();return;}
        var work=Work(this);
        scale=Math.Min(P.Scale,(work.Height-36)/500);
        double height=Math.Min((work.Height-36)/scale,Math.Max(500,407+db.Rows.Sum(RowHeight)));
        page=Paper(300,height,true);
        Mount(page,scale,18);
        PrintHeading();
        page.MouseLeftButtonDown+=Drag;
        list=new StackPanel{Width=276};
        scroll=At(page,new ScrollViewer{Content=list,Width=276,Height=height-404,VerticalScrollBarVisibility=ScrollBarVisibility.Hidden,
            HorizontalScrollBarVisibility=ScrollBarVisibility.Disabled,CanContentScroll=false,Background=Brushes.Transparent},12,145);
        scroll.PreviewMouseWheel+=Wheel;
        scroll.ScrollChanged+=(_,_)=>Follow();
        add=At(page,new Canvas{Width=260,Height=38,Cursor=Cursors.Hand,Background=Brushes.Transparent},20,height-246);
        Label(add,"+",15,6,18,19);Label(add,db.Drafts.ContainsKey(Guid.Empty)?"继续草稿":"添加待办",40,8,160,15,Body);
        add.MouseLeftButtonDown+=(_,e)=>{e.Handled=true;Edit(Guid.Empty);};
        PrintFooter();
        foreach(int sign in new[]{-1,1}){
            for(int j=0;j<3;j++)Bar(page,sign<0?10:284,height-34+j*4,6,1.4,ink,.45);
            var grip=At(page,new Thumb{Width=34,Height=34,Opacity=0,Cursor=sign<0?Cursors.SizeNESW:Cursors.SizeNWSE},sign<0?0:266,height-35);
            grip.DragStarted+=(_,_)=>moving=true;
            grip.DragDelta+=(_,e)=>{
                double delta=Math.Abs(e.HorizontalChange)>Math.Abs(e.VerticalChange)?e.HorizontalChange*sign:e.VerticalChange*.55;
                var old=scale;scale=Math.Clamp(scale+delta/300,.8,1.73);
                page.RenderTransform=new ScaleTransform(scale,scale);
                if(sign<0)Left-=300*(scale-old);
                Width=300*scale+36;Height=height*scale+36;
            };
            grip.DragCompleted+=(_,_)=>{moving=false;P.Scale=scale;Rebuild();Remember();};
        }
        RenderRows(animate);scroll.ScrollToVerticalOffset(offset);
    }
    void Rebuild(){
        var id=editing;SaveDraft();editing=null;editor=null;Build();
        if(id.HasValue&&!folded)Edit(id.Value);
    }
    void Drag(object sender,MouseButtonEventArgs e){
        if(e.GetPosition(page).Y>=138||sliding)return;
        var source=Work(this);
        moving=true;
        try{DragMove();}finally{moving=false;}
        var r=Work(this);
        P.Edge=source!=r?0:Top<=r.Top+15?2:Left<=r.Left+15?-1:Left+Width>=r.Right-15?1:0;
        if(source!=r)Rebuild();
        Remember();
        if(edge!=0&&editing==null)Collapse();
    }
    void AutoHide(){
        hover?.Stop();
        if(!folded&&edge!=0)hover=Once(800,()=>{
            if(!IsMouseOver&&!moving&&!menuOpen&&editing==null&&note?.IsMouseOver!=true)Collapse();
        });
    }
    void Slide(bool closing){
        sliding=true;
        bool top=edge==2;
        double travel=top?Height-52:edge*(Width-52);
        var host=(Canvas)Content;
        // Translate the paper independently so the short ticket can overlap it.
        var surface=(Canvas)host.Children[0];
        var t=new TranslateTransform();
        var transforms=new TransformGroup();
        transforms.Children.Add(new ScaleTransform(scale,scale));transforms.Children.Add(t);
        surface.RenderTransform=transforms;
        int ms=(int)((closing?320:450)*Math.Abs(travel)/(Width-52));
        Canvas? tab=null;
        if(top&&SystemParameters.ClientAreaAnimation){
            tab=At(host,MakeTab(),(Width-240)/2,0);
            int span=Math.Min(220,ms/3);
            var a=new DoubleAnimation(closing?0:1,closing?1:0,TimeSpan.FromMilliseconds(span)){
                BeginTime=TimeSpan.FromMilliseconds(closing?ms-span:0),
                EasingFunction=new SineEase{EasingMode=EasingMode.EaseInOut}};
            tab.Opacity=closing?0:1;tab.BeginAnimation(OpacityProperty,a);
            var fade=a.Clone();fade.From=a.To;fade.To=a.From;
            surface.BeginAnimation(OpacityProperty,fade);
        }
        Ease(t,top?TranslateTransform.YProperty:TranslateTransform.XProperty,closing?0:top?-travel:travel,
            closing?(top?-travel:travel):0,ms,()=>{
            sliding=false;
            if(tab!=null)host.Children.Remove(tab);
            surface.BeginAnimation(OpacityProperty,null);
            if(closing&&editing==null){
                folded=true;Build();if(!top)Appear((Canvas)Content,150);Remember();
            }else AutoHide();
        });
    }
    void Collapse(){if(edge!=0&&!folded&&!sliding&&editing==null)Slide(true);}
    void Expand(){
        hover?.Stop();
        if(!folded)return;
        folded=false;unread=false;Build();Slide(false);
    }
    void Keys(object sender,KeyEventArgs e){
        if(Keyboard.Modifiers==ModifierKeys.Control){
            if(e.Key==Key.Q){Close();e.Handled=true;}
            if(e.Key==Key.N){Expand();Edit(Guid.Empty);e.Handled=true;}
            if(editing==null&&(e.Key==Key.Z||e.Key==Key.Y)){History(e.Key==Key.Y);e.Handled=true;}
        }
    }
    void Menu(){
        if(moving||sliding)return;
        var menu=new ContextMenu{Placement=PlacementMode.MousePoint};
        void Item(string text,Action run,bool? selected=null,ItemsControl? parent=null){
            var item=new MenuItem{Header=text,IsCheckable=selected.HasValue,IsChecked=selected==true};
            item.Click+=(_,_)=>{try{run();}catch(Exception error){Warn(error);}};
            (parent??menu).Items.Add(item);
        }
        MenuItem Sub(string text){var m=new MenuItem{Header=text};menu.Items.Add(m);return m;}
        Item("新增待办    Ctrl+N",()=>{Expand();Edit(Guid.Empty);});
        if(editing==null&&db.CanUndo)Item("撤销上一步    Ctrl+Z",()=>History(false));
        if(editing==null&&db.CanRedo)Item("重做上一步    Ctrl+Y",()=>History(true));
        menu.Items.Add(new Separator());
        string[] themes=["跟随系统","热敏白","碳墨黑"];
        foreach(int i in Enumerable.Range(0,3))Item(themes[i],()=>{P.Theme=i;Rebuild();},P.Theme==i);
        var fonts=Sub("待办字体");
        string[] pairs=["宋体 · Georgia","微软雅黑 · Segoe UI","宋体 · Courier New","宋体 · Consolas"];
        foreach(int i in Enumerable.Range(0,4))Item(pairs[i],()=>{P.Font=i;Rebuild();},P.Font==i,fonts);
        Item("始终置顶",()=>Topmost=P.Pin=!P.Pin,P.Pin);
        Item("贴边后仅点击展开",()=>P.ClickOnly=!P.ClickOnly,P.ClickOnly);
        var sizes=Sub("小票尺寸");
        foreach(var (name,factor) in new[]{("紧凑",.83),("标准",1.0),("宽松",1.3)})
            Item(name,()=>{P.Scale=factor;Rebuild();Remember();},Math.Abs(P.Scale-factor)<.005,sizes);
        Item("恢复默认尺寸",()=>{P.Scale=1;Rebuild();});
        Item("移回桌面中央",()=>{P.Edge=0;folded=false;Rebuild();var r=Work(this);Left=r.Left+(r.Width-Width)/2;Top=r.Top+(r.Height-Height)/2;});
        var tips=Sub("通知纸签");
        string[] positions=["左上","上","右上","左","中央","右","左下","下","右下","跟随小票"];
        foreach(int i in Enumerable.Range(0,10))Item(i==9?positions[i]:"屏幕"+positions[i],()=>P.NoticePosition=i,P.NoticePosition==i,tips);
        foreach(int sec in new[]{5,8,15,0})Item(sec==0?"手动关闭":$"{sec} 秒",()=>P.NoticeSeconds=sec,P.NoticeSeconds==sec,tips);
        Item("预览通知纸签",()=>Notify([new(Guid.NewGuid(),"整理灵感板","09:30"),new(Guid.NewGuid(),"完成设计稿")],true),null,tips);
        Item("允许本机 Skill 新增待办",()=>P.Pause=!P.Pause,!P.Pause);
        Item("打开本地数据与归档",()=>Process.Start(new ProcessStartInfo(db.Root){UseShellExecute=true}));
        Item("选择云同步文件夹…",()=>{
            var picker=new Microsoft.Win32.OpenFolderDialog{Title="选择私人同步目录（明文 JSON）"};
            if(picker.ShowDialog(this)==true){P.Sync=picker.FolderName;db.SaveSettings();Dispatcher.InvokeAsync(Maintain);}
        });
        if(P.Sync!=null)Item("停止同步",()=>P.Sync=null);
        Item("退出 Tick Tape    Ctrl+Q",Close);
        menuOpen=true;menu.Closed+=(_,_)=>{menuOpen=false;Remember();AutoHide();};
        menu.IsOpen=true;
    }
}
