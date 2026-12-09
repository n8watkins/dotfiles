#!/usr/bin/env bash
# Tests permission-sound.sh with a stand-in powershell.exe: it must call it once
# with no window-opening flags, do nothing when switched off or outside WSL,
# always exit 0, and return without waiting for the sound.
set -u
here="$(cd "$(dirname "$0")" && pwd)"
hook="$here/permission-sound.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: expected '$3', got '$2'"; fail=1; fi; }

mkdir -p "$tmp/bin" "$tmp/empty"
cat >"$tmp/bin/powershell.exe" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$CALLS"
sleep 2
EOF
chmod +x "$tmp/bin/powershell.exe"
export CALLS="$tmp/calls"
wait_calls() { for _ in $(seq 1 50); do [ -s "$CALLS" ] && return 0; sleep 0.1; done; return 1; }

# 1. A prompt plays the sound once, and the hook does not wait for it.
: >"$CALLS"
start=$(date +%s%N)
printf '{"hook_event_name":"Notification"}' | PATH="$tmp/bin:/usr/bin:/bin" bash "$hook"
code=$?
elapsed_ms=$(( ($(date +%s%N) - start) / 1000000 ))
check "exit code with a sound" "$code" "0"
wait_calls
check "one call" "$(wc -l <"$CALLS" | tr -d ' ')" "1"
check "no profile, not interactive" "$(grep -c -- '-NoProfile -NonInteractive' "$CALLS")" "1"
check "returns before the sound ends" "$([ "$elapsed_ms" -lt 1500 ] && echo yes || echo "no ($elapsed_ms ms)")" "yes"

# 2. Switched off: no call.
: >"$CALLS"
printf '{}' | AGENT_PERMISSION_SOUND=off PATH="$tmp/bin:/usr/bin:/bin" bash "$hook"
check "exit code when off" "$?" "0"
sleep 0.3
check "no call when off" "$(wc -l <"$CALLS" | tr -d ' ')" "0"

# 3. No powershell.exe (not WSL): no error.
printf '{}' | PATH="$tmp/empty:/usr/bin:/bin" bash "$hook"
check "exit code without powershell.exe" "$?" "0"

# 4. No stdin at all.
PATH="$tmp/bin:/usr/bin:/bin" bash "$hook" </dev/null
check "exit code with empty stdin" "$?" "0"

exit "$fail"
