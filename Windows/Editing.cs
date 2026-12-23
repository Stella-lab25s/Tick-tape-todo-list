namespace TickTape;

partial class Receipt {
    Guid? editing,duplicate;
    bool? undoHint;
    Canvas? editor;
    TextBox title=null!,clock=null!;
    TextBlock placeholder=null!;
    bool formatting,docked;
    double inlineY;
    readonly Dictionary<Guid,Canvas> slots=[];
    double RowHeight(Row item){
        double units=item.Text.Sum(c=>c>127?1:.57);
        return units>(item.Time.Length>0?9.4:13.2)?66:44;
    }
    void ResetHint(bool? redo=null){
        footTimer?.Stop();undoHint=redo;
        if(redo.HasValue)footTimer=Once(6000,()=>ResetHint());
        Hint();
    }
    void History(bool redo){
        if(editing!=null||sliding||(!redo&&!db.CanUndo)||(redo&&!db.CanRedo))return;
        var old=db.Rows;
        db.History(redo);
        var restored=db.Rows.FirstOrDefault(r=>old.All(o=>o.Id!=r.Id));
        Build(restored?.Id);
        ResetHint(!redo&&restored!=null?true:redo&&db.Rows.Count+1==old.Count?false:null);
        if(restored!=null&&!folded)Reveal(restored.Id);
    }
    void RenderRows(Guid? animate=null){
        list.Children.Clear();slots.Clear();
        foreach(var r in db.Rows){
            double h=RowHeight(r);
            var row=new Canvas{Width=276,Height=h,Background=Brushes.Transparent};
            list.Children.Add(row);slots[r.Id]=row;
            if(r.Id==editing)continue;
            if(r.SourceKey!=null||db.Drafts.ContainsKey(r.Id))
                Label(row,db.Drafts.ContainsKey(r.Id)?"✎":"✦",0,h/2-10,18,14,Body,TextAlignment.Center,accent);
            var mark=At(row,new Border{Height=17,Width=17,CornerRadius=new CornerRadius(3),BorderThickness=new Thickness(1.5),
                BorderBrush=ink,Background=Brushes.Transparent,Cursor=Cursors.Hand,ToolTip=r.Done?"标记未完成":"完成"},20,h/2-8);
            if(r.Done){
                var tick=At(row,new Polyline{Points=new PointCollection{new(0,9),new(6,15),new(18,0)},Stroke=accent,
                    StrokeThickness=2.6,IsHitTestVisible=false},23,h/2-10);
                if(animate==r.Id)Appear(tick,280);
            }
            mark.MouseLeftButtonDown+=(_,e)=>{
                e.Handled=true;
                if(editing!=null){Edit(r.Id);return;}
                db.Change(db.Rows.Select(x=>x.Id==r.Id?x with{Done=!x.Done}:x));
                ResetHint();RenderRows(r.Id);Stats();
            };
            var text=Label(row,r.Text,47,0,r.Time==""?196:139,15,Body);
            text.TextWrapping=TextWrapping.Wrap;text.MaxHeight=42;text.LineHeight=21;text.Cursor=Cursors.IBeam;
            text.Measure(new Size(text.Width,42));Canvas.SetTop(text,(h-text.DesiredSize.Height)/2);
            text.ToolTip=r.Text+"  "+r.Time;
            if(r.Done){text.TextDecorations=TextDecorations.Strikethrough;text.Opacity=.57;}
            if(r.Time!="")Label(row,r.Time,187,h/2-10,54,15).Opacity=r.Done?.57:.92;
            var del=Label(row,"×",246,h/2-14,25,21,null,TextAlignment.Center,accent);
            del.Cursor=Cursors.Hand;del.Visibility=Visibility.Hidden;
            row.MouseEnter+=(_,_)=>{row.Background=Paint("#11000000");if(editing==null)del.Visibility=Visibility.Visible;};
            row.MouseLeave+=(_,_)=>{row.Background=Brushes.Transparent;del.Visibility=Visibility.Hidden;};
            del.MouseLeftButtonDown+=(_,e)=>{
                e.Handled=true;
                if(editing!=null)return;
                db.Change(db.Rows.Where(x=>x.Id!=r.Id));
                ResetHint(false);
                if(!SystemParameters.ClientAreaAnimation){Build();return;}
                row.IsHitTestVisible=false;
                var fade=new DoubleAnimation(1,0,TimeSpan.FromMilliseconds(210)){FillBehavior=FillBehavior.HoldEnd};
                fade.Completed+=(_,_)=>{if(slots.GetValueOrDefault(r.Id)==row&&!folded&&editing==null&&!sliding)Build();};
                row.BeginAnimation(OpacityProperty,fade);
            };
            Point down=default;
            row.MouseLeftButtonDown+=(_,e)=>{down=e.GetPosition(list);row.CaptureMouse();e.Handled=true;};
            row.MouseLeftButtonUp+=(_,e)=>{
                if(!row.IsMouseCaptured)return;
                row.ReleaseMouseCapture();var pos=e.GetPosition(list);
                if(Math.Abs(pos.Y-down.Y)>6&&editing==null){
                    var rows=db.Rows.ToList();rows.Remove(r);
                    int at=rows.Count(x=>slots.TryGetValue(x.Id,out var slot)&&slot.TranslatePoint(new Point(0,slot.Height/2),list).Y<pos.Y);
                    rows.Insert(at,r);db.Change(rows);ResetHint();Build(r.Id);
                }else Edit(r.Id,e.GetPosition(row).X>=187);
            };
            if(animate==r.Id){Appear(row,320);var t=new TranslateTransform();row.RenderTransform=t;Ease(t,TranslateTransform.YProperty,9,0,320);}
        }
    }
    void Reveal(Guid id){
        if(!slots.TryGetValue(id,out var slot))return;
        list.UpdateLayout();
        scroll.ScrollToVerticalOffset(Math.Max(0,slot.TranslatePoint(new Point(),list).Y-(scroll.Height-slot.Height)/2));
    }
    void SaveDraft(){
        saveTimer?.Stop();
        if(editing is Guid id){
            var orig=db.Rows.FirstOrDefault(r=>r.Id==id);
            if(title.Text==(orig?.Text??"")&&clock.Text==(orig?.Time??""))db.Drafts.Remove(id);
            else db.Drafts[id]=new(title.Text,clock.Text);
            db.Editing=db.Drafts.ContainsKey(id)?id:null;
        }else db.Editing=null;
        db.SaveDrafts();
    }
    void Edit(Guid id,bool focusTime=false){
        if(folded)return;
        if(editing!=null){SaveDraft();page.Children.Remove(editor!);}
        ResetHint();editing=id;db.Editing=id;docked=false;
        var row=db.Rows.FirstOrDefault(x=>x.Id==id);
        var draft=db.Drafts.GetValueOrDefault(id)??new(row?.Text??"",row?.Time??"");
        editor=At(page,new Canvas{Width=276,Height=36,Background=Grain(false)},12,0);
        var ok=Label(editor,"保存",4,9,38,13,Body,TextAlignment.Center,accent);
        ok.Cursor=Cursors.Hand;ok.MouseLeftButtonDown+=(_,e)=>{e.Handled=true;Finish(true);};
        Bar(editor,46,31,218,1,accent,.6);
        TextBox Box(double x,double w,string value,FontFamily font)=>At(editor,new TextBox{Text=value,Width=w,Height=27,FontFamily=font,
            FontSize=15,Foreground=ink,CaretBrush=accent,Background=Brushes.Transparent,BorderThickness=new Thickness(0),
            VerticalContentAlignment=VerticalAlignment.Center,UndoLimit=30,MaxLength=1024,FocusVisualStyle=null},x,4);
        title=Box(46,142,draft.Text,Body);clock=Box(195,66,draft.Time,Mono);
        clock.MaxLength=5;clock.ToolTip="1900 → 19:00";
        placeholder=Label(editor,"HH:mm",198,10,62,13,new FontFamily("Courier New"));
        placeholder.IsHitTestVisible=false;placeholder.Opacity=.55;
        title.TextChanged+=(_,_)=>Changed();
        clock.TextChanged+=(_,_)=>{
            if(formatting)return;
            if(clock.Text.Length==4&&!clock.Text.Contains(':')&&Store.Clock(clock.Text) is string time){
                formatting=true;clock.Text=time;clock.CaretIndex=time.Length;formatting=false;Appear(clock);
            }
            clock.Foreground=ink;Changed();
        };
        editor.PreviewKeyDown+=(_,e)=>{
            if(e.Key==Key.Escape){e.Handled=true;Finish(false);}
            if(e.Key==Key.Enter){e.Handled=true;Finish(true);}
            if(e.Key==Key.Tab){e.Handled=true;(clock.IsFocused?title:clock).Focus();}
        };
        RenderRows();add.Visibility=id==Guid.Empty?Visibility.Hidden:Visibility.Visible;
        if(id!=Guid.Empty)Reveal(id);
        list.UpdateLayout();Follow(true);Changed();Appear(editor);
        var focus=focusTime?clock:title;
        Activate();focus.Focus();focus.SelectAll();
    }
    void Changed(){
        placeholder.Visibility=clock.Text==""?Visibility.Visible:Visibility.Hidden;
        saveTimer?.Stop();
        saveTimer=Once(400,()=>{try{SaveDraft();}catch(Exception e){Warn(e);}});
        static string KeyOf(string s)=>new(s.ToLowerInvariant().Where(char.IsLetterOrDigit).ToArray());
        var q=KeyOf(title.Text);
        duplicate=q==""?null:db.Rows.FirstOrDefault(r=>{
            if(r.Id==editing)return false;
            var k=KeyOf(r.Text);
            if(k==q)return true;
            if(Math.Min(q.Length,k.Length)<3)return false;
            if(k.Contains(q)||q.Contains(k))return true;
            static HashSet<string> Pairs(string v)=>Enumerable.Range(0,v.Length-1).Select(i=>v.Substring(i,2)).ToHashSet();
            var a=Pairs(k);var b=Pairs(q);
            return 2.0*a.Intersect(b).Count()/(a.Count+b.Count)>.54;
        })?.Id;
        Hint();
    }
    void Follow(bool initial=false){
        if(editor==null||editing==null)return;
        var slot=slots.GetValueOrDefault(editing.Value);
        double center=slot==null?0:slot.TranslatePoint(new Point(0,slot.Height/2),list).Y-scroll.VerticalOffset;
        bool next=slot==null||center+slot.Height/2<=0||center-slot.Height/2>=scroll.Height;
        double y=next?page.Height-245:145+Math.Clamp(center-18,0,scroll.Height-36);
        if(!initial&&docked!=next){
            double old=inlineY+((editor.RenderTransform as TranslateTransform)?.Y??0);
            var t=new TranslateTransform();editor.RenderTransform=t;
            editor.Effect=new DropShadowEffect{BlurRadius=8,Opacity=.25,ShadowDepth=3};
            var current=editor;
            Ease(t,TranslateTransform.YProperty,old-y,0,340,()=>{if(current.RenderTransform==t)current.Effect=null;});
        }
        inlineY=y;docked=next;Canvas.SetTop(editor,y);
        add.Visibility=next?Visibility.Hidden:Visibility.Visible;
    }
    void Finish(bool save){
        if(editing is not Guid id)return;
        var text=title.Text.Trim();
        if(save&&text==""){title.Focus();return;}
        if(save){
            var time=Store.Clock(clock.Text);
            if(time==null){clock.Foreground=Brushes.Red;clock.Focus();return;}
            if(id==Guid.Empty){id=Guid.NewGuid();db.Change(db.Rows.Append(new Row(id,text,time)));}
            else db.Change(db.Rows.Select(r=>r.Id==id?r with{Text=text,Time=time}:r));
        }
        var adding=editing==Guid.Empty;
        db.Drafts.Remove(editing.Value);editing=null;editor=null;duplicate=null;
        SaveDraft();Build(save?id:null);
        if(adding&&save)scroll.ScrollToEnd();
        AutoHide();
    }
    void Wheel(object sender,MouseWheelEventArgs e){
        e.Handled=true;
        double target=Math.Clamp(scroll.VerticalOffset-e.Delta*.5,0,scroll.ScrollableHeight);
        var t=new TranslateTransform();list.RenderTransform=t;
        double distance=target-scroll.VerticalOffset;
        scroll.ScrollToVerticalOffset(target);
        if(Math.Abs(distance)>.1)Ease(t,TranslateTransform.YProperty,distance,0,165);
        else if(SystemParameters.ClientAreaAnimation){
            double d=Math.Sign(e.Delta)*26;
            var a=new DoubleAnimationUsingKeyFrames{FillBehavior=FillBehavior.Stop};
            foreach(var (ms,y) in new[]{(0,0d),(85,d),(285,-d*.08),(420,0d)})
                a.KeyFrames.Add(new EasingDoubleKeyFrame(y,KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(ms)),new SineEase{EasingMode=EasingMode.EaseInOut}));
            t.BeginAnimation(TranslateTransform.YProperty,a);
        }
    }
}
