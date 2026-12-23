#!/usr/bin/env bash
# 将 agent-tmux 的 5 个 skill 软链接到本机已安装的 agent 全局 skills 目录:
#   核心/协作 skill (tmux-dispatch, tmux-reply, agent-crew):
#     安装到所有已检测到的 agent 目录 (~/.claude/skills, ~/.codex/skills,
#     ~/.gemini/config/skills, ~/.pi/agent/skills, ~/.agents/skills)
#   Lead 指挥 skill (lane-lead, ui-test-lead):
#     默认安装到 ~/.claude/skills 与 ~/.gemini/config/skills; 传 --all 则全部目录都装
#
# 选项:
#   --all        所有已检测到的 agent 目录都安装全部 5 个 skill
#   --dry-run    只打印将要执行的操作, 不修改文件
#   -h, --help   显示帮助
#
# 用法:
#   ./install.sh [--all] [--dry-run]
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CORE_SKILLS=(tmux-dispatch tmux-reply agent-crew)
LEAD_SKILLS=(lane-lead ui-test-lead)
RETIRED_SKILLS=(remote-dispatch remote-reply)   # 已并入 tmux-*; 安装时清掉指向本仓库的旧软链

INSTALL_ALL=false
DRY_RUN=false

usage() {
  sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'
}

while (( $# > 0 )); do
  case "$1" in
    --all) INSTALL_ALL=true; shift ;;
    --dry-run) DRY_RUN=true; shift ;;
    -h|--help) usage; exit 0 ;;
    *)
      echo "Error: 未知选项: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

link_skills() {
  local target_dir="$1"
  shift
  local skills=("$@")

  if "$DRY_RUN"; then
    for s in "${skills[@]}"; do
      echo "[dry-run] $target_dir/$s -> $HERE/skills/$s"
    done
    return
  fi

  mkdir -p "$target_dir"
  for s in "${RETIRED_SKILLS[@]}"; do
    if [[ "$(readlink "$target_dir/$s" 2>/dev/null)" = "$HERE/skills/$s" ]]; then
      rm "$target_dir/$s"
    fi
  done
  for s in "${skills[@]}"; do
    local src="$HERE/skills/$s"
    local dst="$target_dir/$s"
    if [[ -e "$dst" && ! -L "$dst" ]]; then
      echo "Error: 拒绝覆盖非软链接的真实目录/文件: $dst" >&2
      exit 1
    fi
    ln -sfn "$src" "$dst"
  done
  echo "已链接: $target_dir/{${skills[*]// /,}}"
}

# 格式: <parent_dir>|<skills_dir>|<is_lead_default>
TARGETS=(
  "$HOME/.claude|$HOME/.claude/skills|true"
  "$HOME/.codex|$HOME/.codex/skills|false"
  "$HOME/.gemini/config|$HOME/.gemini/config/skills|true"
  "$HOME/.pi/agent|$HOME/.pi/agent/skills|false"
  "$HOME/.agents|$HOME/.agents/skills|false"
)

installed=0
for entry in "${TARGETS[@]}"; do
  IFS='|' read -r parent target is_lead <<< "$entry"
  if [[ -d "$parent" ]]; then
    if "$INSTALL_ALL" || [[ "$is_lead" = "true" ]]; then
      link_skills "$target" "${CORE_SKILLS[@]}" "${LEAD_SKILLS[@]}"
    else
      link_skills "$target" "${CORE_SKILLS[@]}"
    fi
    installed=$((installed + 1))
  fi
done

if (( installed == 0 )); then
  echo "未检测到任何已安装的 agent 目录 (~/.claude, ~/.codex, ~/.gemini/config, ~/.pi/agent, ~/.agents)." >&2
  exit 1
fi
