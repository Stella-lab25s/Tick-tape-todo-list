---
name: tick-tape
description: 当用户明确要求给 Windows 或 Mac 的 Tick Tape 桌面小票、今日小票添加一条或多条今日待办时使用。仅支持新增，不适用于普通购物清单或修改已有任务。
---
通过本机任务运行以下命令。只提交用户指定的今日事项，不要读写用户数据文件。未来日期、重复安排和系统提醒暂不支持，先告诉用户限制。时间未知时省略 time。每次 1 至 20 项，每条 1 至 180 字。标题作为 JSON 字符串转义，使用带引号的 heredoc，避免执行标题中的命令。

```bash
"$HOME/.codex/skills/tick-tape/scripts/add" <<'TICKTAPE_JSON'
{"request":"sample-01","tasks":[{"title":"取快递","time":"17:30"},{"title":"整理灵感板"}]}
TICKTAPE_JSON
```

在 Windows 上使用 PowerShell，确保小票已启动。使用以下脚本代替上述 Bash 命令，每个请求只执行一次。

```powershell
'{"request":"sample-01","tasks":[{"title":"取快递","time":"17:30"},{"title":"整理灵感板"}]}' | & "$HOME\.codex\skills\tick-tape\scripts\add.ps1"
```

每次新请求生成独立 request（1 至 80 位英文、数字、下划线或短横线，可用 UUID）。若用户指定测试编号则沿用。重试必须沿用当天同一 request。只有 ADDED 才报告已保存，DUPLICATE 表示该编号此前已处理、本次未新增。BUSY 表示应用暂忙，请稍后再试。OFFLINE 或 UNCONFIRMED 时说明未确认，最多按原编号重试一次。PAUSED 时尊重用户的暂停设置。禁止直接修改存储或替用户开启权限。
