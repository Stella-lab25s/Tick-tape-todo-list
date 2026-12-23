namespace TickTape;

partial class Receipt {
    Window? note;
    DispatcherTimer? expiry;
    readonly Queue<List<Row>> pending=[];
    bool expanded;
    public string Receive(string json){
        try{
            if(editing!=null&&db.NewDay)return "BUSY";
            var reply=db.Import(json,out var added);
            if(added.Count==0)return reply;
            ResetHint();
            if(editing!=null){
                // The live text boxes are siblings of the list. Keep focus and selection.
                double y=scroll.VerticalOffset;
                RenderRows();Stats();scroll.ScrollToVerticalOffset(y);Changed();
            }else{
                unread=folded;
                if(!sliding){Build();if(!folded)scroll.ScrollToEnd();}
            }
            Notify(added);
            return reply;
        }catch(Exception e){System.Diagnostics.Debug.WriteLine(e);return "ERROR";}
    }
    void Dismiss(){
        expiry?.Stop();expanded=false;note?.Close();note=null;
        if(pending.TryDequeue(out var next))Notify(next);
        AutoHide();
    }
    void ScheduleDismiss(){
        expiry?.Stop();
        if(!expanded&&P.NoticeSeconds>0)expiry=Once(1000*P.NoticeSeconds,Dismiss);
    }
    void Notify(List<Row> batch,bool preview=false){
        if(preview&&note!=null)return;
        bool returned=false;
        if(expanded){pending.Enqueue(batch);return;}
        expiry?.Stop();note?.Close();
        var area=Work(this);
        var window=new Window{Width=286,Height=126,WindowStyle=WindowStyle.None,AllowsTransparency=true,
            Background=Brushes.Transparent,Topmost=true,ShowActivated=false,ShowInTaskbar=false,ResizeMode=ResizeMode.NoResize};
        note=window;
        void Position(){
            var n=P.NoticePosition;
            double x=area.Left+18+(area.Width-window.Width-36)*(n%3)/2;
            double y=area.Top+18+(area.Height-window.Height-36)*(n/3)/2;
            if(n==9){
                x=Left+(Width-window.Width)/2;
                y=Top+Height+window.Height<=area.Bottom?Top+Height:Top-window.Height;
                if(y<area.Top){x=Left+Width+window.Width<area.Right?Left+Width:Left-window.Width;y=Top;}
            }
            window.Left=Math.Clamp(x,area.Left,Math.Max(area.Left,area.Right-window.Width));
            window.Top=Math.Clamp(y,area.Top,Math.Max(area.Top,area.Bottom-window.Height));
        }
        void Locate(Row r){
            Dismiss();Expand();Reveal(r.Id);
        }
        void Render(){
            window.Height=expanded?Math.Min(area.Height*.66,115+batch.Count*68):126;
            Position();
            var c=Paper(270,window.Height-16);
            c.Margin=new Thickness(8);window.Content=c;
            Label(c,"✦",14,10,18,16,Body,TextAlignment.Left,accent);
            Label(c,"ChatGPT · Dot",36,12,150,13).FontWeight=FontWeights.Bold;
            Label(c,DateTime.Now.ToString("HH:mm"),194,12,58,13,null,TextAlignment.Right);
            for(int x=16;x<250;x+=9)Bar(c,x,36,5,1,ink,.7);
            Label(c,$"已添加 {batch.Count} 项待办",16,44,162,14,Body);
            var close=Label(c,expanded?"收起":"关闭",204,45,48,12,Body,TextAlignment.Right,accent);close.Cursor=Cursors.Hand;
            close.MouseLeftButtonDown+=(_,e)=>{e.Handled=true;if(expanded){expanded=false;returned=preview;Render();ScheduleDismiss();}else Dismiss();};
            if(!expanded){
                Label(c,batch[0].Text,16,72,164,14,Body);
                Label(c,returned?"点击关闭":batch.Count>1?"查看全部 ›":batch[0].Time,181,72,71,13,Body,TextAlignment.Right);
                c.Cursor=Cursors.Hand;
                c.MouseLeftButtonDown+=(_,_)=>{
                    if(preview){
                        var x=window.Left;var y=window.Top;
                        expiry?.Stop();window.DragMove();
                        if(Math.Abs(window.Left-x)+Math.Abs(window.Top-y)>4){
                            double Distance(int pos){
                                double dx=window.Left-area.Left-18-(area.Width-window.Width-36)*(pos%3)/2;
                                double dy=window.Top-area.Top-18-(area.Height-window.Height-36)*(pos/3)/2;
                                return dx*dx+dy*dy;
                            }
                            P.NoticePosition=Enumerable.Range(0,9).MinBy(Distance);
                            Position();Changed();ScheduleDismiss();return;
                        }
                        if(returned){Dismiss();return;}
                    }
                    if(batch.Count==1)Locate(batch[0]);
                    else {expanded=true;expiry?.Stop();Render();}
                };
            }else{
                if(preview)c.MouseLeftButtonDown+=(_,_)=>{expanded=false;returned=true;Render();ScheduleDismiss();};
                var contents=new StackPanel();
                At(c,new ScrollViewer{Content=contents,Height=c.Height-82,Width=246,VerticalScrollBarVisibility=ScrollBarVisibility.Auto},14,70);
                foreach(var row in batch){
                    var label=new TextBlock{Text=(row.Time!=""?row.Time+"  ":"")+row.Text,Foreground=ink,FontFamily=Body,FontSize=14,
                        TextWrapping=TextWrapping.Wrap,Padding=new Thickness(5,9,5,9),Cursor=Cursors.Hand};
                    if(!preview)label.MouseLeftButtonDown+=(_,_)=>Locate(row);
                    contents.Children.Add(label);
                }
            }
            Appear(c);
        }
        Render();window.MouseEnter+=(_,_)=>expiry?.Stop();window.MouseLeave+=(_,_)=>ScheduleDismiss();
        window.Show();ScheduleDismiss();
    }
    void Smoke(){
        try{
            if(!File.Exists(Path.Combine(Assets,"1942.ttf")))throw new InvalidDataException("font");
            using var icon=new System.Drawing.Icon(Path.Combine(Assets,"TickTape.ico"));
            Edit(Guid.Empty);title.Text="Sample";clock.Text="1900";Finish(true);
            if(db.Rows.Single().Time!="19:00")throw new Exception("clock");
            Edit(db.Rows[0].Id);title.Text="draft";title.Select(2,2);
            if(Receive("""{"request":"smoke","tasks":[{"title":"One"},{"title":"Two"}]}""")!="ADDED 2"||
               title.Text!="draft"||title.SelectionStart!=2||title.SelectionLength!=2||db.Rows.Count!=3)throw new Exception("import");
            Dismiss();Finish(false);History(false);History(true);
            if(db.Rows.Count!=3)throw new Exception("history");
            foreach(int theme in new[]{1,2})foreach(int side in new[]{-1,1,2}){
                P.Theme=theme;P.Edge=side;folded=true;Build();UpdateLayout();
                if(Width!=(side==2?240:34))throw new Exception("tab");
                folded=false;Build();UpdateLayout();
            }
            Application.Current.Shutdown(0);
        }catch(Exception e){Console.Error.WriteLine(e);Application.Current.Shutdown(1);}
    }
}
