#!/usr/bin/env bash
# remote-dispatch.sh - Point an agent in a remote tmux pane (over SSH) at a local task document.
# Usage: remote-dispatch.sh [--reply-host <ssh_host>] [--no-check-return] <remote_host> <remote_pane_id> <doc_path> [headline]
#   --reply-host <ssh_host>  SSH alias the remote host uses to connect back to this machine
#                            (or set REMOTE_DISPATCH_REPLY_HOST). Required so the remote agent
#                            can read the doc and knock back cleanly.
#   --no-check-return        Skip verifying that <remote_host> can SSH back to <reply_host>.
#   remote_host              SSH host/alias of the machine running the target tmux pane
#   remote_pane_id           %213 | 213 | session:window.pane (on <remote_host>)
#   doc_path                 channel document on THIS machine (normally docs/tmux-channel/<name>.md)
#   headline                 optional one line shown in the remote pane; the document carries the rest
#
# Only one copy of the channel document exists, on this (dispatcher) machine.
# Only the pointer travels over SSH into the remote tmux pane.

set -euo pipefail

usage() {
  sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'
}

sh_quote() {
  printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"
}

REPLY_HOST="${REMOTE_DISPATCH_REPLY_HOST:-}"
CHECK_RETURN=1
POSITIONAL=()

while (( $# > 0 )); do
  case "$1" in
    --reply-host)
      if (( $# < 2 )); then
        echo "Error: --reply-host requires an SSH host alias." >&2
        exit 2
      fi
      REPLY_HOST="$2"
      shift 2
      ;;
    --reply-host=*)
      REPLY_HOST="${1#--reply-host=}"
      shift
      ;;
    --no-check-return)
      CHECK_RETURN=0
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    --)
      shift
      while (( $# > 0 )); do
        POSITIONAL+=("$1")
        shift
      done
      ;;
    -*)
      echo "Error: unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
    *)
      POSITIONAL+=("$1")
      shift
      ;;
  esac
done

