---
name: remote-reply
description: |
  通过 SSH 向另一台机器上派单的 tmux pane 回报：先通过 SSH 读取对方机器上的频道文档，做完后通过 SSH 在文档末尾追加 `## Report`，再调用 `remote-reply.sh` 把一行 `DONE:` / `BLOCKED:` / `QUESTION:` 状态敲回派单窗格。只要收到的任务带着 `[dispatched from <host> tmux pane %NN ...]` 或 `Task document: <host>:<path>`，在完成 / 卡住 / 需要决定时都要主动使用，不用等人提醒；用户说「回报给远端主机」「通知远程 pane」「reply over ssh」时也使用。这是 `remote-dispatch` 的另一半：派单方不会轮询你，不回报就等于没动静。
when_to_use: |
  收到的任务来自另一台机器的 tmux pane（带着 `Task document: <host>:<path>` 或 `[dispatched from <host> tmux pane %NN ...]`），或者用户说「回报给远端主机」「通知远程 pane」「ssh 回报」时触发。同机回报请用 `tmux-reply`。
argument-hint: "[<dispatcher_host>] [<pane_id>] [<doc_path>] [DONE:|BLOCKED:|QUESTION: <一行状态>]"
disable-model-invocation: false
---

# remote-reply

通过 SSH 把报告追加回派单方机器上的同一份频道文档，再用一行状态敲回派单方的 tmux pane。

这是 `tmux-reply` 的跨机版本。派单方和你在同一台机器上时，继续用 `tmux-reply`。

派单方不会轮询你：不写报告、或者只把报告写在本机，都会让对方完全不知道你做了什么。

## 1. 找到派单主机、pane id 和文档路径

三样信息都在派单消息里：

```
Task document: devbox:/home/me/proj/docs/tmux-channel/20261219-1930-ui-tests.md

[dispatched from devbox tmux pane %98. That document lives on devbox, not on this machine -- ...]
```

`<dispatcher_host>`、`<pane_id>` 和 `<doc_path>` 全部原样使用，不要在本机建同名文档代替。

如果任务没有远端 stamp，直接回答本机用户即可；确定需要回报但缺主机或 pane id 时，用纯文本问清楚，不要猜。

## 2. 读远端任务文档

```bash
ssh "<dispatcher_host>" 'cat <doc_path>'
```

文档较长时用 `ssh "<dispatcher_host>" 'sed -n "<起>,<止>p" <doc_path>'` 读开头的常驻规则和末尾最新的 `## Task` / `## Follow-up`。前面的小节可能包含仍然有效的规则。

## 3. 通过 SSH 追加报告（顺序不能乱）

只往远端文档**末尾**追加，不要改上面已有的小节：

```bash
ssh "<dispatcher_host>" 'cat >> <doc_path>' <<'REPORT'

## Report — <本机名> [<本机 pane>] → <dispatcher_host> <dispatcher_pane> — <YYYY-MM-DD HH:MM>

DONE: <一句话结论>

<证据：看到了什么、页面/报错原文、跑过的命令与实际输出、本机截图/产物绝对路径、跳过或不一致的地方>
REPORT
```

注意：
- 标题保持英文，以 `## Report`（或 `## 回报`）开头，前面空一行和上一节隔开。
- 正文第一行写状态（`DONE:` / `BLOCKED:` / `QUESTION:`），和第 4 步传入的状态行保持一致。
- 截图、PDF、日志等产物留在**本机**，报告里写本机绝对路径，派单方需要时会自己 `scp`。
- 禁止把密码、登录码、2FA 码写进报告。

## 脚本路径

`scripts/` 相对于 **本 SKILL.md 所在目录**，运行前先解析成绝对路径：

```bash
SKILL_DIR="<包含本 SKILL.md 的目录的绝对路径>"
```

## 4. 敲回派单方 pane

```bash
bash "$SKILL_DIR/scripts/remote-reply.sh" "<dispatcher_host>" "<dispatcher_pane_id>" "<doc_path>" "DONE: <一句话>"
```

本脚本**不依赖**远端机器上任何写死的 skill 路径，远端只需要 `bash` 和 `tmux`。脚本会校验：
- 状态以 `DONE:` / `BLOCKED:` / `QUESTION:` 开头（折叠换行并截断 160 字），
- 远端文档存在且最后一个 `## ` 标题是 `Report` / `回报` 小节，
- 目标 pane 仍然存在（fail-closed，防止粘错到当前活跃 pane），
- 补齐 Homebrew / `~/.local/bin` PATH（兼容 macOS 非登录 SSH shell），
并用 bracketed paste 投递、单独发 Enter，打印对方 pane 末尾几行作为回执。

## 5. 看结果与异常处理

看到 `Replied to <dispatcher_host> <pane_id> ...` 才算送达：

- `last section ... is not a report section`：第 3 步没写到末尾或标题不对，补写后重跑第 4 步。
- `pane '<id>' no longer exists`：派单方窗口已关，报告安全留在 `<dispatcher_host>:<doc_path>` 上，停下告诉本机用户。
- `ssh: connect ... refused / timed out`：网络抖动，重试一次；还不行就停下告诉本机用户（带上状态行和远端文档路径）。

## 一件事只敲一次门

发完就停。不要补发「收到」「好的」之类的客气话，也不要回报完自己接着做文档里没派的事；等下一条 `## Follow-up`。
