---
name: remote-dispatch
description: |
  通过 SSH 把任务派给另一台机器上某个 tmux pane 里的 agent（dsh、Claude Code、Codex 等）：频道文档只在本机 `docs/tmux-channel/` 留一份，跨 SSH 只投递指针（`<reply_host>:<绝对路径>`）以及回报用的 SSH 别名与 pane id。当用户说「派给 mbp 上的 %213」「让 mini 那边跑一下」「跨机派单」「通过 ssh dispatch」「dispatch over ssh」时触发。投完即走、不轮询；对方通过 SSH 读文档、追加 `## Report`，再用 `remote-reply` 敲回一行 `DONE:` / `BLOCKED:` / `QUESTION:` 状态。
when_to_use: |
  当用户说「派给 mbp 上的 %213」「让另一台机器的 pane 去做」「跨机派单」「ssh 派给某台机器」「dispatch over ssh」时触发。同机派单请用 `tmux-dispatch`。
argument-hint: "[--reply-host <回连别名>] <remote_host> <pane_id> [<任务>]"
disable-model-invocation: false
---

# remote-dispatch

通过 SSH 把任务交给另一台机器的 tmux pane 里的 agent，频道文档只在**本机**留一份，然后让开。

这是 `tmux-dispatch` 的跨机版本。两个 pane 在同一台机器上时，继续用 `tmux-dispatch`。

两条规则决定下面的全部做法：

**文档只有一份，就在本机。** 任务书写在派单方本机的 `docs/tmux-channel/` 里，不要拷贝到远端机器。跨 SSH 传进远端 pane 的只有指针（`<reply_host>:<绝对路径>`）、可选的一行标题和回报 stamp，避免两台机器的文档在多轮 Follow-up 里各写各的。

**投完就停。** 不要循环执行 `ssh <host> tmux capture-pane` 轮询。stamp 会告诉远端 agent 去哪读文档、往哪追加 `## Report`、敲回哪个 `<reply_host> <pane_id>`。也不要关对方的 pane——那是用户在那台机器上的窗口。

## 确认远端主机、pane id 和回连别名

动手前先确定三件事：

1. **远端主机（`<remote_host>`）**：你 SSH 到对方机器用的别名（如 `mbp`、`mini`、`ffl`）。
2. **远端 pane id（`<remote_pane_id>`）**：一律现查 `ssh <remote_host> 'tmux list-panes -a -F "#{pane_id}  #{session_name}:#{window_name}  #{pane_current_command}  #{pane_current_path}"'`，不要靠记忆。纯数字（如 `213`）视为 `%213`；不确定就用纯文本问用户，不要猜。
3. **回连别名（`--reply-host <return_host>`）**：**远端**机器 SSH 回**本机**时用的 SSH 别名（例如从 Fedora 派给 `mbp` 时用 `ffl` 或 `fedora`，从 Mac mini 派单时用 `mini`）。不要假设 `hostname -s` 等于对方 `~/.ssh/config` 里的别名。也可以提前设置环境变量 `REMOTE_DISPATCH_REPLY_HOST`。脚本默认会先校验远端能否 `ssh -o BatchMode=yes <return_host> true`，只有在明确想跳过时才传 `--no-check-return`。

## 投递前检查屏幕

不确定对方屏幕状态时，先 `capture-pane` 看一眼：

```bash
ssh "<remote_host>" 'export PATH="/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:$PATH"; tmux capture-pane -p -t "<pane_id>" | tail -n 15'
```

如果对方正开着交互菜单（如 `"Enter to select"`），**不要**投递——你的 Enter 会帮它选掉一个选项。先告诉用户。

## 频道文档

在**本机**项目根目录（`git rev-parse --show-toplevel`，否则 cwd）建 `docs/tmux-channel/<YYYYMMDD-HHMM>-<slug>.md`，全程只追加不覆盖：

```markdown
# <简短标题>

- panes: <reply_host> %5 → <remote_host> %213
- repo: /path/to/repo

## Task — <reply_host> %5 → <remote_host> %213 — 2026-12-19 19:30

<自包含的任务书>

## Report — <remote_host> %213 → <reply_host> %5 — 2026-12-19 19:55

DONE: <远端 agent 通过 SSH 追加到这里，下面写证据>
```

`## Task` / `## Report` / `## Follow-up` 标题保持英文：`remote-reply.sh` 会校验文档最后一个小节是否以 `## Report`（或 `## 回报`）开头。

## 写自包含的任务书

远端 agent 看不到这段对话，也在另一台机器的文件系统上：

- **明确区分本机与远端路径**：本机文件标 `<reply_host>:/绝对路径`，远端机器上的文件/产物标 `<remote_host>:/绝对路径`。
- **远端产物留在远端**：截图、PDF、日志留在对方机器上，让对方在报告里写远端绝对路径，需要看时再 `scp`。
- **展开所有指代并写明完成点**：不要写「刚才那个报错」「继续测」；把 URL、命令、预期、完成条件写完整。
- **标出禁区与不确定性**：哪些不能点/不能改，哪些不确定。

## 脚本路径

`scripts/` 相对于 **本 SKILL.md 所在目录**，运行前先解析成绝对路径：

```bash
SKILL_DIR="<包含本 SKILL.md 的目录的绝对路径>"
```

## 派发

```bash
bash "$SKILL_DIR/scripts/remote-dispatch.sh" --reply-host "<return_host>" "<remote_host>" "<pane_id>" "docs/tmux-channel/<name>.md" "<一行标题>"
```

选项：
- `--reply-host <ssh_host>`（或 `REMOTE_DISPATCH_REPLY_HOST`）：必填，远端回连本机用的 SSH 别名。
- `--no-check-return`：跳过「远端能否 BatchMode SSH 回本机」的预检。

一律通过本脚本发送，不要手拼 `ssh ... tmux send-keys`。脚本会：校验文档存在且非空、转绝对路径、若不在 `docs/tmux-channel/` 给出警告、在远端补齐 Homebrew/`~/.local/bin` PATH（兼容 macOS 非登录 SSH shell）、用 `list-panes` 校验远端 pane（fail-closed，防止粘错到当前活跃 pane）、校验回连 SSH 别名、用 bracketed paste 投递指针、单独发 Enter、清理 tmux buffer，并打印远端 pane 末尾几行作为回执。

## 派发后

汇报已派给 `<remote_host> <pane_id>`、本机文档路径（`<reply_host>:<doc>`）、一句话任务摘要和回执内容，然后停手去做别的事。

看回执再汇报成功：如果对方正在忙，说明消息只是排队；如果屏幕上是 shell 提示符或别的菜单，立刻说明可能投偏了。

## 收到回报时

会以如下格式落进你的 pane：

```
DONE: <一行状态>
Report in: /abs/path/to/docs/tmux-channel/<name>.md

[reply from <remote_host> tmux pane %213, re: the task you dispatched. The status line above is the outcome; the evidence behind it is the last "## Report" section of that document.]
```

- `DONE:` 闭环，**不要**再回「收到」（会给对方白开一轮对话）。
- `BLOCKED:` 任务卡住，需要你处理。
- `QUESTION:` 对方在等你做决定。

转述给用户前先读文档里的 `## Report` 原文。需要答复 `QUESTION:` / 解除 `BLOCKED:` / 派下一批时，往同一份文档追加 `## Follow-up`，再跑一次 `remote-dispatch.sh`。
