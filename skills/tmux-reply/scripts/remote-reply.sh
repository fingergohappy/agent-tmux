#!/usr/bin/env bash
# remote-reply.sh - Knock back on a remote dispatcher's tmux pane over SSH after
# appending a "## Report" section to the channel document on that host.
# Usage: remote-reply.sh <dispatcher_host> <dispatcher_pane_id> <doc_path> <status>
#   dispatcher_host     SSH alias/host of the machine holding the document and dispatcher pane
#   dispatcher_pane_id  %5 | 5 | session:window.pane (on <dispatcher_host>)
#   doc_path            channel document path on <dispatcher_host>, with your "## Report" appended
#   status              required one line: "DONE: ..." | "BLOCKED: ..." | "QUESTION: ..."
#
# Does not depend on any hardcoded skill path on <dispatcher_host>; only bash + tmux are needed there.

set -euo pipefail

usage() {
  sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'
}

sh_quote() {
  printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"
}

if (( $# == 1 )) && { [[ "$1" == "-h" ]] || [[ "$1" == "--help" ]]; }; then
  usage
  exit 0
fi

if (( $# != 4 )); then
  usage >&2
  exit 2
fi

DISPATCHER_HOST="$1"
TARGET_ARG="$2"
DOC_ARG="$3"
STATUS="$4"

HOST_RE='^[A-Za-z0-9._@-]+$'
if [[ ! "$DISPATCHER_HOST" =~ $HOST_RE ]]; then
  echo "Error: invalid dispatcher_host '$DISPATCHER_HOST' (expected SSH alias/host matching $HOST_RE)." >&2
  exit 1
fi

# A bare number is shorthand for a pane id; anything else (%5, dev:1.2) passes through.
if [[ "$TARGET_ARG" =~ ^[0-9]+$ ]]; then
  TARGET_ARG="%${TARGET_ARG}"
fi

STATUS="$(printf '%s' "$STATUS" | tr '\n\r\t' '   ')"
case "$STATUS" in
  DONE:*|BLOCKED:*|QUESTION:*) ;;
  *)
    echo "Error: status must start with 'DONE:', 'BLOCKED:' or 'QUESTION:' (got: $STATUS)." >&2
    echo "That prefix is how the dispatcher decides its next move without opening the document." >&2
    exit 1
    ;;
esac
if (( ${#STATUS} > 160 )); then
  STATUS="${STATUS:0:160}..."
fi

LOCAL_HOST="$(hostname -s 2>/dev/null || hostname)"
SENDER_PANE="${TMUX_PANE:-}"
SENDER_LABEL="${LOCAL_HOST}${SENDER_PANE:+ tmux pane $SENDER_PANE}"
BUF="remote-reply-$$"

ssh -o BatchMode=yes -o ConnectTimeout=10 "$DISPATCHER_HOST" \
  "bash -s -- $(sh_quote "$TARGET_ARG") $(sh_quote "$DOC_ARG") $(sh_quote "$STATUS") $(sh_quote "$SENDER_LABEL") $(sh_quote "$BUF") $(sh_quote "$DISPATCHER_HOST")" <<'REMOTE_REPLY'
set -euo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:$PATH"

TARGET_ARG="$1"
DOC_ARG="$2"
STATUS="$3"
SENDER_LABEL="$4"
BUF="$5"
DISPATCHER_HOST="$6"

if ! command -v tmux >/dev/null 2>&1; then
  echo "Error: tmux not found on ${DISPATCHER_HOST} (searched PATH=$PATH)." >&2
  exit 1
fi

if [[ ! -f "$DOC_ARG" ]]; then
  echo "Error: channel document '${DOC_ARG}' not found on ${DISPATCHER_HOST}." >&2
  echo "remote-reply sends a document path on ${DISPATCHER_HOST}, not report text: append your report to that remote document first." >&2
  exit 1
fi

if command -v realpath >/dev/null 2>&1; then
  DOC="$(realpath "$DOC_ARG")"
else
  DOC="$(cd "$(dirname "$DOC_ARG")" && pwd -P)/$(basename "$DOC_ARG")"
fi

LAST_HEADING="$(grep -E '^##[[:space:]]+' "$DOC" | tail -n 1 || true)"
if ! printf '%s' "$LAST_HEADING" | grep -qiE '^##[[:space:]]+(report|回报)'; then
  echo "Error: the last section of '${DISPATCHER_HOST}:${DOC}' is not a report section${LAST_HEADING:+ (found: $LAST_HEADING)}." >&2
  echo "Append your report to the end of that remote document as '## Report — ${SENDER_LABEL} → ${DISPATCHER_HOST} ${TARGET_ARG} — <timestamp>', then reply." >&2
  exit 1
fi

die_no_pane() {
  echo "Error: pane '${TARGET_ARG}' no longer exists on ${DISPATCHER_HOST} -- the dispatcher may have closed it." >&2
  echo "Your report is still safely saved in '${DISPATCHER_HOST}:${DOC}'; tell your own user where it is." >&2
  echo "Available panes on ${DISPATCHER_HOST}:" >&2
  tmux list-panes -a -F '  #{pane_id}  #{session_name}:#{window_name}  #{pane_current_command}  #{pane_current_path}' >&2 || true
  exit 1
}

# Validate with list-panes, not display-message: for an unknown target display-message
# exits 0 and prints nothing, leaving TARGET empty (which tmux treats as the active pane).
tmux list-panes -t "$TARGET_ARG" >/dev/null 2>&1 || die_no_pane
TARGET="$(tmux display-message -p -t "$TARGET_ARG" '#{pane_id}' 2>/dev/null || true)"
[[ -n "$TARGET" ]] || die_no_pane
tmux list-panes -a -F '#{pane_id}' | grep -qxF "$TARGET" || die_no_pane

FOOTER="[reply from ${SENDER_LABEL}, re: the task you dispatched. The status line above is the outcome; the evidence behind it is the last \"## Report\" section of that document.]"

{
  printf '%s\n' "$STATUS"
  printf 'Report in: %s\n' "$DOC"
  printf '\n%s\n' "$FOOTER"
} | tmux load-buffer -b "$BUF" -
tmux paste-buffer -p -r -b "$BUF" -t "$TARGET"
tmux delete-buffer -b "$BUF" 2>/dev/null || true

# Enter has to be its own command: TUI agents read paste and submit as distinct events.
sleep 0.5
tmux send-keys -t "$TARGET" Enter

sleep 1
echo "Replied to ${DISPATCHER_HOST} ${TARGET}: ${STATUS}"
echo "Report in: ${DISPATCHER_HOST}:${DOC}"
echo "--- last lines of ${DISPATCHER_HOST} ${TARGET} ---"
tmux capture-pane -p -t "$TARGET" | awk 'NF' | tail -n 6
REMOTE_REPLY
