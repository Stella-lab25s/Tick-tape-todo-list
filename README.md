# Tick Tape · 今日小票

A little receipt for your day.

一张可贴在桌面边缘的每日待办小票。macOS 与 Windows 共用纸纹、图标、标题及标语字体。

- [macOS 构建与操作说明](TickTape/README.md)
- [Windows 使用与构建说明](Windows/README.md)

清单与草稿优先保存在本机。时间仅作标记，不触发系统闹钟。

## Windows x64

从 [Releases](https://github.com/Stella-lab25s/Tick-tape-todo-list/releases) 下载 TickTape-Windows-x64.zip。完整解压后双击 TickTape.exe。也可查看 [Windows 自动构建](https://github.com/Stella-lab25s/Tick-tape-todo-list/actions/workflows/windows.yml)。

## macOS

Apple 芯片 Mac 可从 [Releases](https://github.com/Stella-lab25s/Tick-tape-todo-list/releases) 下载 TickTape-macOS-arm64.zip，解压后将 Tick Tape.app 拖入「应用程序」。应用使用临时签名，未经过 Apple 公证。

如需从源码构建，安装 Xcode Command Line Tools 后运行

```sh
bash TickTape/build.sh
open 'Tick Tape.app'
```

两个平台的桌面实现分别使用 AppKit 和 WPF。字体授权文件见 TickTape/Fonts。请勿上传个人清单、草稿、归档或云同步目录。
