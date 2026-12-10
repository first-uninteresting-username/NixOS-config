# Notifies through ntfy when an OAuth sign-in of an outside MCP agent (subject `mcp-client`) is
# about to expire or has expired. A sign-in that a newer one with the same label has replaced
# stays quiet, and so does one revoked before its expiry.
# Expects: ntfyUrl, ntfyTopic, ntfyTokenPath, warnDays.

stateDir="${XDG_STATE_HOME:-$HOME/.local/state}/t3code"
state="$stateDir/mcp-sign-ins.json"
mkdir -p "$stateDir"
[ -s "$state" ] || echo '{}' > "$state"

sessions=$(t3 auth session list --base-dir "$HOME/.t3" --json)
now=$(date +%s)

# Previous state: {id: {label, expires, warned, expired}}. Sessions missing from the list keep
# their entry until they are handled, then drop out.
result=$(jq -n --argjson now "$now" --argjson warn "$((warnDays * 86400))" \
  --argjson sessions "$sessions" --slurpfile prev "$state" '
  ($prev[0]) as $prev
  | [$sessions[] | select(.subject == "mcp-client")
      | {id: .sessionId, label: (.client.label // "an MCP client"),
         expires: (.expiresAt | sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601)}] as $current
  | ($current | map({key: .id, value: .}) | from_entries) as $byId
  | (($prev | to_entries | map(.value + {id: .key}))
      + ($current | map(select($prev[.id] == null)))) as $all
  | [$all[] | . + ($byId[.id] // {}) + {listed: ($byId[.id] != null)}] as $all
  | def renewed($s): any($current[]; .label == $s.label and .expires > $s.expires);
    [$all[]
      | . as $s
      | if renewed($s) then . + {warned: true, expired: true}
        elif .expires <= $now and (.expired | not) then
          . + {expired: true, warned: true, notify: "expired"}
        elif .listed and .expires > $now and .expires - $now < $warn and (.warned | not) then
          . + {warned: true, notify: "expiring"}
        else . end] as $all
  | {notify: [$all[] | select(.notify) | {label, expires, notify}],
     state: ($all | map(select(.listed)) | map({key: .id,
       value: {label, expires, warned: (.warned // false), expired: (.expired // false)}})
       | from_entries)}')

jq -c '.notify[]' <<<"$result" | while read -r item; do
  label=$(jq -r .label <<<"$item")
  when=$(date -d "@$(jq -r .expires <<<"$item")" '+%a %d %b %H:%M')
  if [ "$(jq -r .notify <<<"$item")" = expired ]; then
    title="T3 Code MCP sign-in expired"
    message="$label lost access to T3 Code on $when. Renew it: nix run .#t3code-mcp-token (or sign that agent in again)."
    priority=4
  else
    title="T3 Code MCP sign-in expires soon"
    message="$label loses access to T3 Code on $when. Renew it: nix run .#t3code-mcp-token (or sign that agent in again)."
    priority=3
  fi
  curl -fsS -o /dev/null -H "Authorization: Bearer $(cat "$ntfyTokenPath")" \
    -H "Title: $title" -H "Priority: $priority" -H "Tags: key" \
    -d "$message" "$ntfyUrl/$ntfyTopic"
done

jq '.state' <<<"$result" > "$state.tmp"
mv "$state.tmp" "$state"