if (( ${#POSITIONAL[@]} < 3 )); then
  usage >&2
  exit 2
fi

REMOTE_HOST="${POSITIONAL[0]}"
TARGET_ARG="${POSITIONAL[1]}"
DOC_ARG="${POSITIONAL[2]}"
HEADLINE="${POSITIONAL[3]:-}"

if [[ -z "$REPLY_HOST" ]]; then
  echo "Error: --reply-host <ssh_host> (or REMOTE_DISPATCH_REPLY_HOST) is required." >&2
  echo "hostname -s often differs from the SSH alias the remote host uses to connect back (e.g. devbox, worker, mac)." >&2
  exit 1
fi

HOST_RE='^[A-Za-z0-9._@-]+$'
if [[ ! "$REMOTE_HOST" =~ $HOST_RE ]]; then
  echo "Error: invalid remote_host '$REMOTE_HOST' (expected SSH alias/host matching $HOST_RE)." >&2
  exit 1
fi
if [[ ! "$REPLY_HOST" =~ $HOST_RE ]]; then
  echo "Error: invalid reply host '$REPLY_HOST' (expected SSH alias/host matching $HOST_RE)." >&2
  exit 1
fi

# A bare number is shorthand for a pane id; anything else (%213, dev:1.2) passes through.
if [[ "$TARGET_ARG" =~ ^[0-9]+$ ]]; then
  TARGET_ARG="%${TARGET_ARG}"
fi

# The third argument is a path on THIS machine, never task text.
if [[ ! -f "$DOC_ARG" ]]; then
  echo "Error: task document '$DOC_ARG' not found on this machine." >&2
  echo "remote-dispatch sends a document path, not task text: write the brief to docs/tmux-channel/<name>.md first, then pass that path." >&2
  exit 1
fi
if [[ ! -s "$DOC_ARG" ]]; then
  echo "Error: task document '$DOC_ARG' is empty -- write the task into it first." >&2
  exit 1
fi

if command -v realpath >/dev/null 2>&1; then
  DOC="$(realpath "$DOC_ARG")"
else
  DOC="$(cd "$(dirname "$DOC_ARG")" && pwd -P)/$(basename "$DOC_ARG")"
fi

case "$DOC" in
  */docs/tmux-channel/*) ;;
  *) echo "Warning: '$DOC' is outside docs/tmux-channel/ -- the exchange will not be found where the other agent expects the channel to live." >&2 ;;
esac

# Collapse headline to a single short line so the document stays the single source of truth.
if [[ -n "$HEADLINE" ]]; then
  HEADLINE="$(printf '%s' "$HEADLINE" | tr '\n\r\t' '   ')"
  if (( ${#HEADLINE} > 160 )); then
    HEADLINE="${HEADLINE:0:160}..."
  fi
fi

# SSH Call 1: validate remote tmux, target pane id, and (optionally) return SSH alias.
TARGET="$(ssh -o BatchMode=yes -o ConnectTimeout=10 "$REMOTE_HOST" \
  "bash -s -- $(sh_quote "$TARGET_ARG") $(sh_quote "$REPLY_HOST") $(sh_quote "$CHECK_RETURN")" <<'REMOTE_VALIDATE'
set -euo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:$PATH"

TARGET_ARG="$1"
REPLY_HOST="$2"
CHECK_RETURN="$3"

if ! command -v tmux >/dev/null 2>&1; then
  echo "Error: tmux not found on remote host (searched PATH=$PATH)." >&2
  exit 1
fi

die_no_pane() {
  echo "Error: pane '$TARGET_ARG' not found on remote host." >&2
  echo "Available panes:" >&2
  tmux list-panes -a -F '  #{pane_id}  #{session_name}:#{window_name}  #{pane_current_command}  #{pane_current_path}' >&2 || true
  exit 1
}

# Validate with list-panes, not display-message: for an unknown target display-message
# exits 0 and prints nothing, leaving TARGET empty (which tmux treats as the active pane).
tmux list-panes -t "$TARGET_ARG" >/dev/null 2>&1 || die_no_pane
TARGET="$(tmux display-message -p -t "$TARGET_ARG" '#{pane_id}' 2>/dev/null || true)"
[[ -n "$TARGET" ]] || die_no_pane
tmux list-panes -a -F '#{pane_id}' | grep -qxF "$TARGET" || die_no_pane

if [[ "$CHECK_RETURN" == "1" ]]; then
  if ! ssh -n -o BatchMode=yes -o ConnectTimeout=5 "$REPLY_HOST" true </dev/null >/dev/null 2>&1; then
    echo "Error: remote host cannot SSH back to '$REPLY_HOST' (BatchMode)." >&2
    echo "Check --reply-host alias on the remote host's ~/.ssh/config, or pass --no-check-return to skip." >&2
    exit 1
  fi
fi

printf '%s\n' "$TARGET"
REMOTE_VALIDATE
)"

if [[ -z "$TARGET" ]]; then
  echo "Error: failed to resolve remote pane '$TARGET_ARG' on '$REMOTE_HOST'." >&2
  exit 1
fi

SENDER="${TMUX_PANE:-}"
DOC_SH="$(sh_quote "$DOC")"
if [[ -n "$SENDER" ]]; then
  FOOTER="[dispatched from ${REPLY_HOST} tmux pane ${SENDER}. That document lives on ${REPLY_HOST}, not on this machine -- read it via: ssh ${REPLY_HOST} \"cat ${DOC_SH}\". When you finish, get blocked, or need a decision, append a \"## Report\" section to that remote document and notify ${REPLY_HOST} ${SENDER} using your tmux-reply skill (its remote-reply.sh; on an older install that is the remote-reply skill), whose status line must start with DONE:, BLOCKED: or QUESTION:.]"
else
  FOOTER="[dispatched from ${REPLY_HOST} outside tmux. That document lives on ${REPLY_HOST}, not on this machine -- read it via: ssh ${REPLY_HOST} \"cat ${DOC_SH}\"; no reply channel available.]"
fi

# SSH Call 2: paste pointer via bracketed paste, send Enter separately, and capture receipt.
BUF="remote-dispatch-$$"
REMOTE_SEND_SCRIPT='
set -euo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:$PATH"
BUF="$1"
TARGET="$2"
tmux load-buffer -b "$BUF" -
tmux paste-buffer -p -r -b "$BUF" -t "$TARGET"
tmux delete-buffer -b "$BUF" 2>/dev/null || true
sleep 0.5
tmux send-keys -t "$TARGET" Enter
sleep 1
tmux capture-pane -p -t "$TARGET" | awk "NF" | tail -n 6
'

RECEIPT="$({
  printf 'Task document: %s:%s\n' "$REPLY_HOST" "$DOC"
  if [[ -n "$HEADLINE" ]]; then printf '%s\n' "$HEADLINE"; fi
  printf '\n%s\n' "$FOOTER"
} | ssh -o BatchMode=yes -o ConnectTimeout=10 "$REMOTE_HOST" \
  "bash -c $(sh_quote "$REMOTE_SEND_SCRIPT") _ $(sh_quote "$BUF") $(sh_quote "$TARGET")")"

echo "Dispatched to ${REMOTE_HOST} ${TARGET}${SENDER:+ (reply channel: $REPLY_HOST $SENDER)}."
echo "Task document: ${REPLY_HOST}:${DOC}"
echo "--- last lines of ${REMOTE_HOST} ${TARGET} ---"
if [[ -n "$RECEIPT" ]]; then
  printf '%s\n' "$RECEIPT"
fi
