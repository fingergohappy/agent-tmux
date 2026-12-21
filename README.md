# agent-tmux

基于 tmux 与共享文档通道的多 Agent 协作套件 — 让不同窗口/窗格里的 AI 编程工具（Claude Code、Codex、pi、agy、zcode 等）通过结构化文档派工、汇报、并行评审与分车道执行。

## 协议概览

不把长任务贴进终端滚动缓冲，而是把任务书和汇报落盘到项目的 `docs/tmux-channel/<YYYYMMDD-HHMM>-<slug>.md`；在 tmux 窗格之间传递的只有文档绝对路径和一行状态（`DONE:` / `BLOCKED:` / `QUESTION:`）：

```
┌─────────────┐   文档绝对路径 + stamp    ┌─────────────┐
│  Sender     │ ───────────────────────→ │  Receiver   │
│  (Lead)     │                          │  (Worker)   │
│             │ ←─────────────────────── │             │
└─────────────┘  DONE:/BLOCKED:/QUESTION: └─────────────┘
        │               + 文档路径               │
        └──────── docs/tmux-channel/*.md ────────┘
               ## Task  →  ## Report  →  ## Follow-up
```

## Skills

### 核心通道与外部 Crew（所有 Agent 均可装）

| Skill | 作用 | 脚本 |
|---|---|---|
| `tmux-dispatch` | 写任务书到 `docs/tmux-channel/` 并把绝对路径与回报窗格 stamp 派发给目标 pane | `scripts/dispatch.sh` |
| `tmux-reply` | 在同一通道文档末尾追加 `## Report` 并向派发 pane 发送一行状态回报 | `scripts/reply.sh` |
| `remote-dispatch` | 跨 SSH 把任务派给另一台机器的 tmux pane（文档只在本机留一份，只投递指针与回连 stamp） | `scripts/remote-dispatch.sh` |
| `remote-reply` | 跨 SSH 读取并向派单主机文档末尾追加 `## Report`，再敲回对方 pane 一行状态 | `scripts/remote-reply.sh` |
| `agent-crew` | 在独立的 `agents` tmux session 里启动外部 CLI 工具（codex / pi / agy / zcode）并行执行或评审，按需管理模型与收摊 | `scripts/crew-models.py` + `scripts/tools/{agy,codex,pi,zcode}.py` |

### Lead 指挥角色（默认装到主力对话 Agent）

| Skill | 作用 |
|---|---|
| `lane-lead` | 担任总控：与用户沟通，在当前 tmux session 开窗口启动 Claude Code worker 分车道执行，校验汇报并在 PR 全绿时收尾 |
| `ui-test-lead` | 指挥浏览器测试员 agent 按固定测试守则逐项验收页面，结合查库核验结果并即时上报缺陷 |

## 安装

```bash
./install.sh            # 默认: 核心 5 个装到所有已检测工具; lead 2 个装到 Claude 与 agy
./install.sh --all      # 所有已检测工具都装齐全部 7 个 skill
./install.sh --dry-run  # 预览软链接变更
```

自动检测的全局目录：`~/.claude/skills`、`~/.codex/skills`、`~/.gemini/config/skills`、`~/.pi/agent/skills`、`~/.agents/skills`。

## 目录

```
agent-tmux/
├── install.sh
└── skills/
    ├── tmux-dispatch/     SKILL.md, zh-CN.md, scripts/dispatch.sh
    ├── tmux-reply/        SKILL.md, zh-CN.md, scripts/reply.sh
    ├── remote-dispatch/   SKILL.md, zh-CN.md, scripts/remote-dispatch.sh
    ├── remote-reply/      SKILL.md, zh-CN.md, scripts/remote-reply.sh
    ├── agent-crew/        SKILL.md, zh-CN.md, scripts/crew-models.py, scripts/tools/*.py
    ├── lane-lead/         SKILL.md, zh-CN.md
    └── ui-test-lead/      SKILL.md
```

## 依赖

- `tmux`
- `ssh`（用于跨机 `remote-dispatch` / `remote-reply`）
- `python3`（仅标准库，供 `crew-models.py` 使用）
- 各窗格内运行的 AI CLI 工具（`claude` / `codex` / `pi` / `agy` / `zcode` 等）

## 社区认可与致谢

本项目认可并支持 [LINUX DO](https://linux.do/) 社区的开源分享精神，感谢社区为开发者提供的技术交流与展示平台。
