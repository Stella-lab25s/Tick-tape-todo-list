global using System;
global using System.Collections.Generic;
global using System.Linq;
global using System.IO;
global using System.Windows;
global using System.Windows.Controls;
global using System.Windows.Input;
global using System.Windows.Media;
global using System.Windows.Media.Animation;
global using System.Windows.Media.Effects;
global using System.Windows.Media.Imaging;
global using System.Windows.Shapes;
global using System.Windows.Threading;
global using Path = System.IO.Path;
global using Forms = System.Windows.Forms;
using Microsoft.Win32;

namespace TickTape;

partial class Receipt : Window {
    static readonly string Assets=Path.Combine(AppContext.BaseDirectory,"Assets");
    static readonly FontFamily Mono=new("Consolas");
    static readonly FontFamily Heading=new(new Uri(Assets+Path.DirectorySeparatorChar),"./#Special Elite");
    static readonly FontFamily Motto=new(new Uri(Assets+Path.DirectorySeparatorChar),"./#1942 report");
    static readonly FontFamily[] Fonts=[new("Georgia, SimSun"),new("Segoe UI, Microsoft YaHei UI"),new("Courier New, SimSun"),new("Consolas, SimSun")];
    static readonly BitmapImage Texture=new(new Uri(Path.Combine(Assets,"Paper.png")));
    bool Dark=>P.Theme==2||P.Theme==0&&Registry.GetValue(@"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize","AppsUseLightTheme",1) is 0;
    Brush ink=Brushes.Black,accent=Brushes.OrangeRed;
    FontFamily Body=>Fonts[P.Font];
    static SolidColorBrush Paint(string s){
        var b=new SolidColorBrush((Color)ColorConverter.ConvertFromString(s));b.Freeze();return b;
    }
    static T At<T>(Canvas parent,T element,double x,double y) where T:FrameworkElement {
        Canvas.SetLeft(element,x);Canvas.SetTop(element,y);parent.Children.Add(element);return element;
    }
    TextBlock Label(Canvas parent,string text,double x,double y,double w,double size,FontFamily? face=null,TextAlignment align=TextAlignment.Left,Brush? brush=null){
        return At(parent,new TextBlock{Text=text,Width=w,FontSize=size,FontFamily=face??Mono,Foreground=brush??ink,
            Opacity=.92,TextAlignment=align,TextTrimming=TextTrimming.CharacterEllipsis},x,y);
    }
    static Rectangle Bar(Canvas c,double x,double y,double w,double h,Brush color,double opacity=1)=>
        At(c,new Rectangle{Width=w,Height=h,Fill=color,Opacity=opacity},x,y);
    void Dash(Canvas c,double y){
        for(double x=23;x<273;x+=10)Bar(c,x,y,6,1.35,ink,.78);
    }
    ImageBrush Grain(bool sheet){
        var b=new ImageBrush(Texture){ViewboxUnits=BrushMappingMode.Absolute,Viewbox=new Rect(dark?835:135,sheet?80:400,565,sheet?873:170),Stretch=Stretch.Fill};
        b.Freeze();return b;
    }
    Canvas Paper(double w,double h,bool full=false){
        var c=new Canvas{Width=w,Height=h,Background=Brushes.Transparent};
        var shape=new Polygon{Fill=Grain(full),Stroke=Paint("#50ffffff"),StrokeThickness=.7,
            Effect=new DropShadowEffect{BlurRadius=full?16:9,Opacity=.34,ShadowDepth=4,Direction=278}};
        var pts=shape.Points;
        int count=(int)Math.Round(w/6)*2;
        for(int i=0;i<=count;i++)pts.Add(new(w*i/count,full&&i%2==0?5:0));
        if(full){
            pts.Add(new(w,h-62));pts.Add(new(w-2,h-52));pts.Add(new(w-60,h-3));
        }
        for(int i=count;i>=0;i--){
            double x=w*i/count;
            if(!full||x<w-60)pts.Add(new(x,h-(i%2==0?5:0)));
        }
        c.Children.Add(shape);return c;
    }
    static DispatcherTimer Once(int ms,Action action){
        var t=new DispatcherTimer{Interval=TimeSpan.FromMilliseconds(ms)};
        t.Tick+=(_,_)=>{t.Stop();action();};t.Start();return t;
    }
    static void Ease(Animatable obj,DependencyProperty prop,double from,double to,int ms,Action? end=null){
        var a=new DoubleAnimation(from,to,TimeSpan.FromMilliseconds(SystemParameters.ClientAreaAnimation?ms:1)){
            EasingFunction=new CubicEase{EasingMode=EasingMode.EaseOut},FillBehavior=FillBehavior.Stop};
        if(end!=null)a.Completed+=(_,_)=>end();
        obj.SetValue(prop,to);obj.BeginAnimation(prop,a);
    }
    static void Appear(UIElement obj,int ms=240){
        if(!SystemParameters.ClientAreaAnimation)return;
        obj.BeginAnimation(OpacityProperty,new DoubleAnimation(0,1,TimeSpan.FromMilliseconds(ms)){FillBehavior=FillBehavior.Stop});
    }
    static void Flip(TextBlock text,string value){
        if(value==text.Text)return;
        text.Text=value;var scale=new ScaleTransform(1,1);text.RenderTransformOrigin=new(.5,.5);text.RenderTransform=scale;
        Ease(scale,ScaleTransform.ScaleYProperty,.08,1,320);Appear(text);
    }
    Canvas MakeTab(){
        double w=P.Edge==2?240:34,h=P.Edge==2?58:80;
        var c=Paper(w,h);
        var now=DateTime.Now;int left=db.Rows.Count(x=>!x.Done);
        if(P.Edge==2){
            Label(c,Week(now),0,10,58,12,null,TextAlignment.Center,accent);
            Label(c,now.ToString("MM.dd"),0,28,58,12,null,TextAlignment.Center);
            for(int y=4;y<50;y+=6)Bar(c,58,y,1,3,ink,.5);
            Label(c,"TICK TAPE",72,12,98,16,Heading);
            Bar(c,72,34,88,4,ink,.17);Bar(c,72,34,88*Progress(),4,accent);
            Label(c,$"{left:00}",173,7,40,19,null,TextAlignment.Center);
            Label(c,"LEFT",173,30,40,10,null,TextAlignment.Center);
            Label(c,unread?"✦":"⌄",211,13,22,17,Body,TextAlignment.Center,accent);
        }else{
            Label(c,unread?"✦":"✓",0,9,w,19,Body,TextAlignment.Center,accent);
            Label(c,$"{left:00}",0,39,w,15,null,TextAlignment.Center);
        }
        return c;
    }
    void DrawTab(){
        var c=MakeTab();
        Mount(c,1,0);
        c.MouseLeftButtonDown+=(_,_)=>Expand();
    }
    string Week(DateTime d)=>d.ToString("ddd",System.Globalization.CultureInfo.InvariantCulture).ToUpperInvariant();
    double Progress()=>db.Rows.Count==0?0:(double)db.Rows.Count(r=>r.Done)/db.Rows.Count;
    void PrintHeading(){
        var today=DateTime.Now;
        Label(page,"⠿",132,11,36,16,Body,TextAlignment.Center);
        var menu=Label(page,"•••",248,11,36,16,null,TextAlignment.Center);
        menu.Cursor=Cursors.Hand;menu.MouseLeftButtonDown+=(_,e)=>{e.Handled=true;Menu();};
        Label(page,"TICK TAPE",0,43,300,25,Heading,TextAlignment.Center);
        Label(page,"DAILY RECEIPT",29,79,150,12);Label(page,$"No. {today.DayOfYear:000}",175,79,96,12,null,TextAlignment.Right);
        Dash(page,101);Label(page,"Date: "+Store.Today,29,110,183,13,new FontFamily("Courier New"));
        Label(page,Week(today)+".",198,108,73,16,null,TextAlignment.Right,accent).FontWeight=FontWeights.Bold;
        Dash(page,135);
    }
    TextBlock completed=null!,remaining=null!,percentage=null!,footer=null!;
    void PrintFooter(){
        double y=page.Height-198;
        Dash(page,y);Label(page,"已完成",30,y+13,90,16,Body);
        completed=Label(page,"",140,y+11,130,18,null,TextAlignment.Right);
        Label(page,"Remaining",30,y+40,120,13);
        remaining=Label(page,"",180,y+39,90,14,null,TextAlignment.Right);
        Label(page,"Progress",30,y+60,120,13);
        percentage=Label(page,"",180,y+59,90,14,null,TextAlignment.Right);
        footer=Label(page,"",15,y+86,270,19,Heading,TextAlignment.Center);
        footer.MouseLeftButtonDown+=(_,_)=>{if(duplicate!=null)Reveal(duplicate.Value);else if(undoHint!=null)History(undoHint.Value);};
        int x=69;
        var rng=new Random(DateTime.Now.DayOfYear);
        while(x<230){int width=rng.Next(1,4);Bar(page,x,y+114,width,24,ink,.86);x+=width+rng.Next(1,3);}
        Label(page,"A little receipt for your day.",10,y+150,280,10,Motto,TextAlignment.Center);
        Stats();Hint();
    }
    void Stats(){
        int n=db.Rows.Count,k=db.Rows.Count(r=>r.Done);
        Flip(completed,$"{k:00} / {n:00}");Flip(remaining,$"{n-k:00}");Flip(percentage,$"{Math.Round(100*Progress())}%");
    }
    void Hint(){
        if(footer==null)return;
        string next=duplicate!=null?"相似待办 · 点击查看":undoHint switch {true=>"已恢复  ·  重做 ↷",false=>"已删除  ·  撤销 ↶",_=>"One at a time."};
        if(next==footer.Text)return;
        bool plain=next=="One at a time.";
        footer.Text=next;footer.FontFamily=plain?new FontFamily("Georgia"):Body;footer.FontSize=plain?17:14;
        footer.FontStyle=plain?FontStyles.Italic:FontStyles.Normal;
        footer.Foreground=plain?ink:accent;footer.Cursor=plain?Cursors.Arrow:Cursors.Hand;
        var t=new TranslateTransform();footer.RenderTransform=t;Ease(t,TranslateTransform.YProperty,9,0,280);Appear(footer);
    }
}
