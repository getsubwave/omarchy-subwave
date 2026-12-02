#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/data" "$tmp/home"
export XDG_DATA_HOME="$tmp/data"
export HOME="$tmp/home"
host_file="$XDG_DATA_HOME/omarchy-subwave/host.json"

# No CLI anywhere: the panel offers the install.
SUBWAVE_CLI="$tmp/bin/missing" "$root/subwave-host" status >"$tmp/out.json"
jq -e '. == {cli:false}' "$tmp/out.json" >/dev/null

# The desktop player's `subwave` link is never run as the CLI, wherever it sits:
# ~/.local/bin, PATH, or SUBWAVE_CLI.
mkdir -p "$tmp/opt/subwave-player/bin" "$tmp/desktop-bin" "$tmp/cli-bin" "$HOME/.local/bin"
cat >"$tmp/opt/subwave-player/bin/subwave-desktop" <<'SH'
#!/usr/bin/env bash
touch "${FAKE_DESKTOP_RAN:?}"
SH
cat >"$tmp/cli-bin/subwave" <<'SH'
#!/usr/bin/env bash
printf '%s\n' '{"schemaVersion":1,"installed":false}'
SH
chmod +x "$tmp/opt/subwave-player/bin/subwave-desktop" "$tmp/cli-bin/subwave"
ln -s "$tmp/opt/subwave-player/bin/subwave-desktop" "$HOME/.local/bin/subwave"
ln -s "$tmp/opt/subwave-player/bin/subwave-desktop" "$tmp/desktop-bin/subwave"
export FAKE_DESKTOP_RAN="$tmp/desktop.ran"
SUBWAVE_CLI="$HOME/.local/bin/subwave" "$root/subwave-host" status | jq -e '. == {cli:false}' >/dev/null
if [[ ! -x /usr/local/bin/subwave && ! -x /usr/bin/subwave ]]; then
  PATH="$tmp/desktop-bin:$PATH" "$root/subwave-host" status | jq -e '. == {cli:false}' >/dev/null
  if PATH="$tmp/desktop-bin:$PATH" "$root/subwave-host" start 2>/dev/null; then
    echo "start ran the desktop player" >&2
    exit 1
  fi
  # A real CLI later on PATH is found past the desktop link.
  PATH="$tmp/desktop-bin:$tmp/cli-bin:$PATH" "$root/subwave-host" status \
    | jq -e '.cli and (.outdated | not) and .installed == false' >/dev/null
fi
test ! -e "$FAKE_DESKTOP_RAN"
rm -rf "$HOME/.local/bin"

