#!/usr/bin/env bash
# Tests for bin/agent-tabs: run `bash bin/agent-tabs.test.sh`. Needs tmux.
# Everything happens in a temp folder and on a tmux server of its own; `claude` and `wt.exe` are fakes.
set -euo pipefail

here="$(cd "$(dirname -- "$0")" && pwd)"
work="$(mktemp -d)"
sock="agent-tabs-test-$$"
export AGENT_TABS_CLAUDE_DIR="$work/claude"
export AGENT_TABS_STATE_DIR="$work/state"
export AGENT_TABS_TMUX_SOCKET="$sock"
export FAKE_LOG="$work/log"
unset TMUX WSL_DISTRO_NAME
t() { tmux -L "$sock" "$@"; }
trap 't kill-server 2>/dev/null || true; rm -rf -- "$work"' EXIT

fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
# until_true <seconds> <test>: wait for something another process does.
until_true() {
  local n=0
  until eval "$2"; do
    n=$((n + 1))
    [ "$n" -gt $(($1 * 10)) ] && return 1
    sleep 0.1
  done
}
# field <snapshot> <python expression over d>: read one value from a snapshot.
field() { python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(eval(sys.argv[2]))' "$1" "$2"; }

mkdir -p "$work/bin" "$work/proj a" "$work/projb" "$work/moved" "$AGENT_TABS_CLAUDE_DIR/sessions" \
  "$AGENT_TABS_CLAUDE_DIR/projects/-a" "$AGENT_TABS_CLAUDE_DIR/projects/-b"
: > "$FAKE_LOG"

# register <pid> <chat id> <folder>: what Claude Code writes for a running session.
# The start time is read after the name in brackets, which may hold spaces ("tmux: server",
# a pane's process just before it becomes its command).
register() {
  printf '{"pid": %s, "sessionId": "%s", "cwd": "%s", "procStart": "%s", "name": "chat %s"}\n' \
    "$1" "$2" "$3" "$(sed 's/.*) //' "/proc/$1/stat" | awk '{print $20}')" "$2" > "$AGENT_TABS_CLAUDE_DIR/sessions/$1.json"
}
export -f register

# The fake claude: logs where it was started and with what, registers itself, and stays running.
# The chat "big" first asks the summary-or-full question, as a long chat does.
cat > "$work/bin/claude" <<'EOF'
#!/usr/bin/env bash
id="$2"
if [ "$id" = big ]; then
  printf '  This session is 3d old.\n  ❯ 1. Resume from summary (instant, recommended)\n    2. Resume full session as-is\n'
  read -r _
  echo "summary $id" >> "$FAKE_LOG"
fi
echo "start $PWD $*" >> "$FAKE_LOG"
register "$$" "$id" "$PWD"
exec sleep 300
EOF
cat > "$work/bin/wt.exe" <<'EOF'
#!/usr/bin/env bash
echo "tab $*" >> "$FAKE_LOG"
EOF
chmod +x "$work/bin/claude" "$work/bin/wt.exe"
# New panes get a plain bash, not the login shell with its own PATH and prompt.
echo 'set -g default-command "bash --norc --noprofile"' > "$work/tmux.conf"
export PATH="$work/bin:$PATH"

# --- save ---------------------------------------------------------------------------------------
python3 -I "$here/agent-tabs" save > "$work/out" 2>&1 || true
check "save without a tmux server writes nothing" '[ ! -d "$AGENT_TABS_STATE_DIR" ] && grep -q "nothing saved" "$work/out"'

# Two sessions: alpha has two chats (the second started in a folder it later left), beta has one
# chat and one plain shell. A chat outside tmux and a record of a dead process are there too.
t -f /dev/null new-session -d -s alpha -x 200 -y 50 -c "$work/proj a" "sleep 300"
t split-window -h -t alpha -c "$work/moved" "sleep 300"
t new-session -d -s beta -x 200 -y 50 -c "$work/projb" "sleep 300"
t split-window -h -t beta "sleep 300"
t set-option -t alpha @tab_title "alpha / one"
t set-option -t alpha @tab_color "#2B5278"
pid_of() { t display-message -p -t "$1" '#{pane_pid}'; }
register "$(pid_of alpha.0)" one "$work/proj a"
register "$(pid_of alpha.1)" big "$work/moved"
register "$(pid_of beta.0)" three "$work/projb"
register "$$" outside "$work"
echo '{"pid": 999999999, "sessionId": "dead", "cwd": "/"}' > "$AGENT_TABS_CLAUDE_DIR/sessions/999999999.json"
echo "not json" > "$AGENT_TABS_CLAUDE_DIR/sessions/broken.json"
printf '{"type":"x"}\n{"cwd":"%s","type":"user"}\n' "$work/proj a" > "$AGENT_TABS_CLAUDE_DIR/projects/-a/big.jsonl"

python3 -I "$here/agent-tabs" save > "$work/out"
snap="$(ls "$AGENT_TABS_STATE_DIR"/*.json 2>/dev/null || true)"
if [ -z "$snap" ]; then
  # Nothing else can be checked without a snapshot: show what the tool saw.
  echo "FAIL save wrote no snapshot"
  cat "$work/out"
  t display-message -p 'server #{start_time}-#{pid}' || true
  t list-panes -a -F '#{session_name} #{pane_id} #{pane_pid} #{pane_dead}' || true
  head -n 5 "$AGENT_TABS_CLAUDE_DIR"/sessions/*.json || true
  exit 1
fi
check "save writes one snapshot and says so" '[ "$(ls "$AGENT_TABS_STATE_DIR" | wc -l)" = 1 ] && grep -q "saved 2 tabs, 3 chats" "$work/out"'
check "tabs carry the session, title and color" '[ "$(field "$snap" "[(t[\"session\"], t[\"title\"], t[\"color\"]) for t in d[\"tabs\"]]")" = "[('"'"'alpha'"'"', '"'"'alpha / one'"'"', '"'"'#2B5278'"'"'), ('"'"'beta'"'"', '"'"'beta'"'"', '"'"''"'"')]" ]'
check "panes are saved left to right" '[ "$(field "$snap" "[p[\"chat\"] for t in d[\"tabs\"] for p in t[\"panes\"]]")" = "['"'"'one'"'"', '"'"'big'"'"', '"'"'three'"'"']" ]'
check "a chat is saved with the folder it was started in, not where it is now" '[ "$(field "$snap" "d[\"tabs\"][0][\"panes\"][1][\"dir\"]")" = "$work/proj a" ]'
check "a chat outside tmux, a dead one and a broken record are left out" '! grep -q -e outside -e dead "$snap"'

rm "$AGENT_TABS_CLAUDE_DIR"/sessions/*.json
python3 -I "$here/agent-tabs" save --quiet > "$work/out"
check "save with no chats running keeps the last snapshot and is quiet" '[ "$(field "$snap" "len(d[\"tabs\"])")" = 2 ] && [ ! -s "$work/out" ]'

# --- open after a restart -----------------------------------------------------------------------
t kill-server
until_true 5 '! t has-session 2>/dev/null' || true
t -f "$work/tmux.conf" new-session -d -s later -x 200 -y 50 -c "$work/projb" "sleep 300"
register "$(pid_of later.0)" later "$work/projb"
python3 -I "$here/agent-tabs" save --quiet
check "a save on the new tmux server is a second snapshot" '[ "$(ls "$AGENT_TABS_STATE_DIR" | wc -l)" = 2 ]'
check "list shows the earlier server's tabs, all to resume" '[ "$(python3 -I "$here/agent-tabs" list | grep -c "to resume")" = 3 ]'

python3 -I "$here/agent-tabs" open --wait 20 > "$work/out" 2>&1
until_true 10 '[ "$(grep -c "^start" "$FAKE_LOG")" = 3 ]' || true
check "open resumes each chat in its own folder" 'grep -qx "start $work/proj a --resume one" "$FAKE_LOG" && grep -qx "start $work/proj a --resume big" "$FAKE_LOG" && grep -qx "start $work/projb --resume three" "$FAKE_LOG"'
check "open rebuilds the sessions with their panes" '[ "$(t list-panes -t alpha | wc -l)" = 2 ] && [ "$(t list-panes -t beta | wc -l)" = 1 ]'
check "open puts the title and color back on the session" '[ "$(t show-options -t alpha -qv @tab_title)" = "alpha / one" ] && [ "$(t show-options -t alpha -qv @tab_color)" = "#2B5278" ]'
check "open takes the summary for a long chat" 'grep -qx "summary big" "$FAKE_LOG" && grep -q "resumed from a summary: alpha / one: chat big" "$work/out"'
check "open starts one terminal tab per session, titled and colored" '[ "$(grep -c "^tab" "$FAKE_LOG")" = 2 ] && grep -q "^tab -w 0 new-tab --title alpha / one --tabColor #2B5278 --suppressApplicationTitle wsl.exe --exec tmux -L $sock attach -t =alpha$" "$FAKE_LOG" && grep -q "^tab -w 0 new-tab --title beta --suppressApplicationTitle wsl.exe --exec tmux -L $sock attach -t =beta$" "$FAKE_LOG"'

: > "$FAKE_LOG"
python3 -I "$here/agent-tabs" open --no-tabs --wait 0 > "$work/out" 2>&1
check "open a second time starts nothing" 'grep -q "started 0 chats" "$work/out" && [ ! -s "$FAKE_LOG" ] && [ "$(t list-panes -t alpha | wc -l)" = 2 ]'

# One chat of alpha has exited: only that one comes back, as a pane beside the other.
kill "$(grep -l '"sessionId": "one"' "$AGENT_TABS_CLAUDE_DIR"/sessions/*.json | xargs -n1 basename | cut -d. -f1)"
until_true 5 '[ "$(t list-panes -t alpha -F "#{pane_current_command}" | grep -c sleep)" = 1 ]' || true
python3 -I "$here/agent-tabs" open --no-tabs --no-summary > "$work/out" 2>&1
until_true 10 'grep -q "^start" "$FAKE_LOG"' || true
check "open brings back only the chat that is gone" 'grep -q "started 1 chats" "$work/out" && [ "$(cat "$FAKE_LOG")" = "start $work/proj a --resume one" ]'

check "snapshots lists both and marks this server's" '[ "$(python3 -I "$here/agent-tabs" snapshots | wc -l)" = 2 ] && [ "$(python3 -I "$here/agent-tabs" snapshots | grep -c "this tmux server")" = 1 ]'
check "open of a named snapshot that is missing fails" '! python3 -I "$here/agent-tabs" open nope.json > /dev/null 2>&1'

[ "$fails" = 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
