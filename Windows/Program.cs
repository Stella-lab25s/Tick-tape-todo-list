using System;
using System.IO;
using System.IO.Pipes;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Security.Principal;

namespace TickTape;

static class Program {
    static readonly string Channel="TickTape-"+WindowsIdentity.GetCurrent().User!.Value;
    [STAThread]
    public static int Main(string[] args){
        if(args is ["--add-json"])return Send();
        bool smoke=args is ["--smoke"];
        using var guard=new Mutex(true,smoke?null:@"Local\"+Channel,out bool first);
        if(!first)return 0;
        var root=smoke?Directory.CreateTempSubdirectory("TickSmoke").FullName:
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"TickTape");
        try{
            var app=new Application{ShutdownMode=ShutdownMode.OnMainWindowClose};
            var window=new Receipt(new Store(root),smoke);
            using var cancel=new CancellationTokenSource();
            if(!smoke)_=Listen(window,cancel.Token);
            var code=app.Run(window);
            cancel.Cancel();
            return code;
        }catch(Exception ex){
            if(smoke)Console.Error.WriteLine(ex);
            else MessageBox.Show(ex.Message,"Tick Tape",MessageBoxButton.OK,MessageBoxImage.Error);
            return 1;
        }finally{if(smoke)Directory.Delete(root,true);}
    }
    static int Send(){
        try{
            using var pipe=new NamedPipeClientStream(".",Channel,PipeDirection.InOut,PipeOptions.Asynchronous);
            pipe.Connect(2000);
            using var io=new CancellationTokenSource(5000);
            using var input=new StreamReader(Console.OpenStandardInput(),Encoding.UTF8);
            var json=input.ReadToEnd();
            if(Encoding.UTF8.GetByteCount(json)>32768)return 1;
            pipe.WriteAsync(Encoding.UTF8.GetBytes(json+"\0"),io.Token).AsTask().GetAwaiter().GetResult();
            using var reader=new StreamReader(pipe);
            var reply=reader.ReadLineAsync(io.Token).AsTask().GetAwaiter().GetResult()??"UNCONFIRMED";
            Console.WriteLine(reply);
            return reply.StartsWith("ADDED ")||reply=="DUPLICATE"?0:1;
        }catch(Exception){Console.WriteLine("OFFLINE or UNCONFIRMED");return 2;}
    }
    static async Task Listen(Receipt window,CancellationToken token){
        while(!token.IsCancellationRequested){
            try{
                using var pipe=new NamedPipeServerStream(Channel,PipeDirection.InOut,1,PipeTransmissionMode.Byte,PipeOptions.Asynchronous|PipeOptions.CurrentUserOnly);
                await pipe.WaitForConnectionAsync(token).ConfigureAwait(false);
                using var timeout=CancellationTokenSource.CreateLinkedTokenSource(token);
                timeout.CancelAfter(6000);
                var data=new byte[32769];int n=0;
                while(n<data.Length){
                    var read=await pipe.ReadAsync(data.AsMemory(n),timeout.Token);
                    if(read==0)break;
                    n+=read;if(data[n-1]==0)break;
                }
                string result="INVALID";
                if(n>0&&data[n-1]==0){
                    var json=Encoding.UTF8.GetString(data,0,n-1);
                    result=await window.Dispatcher.InvokeAsync(()=>window.Receive(json));
                }
                await pipe.WriteAsync(Encoding.UTF8.GetBytes(result+"\n"),timeout.Token);
            }catch(OperationCanceledException){}catch(Exception){await Task.Delay(300);}
        }
    }
}