cat >"$tmp/bin/subwave" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${FAKE_CLI_ARGS:?}"
if [[ $* == "status --json" ]]; then cat "${FAKE_STATUS:?}"; fi
SH
cat >"$tmp/bin/xdg-terminal-exec" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$@" >"${FAKE_TERMINAL_ARGS:?}"
SH
cat >"$tmp/bin/uwsm-app" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$@" >"${FAKE_UWSM_ARGS:?}"
[[ $1 == -- ]] && shift
exec "$@"
SH
cat >"$tmp/bin/curl" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
output=
printf '%s\n' "$@" >"${FAKE_CURL_ARGS:?}"
while (($#)); do
  if [[ $1 == --output ]]; then output=$2; shift 2; else shift; fi
done
if [[ ${FAKE_CURL_EXIT:-0} != 0 ]]; then exit "$FAKE_CURL_EXIT"; fi
cp "${FAKE_CURL_BODY:?}" "$output"
SH
cat >"$tmp/bin/omarchy" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$@" >"${FAKE_OMARCHY_ARGS:?}"
SH
cat >"$tmp/bin/wl-copy" <<'SH'
#!/usr/bin/env bash
cat >"${FAKE_CLIPBOARD:?}"
SH
chmod +x "$tmp/bin/"*
export PATH="$tmp/bin:$PATH"
export SUBWAVE_CLI="$tmp/bin/subwave"
export FAKE_CLI_ARGS="$tmp/cli.args"
export FAKE_TERMINAL_ARGS="$tmp/terminal.args"
export FAKE_UWSM_ARGS="$tmp/uwsm.args"
export FAKE_CURL_ARGS="$tmp/curl.args"
export FAKE_OMARCHY_ARGS="$tmp/omarchy.args"
export FAKE_CLIPBOARD="$tmp/clipboard"
export FAKE_STATUS="$tmp/status.json"

wait_for() {
  for _ in $(seq 50); do [[ -s $1 ]] && return 0; sleep 0.1; done
  echo "timed out waiting for $1" >&2
  return 1
}

# A CLI from before `status --json` prints prose.
printf 'Stack\n  stack down\n' >"$FAKE_STATUS"
"$root/subwave-host" status >"$tmp/out.json"
jq -e '. == {cli:true,outdated:true}' "$tmp/out.json" >/dev/null

cat >"$FAKE_STATUS" <<'JSON'
{"schemaVersion":1,"installed":true,"home":"/home/me/subwave","docker":"ok","env":"prod","running":true,
 "services":{"caddy":"running","controller":"running","web":"restarting"},
 "urls":{"web":"http://localhost:7711","admin":"http://localhost:7711/admin"},
 "onAir":{"reachable":true,"needsSetup":false,"streamOnline":true,"listeners":2,"title":"Track\twith tab","artist":"Artist","album":"A","dj":"Frequency","show":null},
 "tunnel":{"mode":"quick","running":true,"url":"https://blue-sky.trycloudflare.com","saved":false,"savedUrl":null}}
JSON
"$root/subwave-host" status >"$tmp/out.json"
jq -e '
  .cli and (.outdated | not) and .installed and .running and .env == "prod"
  and .servicesUp == 2 and .servicesTotal == 3
  and .web == "http://localhost:7711"
  and .onAir.reachable and .onAir.streamOnline and .onAir.listeners == 2
  and .onAir.title == "Track with tab" and .onAir.show == ""
  and .tunnel.mode == "quick" and .tunnel.running and .tunnel.url == "https://blue-sky.trycloudflare.com"
  and (has("home") | not)
' "$tmp/out.json" >/dev/null
test "$(stat -c %a "$host_file")" = 600
"$root/subwave-host" cached | cmp - "$tmp/out.json"
test "$("$root/subwave-host" origin)" = http://localhost:7711

# The bar's probe goes to the local station and nowhere else.
cat >"$tmp/now.json" <<'JSON'
{"nowPlaying":{"title":"Track","artist":"Artist"},"dj":{"station":"Example","name":"Frequency"},"listeners":{"current":4},"streamOnline":true}
JSON
FAKE_CURL_BODY="$tmp/now.json" "$root/subwave-host" pulse >"$tmp/pulse.json"
jq -e '.online and .title == "Track" and .station == "Example" and .listeners == 4' "$tmp/pulse.json" >/dev/null
grep -Fx 'http://localhost:7711/api/now-playing' "$FAKE_CURL_ARGS" >/dev/null
FAKE_CURL_EXIT=7 "$root/subwave-host" pulse | jq -e '.online == false' >/dev/null
printf 'not json' >"$tmp/bad.json"
FAKE_CURL_BODY="$tmp/bad.json" "$root/subwave-host" pulse | jq -e '.online == false' >/dev/null

"$root/subwave-host" open admin
wait_for "$FAKE_OMARCHY_ARGS"
test "$(paste -sd' ' "$FAKE_OMARCHY_ARGS")" = "launch browser http://localhost:7711/admin"
if "$root/subwave-host" open nowhere 2>/dev/null; then echo "unknown page was accepted" >&2; exit 1; fi

# Whatever the status claims, only loopback and plain https addresses survive.
cat >"$FAKE_STATUS" <<'JSON'
{"schemaVersion":1,"installed":true,"docker":"ok","env":"prod","running":true,"services":"nope",
 "urls":{"web":"https://evil.example/$(id)"},"onAir":"nope",
 "tunnel":{"mode":"named","running":true,"url":"https://radio.example.com/;wl-copy"}}
JSON
"$root/subwave-host" status >"$tmp/out.json"
jq -e '.web == "" and .tunnel.url == "" and .servicesTotal == 0 and (.onAir.reachable | not)' "$tmp/out.json" >/dev/null
test "$("$root/subwave-host" origin)" = http://localhost:7700
printf '%s' '{"schemaVersion":1,"installed":true,"running":true,"urls":"nope"}' >"$FAKE_STATUS"
"$root/subwave-host" status | jq -e '(.outdated | not) and .installed and .web == ""' >/dev/null

# No install (or an uninstalled one whose .env is gone): the CLI answers with
# installed:false and nulls, or may leave fields out. Neither reads as outdated.
for payload in \
  '{"schemaVersion":1,"installed":false,"home":null,"env":null,"docker":"ok","running":false,"services":{},"urls":null,"onAir":null,"tunnel":null}' \
  '{"schemaVersion":1,"installed":false}' \
  '{"schemaVersion":1}'; do
  printf '%s' "$payload" >"$FAKE_STATUS"
  "$root/subwave-host" status | jq -e '
    .cli and (.outdated | not) and .installed == false and .running == false
    and .web == "" and .servicesTotal == 0 and .tunnel.running == false
  ' >/dev/null
done

# Actions that change the station run the CLI in a terminal.
for action in start stop tunnel setup; do
  rm -f "$FAKE_TERMINAL_ARGS"
  "$root/subwave-host" "$action"
  wait_for "$FAKE_TERMINAL_ARGS"
  sed -n 1,5p "$FAKE_TERMINAL_ARGS" | paste -sd' ' \
    | grep -Fx -- '--app-id=org.omarchy.terminal --title=SUB/WAVE -e bash -c' >/dev/null
  sed -n 6p "$FAKE_TERMINAL_ARGS" | grep -F "$tmp/bin/subwave $action" >/dev/null
  sed -n 1,2p "$FAKE_UWSM_ARGS" | paste -sd' ' | grep -Fx -- '-- xdg-terminal-exec' >/dev/null
done
rm -f "$FAKE_TERMINAL_ARGS"
"$root/subwave-host" install
wait_for "$FAKE_TERMINAL_ARGS"
sed -n 6p "$FAKE_TERMINAL_ARGS" | grep -Fx 'curl -fsSL https://cli.getsubwave.com | sh' >/dev/null
"$root/subwave-host" copy https://radio.example.com
test "$(cat "$FAKE_CLIPBOARD")" = https://radio.example.com
if "$root/subwave-host" copy 'https://radio.example.com/$(id)' 2>/dev/null; then
  echo "unsafe clipboard value was accepted" >&2
  exit 1
fi

if SUBWAVE_CLI="$tmp/bin/missing" "$root/subwave-host" start 2>/dev/null; then
  echo "start without a CLI succeeded" >&2
  exit 1
fi

echo "subwave-host tests passed"
