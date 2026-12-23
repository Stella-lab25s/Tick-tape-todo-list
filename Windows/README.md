# Tick Tape 0.8.12 · Windows x64

在 Windows 10/11 x64 上将 ZIP 完整解压到可写目录，双击 TickTape.exe。保留同目录下的 DLL 和 Assets。便携版自带 .NET 桌面运行时，未购买代码签名证书。退出请右击托盘图标或按 Ctrl+Q。

- 拖动票头贴近顶部、左边或右边，移出后收起。拖底角等比例缩放。右击小票可切换主题、字体、置顶、通知位置和展开方式。
- Ctrl+N 新增，点击文字编辑，Tab 切换时间，Enter 保存，Esc 放弃。输入 1900 或 930，可转换成 19:00 或 09:30。编辑期间可滚动，输入框离开列表后移至底部。拖动文字可排序。点击方框勾选，悬停点 × 删除。
- Ctrl+Z 撤销，Ctrl+Y 重做，共用 30 步会话历史。编辑中快捷键只作用于输入框。草稿独立保存，重复检查只比较文本相似度。
- 数据目录为 `%LOCALAPPDATA%\TickTape`。跨日归档，未完成项保留。云同步可选，使用 OneDrive 等已在本机下载的私人文件夹。两端选择同一同步目录的父级，应用自动创建 TickTape-Sync。清单使用明文 JSON，草稿和归档只存本机。请勿放在公共目录。
- 中文字体和键盘快捷键按 Windows 习惯适配。平台的字体度量、过渡动画、托盘与原生 macOS 窗口行为有所不同。

## 本机批量导入

要为本机支持 Skill 的客户端安装脚本，可把压缩包中的 Skills\tick-tape 目录复制到用户主目录的 .codex\skills 下。脚本默认查找 %LOCALAPPDATA%\Programs\TickTape\TickTape.exe，也可把用户环境变量 TICK_TAPE_EXE 设为实际的 EXE 完整路径。首次运行前可自行检查脚本内容。

先启动小票。在应用所在目录用 PowerShell 运行以下示例，会新增两项。相同 request 在当天只处理一次。

```powershell
$OutputEncoding = [System.Text.UTF8Encoding]::new($false)
'{"request":"demo-001","tasks":[{"title":"整理灵感板","time":"09:30"},{"title":"修改设计稿"}]}' | .\TickTape.exe --add-json | Out-String
```

接收端仅接受本机当前用户的命名管道请求，支持 1–20 条新增，不开放网络端口。同一用户的其他应用也可写入，星标表示通过接口导入，不认证来源。可在菜单中暂停接收。只在得到 ADDED 后确认成功，超时可沿用原编号重试。Dot 需要有在这台 Windows 设备执行本机命令的能力和授权，具体可用性以客户端为准。

## 从源码构建

安装 .NET 10 SDK，在仓库根目录运行

```powershell
dotnet run --project Windows/Tests
dotnet publish Windows/TickTape.csproj -c Release -r win-x64 --self-contained true -o artifacts/win-x64
Start-Process .\artifacts\win-x64\TickTape.exe -ArgumentList '--smoke' -Wait -PassThru
```

冒烟测试使用临时目录，不读写正式清单。字体授权说明随 Assets 分发。
