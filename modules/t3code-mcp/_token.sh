# Usage: t3code-mcp-token
# Signs in to T3 Code's MCP server as a full-access OAuth client without a browser: it mints a
# short pairing code on the server host over SSH, spends it on the approval API, and stores the
# 30-day access token in sops. Run it from the repository root.
# Expects: origin, sshHost, sshPort, label.

secretsFile=secrets/secrets.yaml
secretKey='["T3_MCP_TOKEN"]'
if [ ! -f "$secretsFile" ]; then
  echo "Run this from the repository root: $secretsFile not found." >&2
  exit 1
fi

b64url() { basenc --base64url | tr -d '=\n'; }

# The redirect is never contacted: the approval API returns it instead of redirecting.
redirect=http://127.0.0.1:1/t3code-mcp-token
resource="$origin/mcp"

clientId=$(jq -n --arg label "$label" --arg redirect "$redirect" \
  '{client_name: $label, redirect_uris: [$redirect]}' |
  curl -fsS -H 'Content-Type: application/json' --data-binary @- "$origin/oauth/mcp/register" |
  jq -er .client_id)

verifier=$(openssl rand 48 | b64url)
challenge=$(printf %s "$verifier" | openssl dgst -sha256 -binary | b64url)
state=$(openssl rand 12 | b64url)

# A full-access client needs a code that holds every scope T3 Code grants it.
# The remote shell expands ~.
# shellcheck disable=SC2088
pairingCode=$(ssh -T -o LogLevel=ERROR -p "$sshPort" "$sshHost" \
  t3 auth pairing create --base-dir '~/.t3' --ttl 2m --label "$label-approval" \
  --scope orchestration:read --scope orchestration:operate \
  --scope settings:write --scope source-control:write --json |
  jq -er .credential)

redirectTo=$(jq -n --arg client "$clientId" --arg redirect "$redirect" \
  --arg challenge "$challenge" --arg state "$state" --arg resource "$resource" \
  --arg code "$pairingCode" '{
    authorization: {response_type: "code", client_id: $client, redirect_uri: $redirect,
      code_challenge: $challenge, code_challenge_method: "S256", state: $state,
      resource: $resource},
    decision: {_tag: "pairing-code", access: "full-access", code: $code}
  }' |
  curl -fsS -H 'Content-Type: application/json' --data-binary @- \
    "$origin/oauth/mcp/decision" |
  jq -er .redirectTo)

query() { jq -rn --arg url "$redirectTo" --arg key "$1" \
  '$url | capture("[?&]" + $key + "=(?<v>[^&#]*)").v // "" | @text'; }
if [ "$(query state)" != "$state" ]; then
  echo "The approval answered with another OAuth state; giving up." >&2
  exit 1
fi
authCode=$(query code)
if [ -z "$authCode" ]; then
  echo "The approval returned no code: $(query error)" >&2
  exit 1
fi

token=$(jq -rn --arg code "$authCode" --arg redirect "$redirect" --arg client "$clientId" \
  --arg verifier "$verifier" --arg resource "$resource" \
  '"grant_type=authorization_code&code=\($code|@uri)&redirect_uri=\($redirect|@uri)" +
   "&client_id=\($client|@uri)&code_verifier=\($verifier|@uri)&resource=\($resource|@uri)"' |
  curl -fsS -H 'Accept: application/json' --data-binary @- "$origin/oauth/mcp/token")

# Check that the token opens an MCP session before replacing the stored one.
jq -n '{jsonrpc: "2.0", id: 1, method: "initialize", params: {protocolVersion: "2025-06-18",
  capabilities: {}, clientInfo: {name: "t3code-mcp-token", version: "1"}}}' |
  curl -fsS -o /dev/null -H "Authorization: Bearer $(jq -r .access_token <<<"$token")" \
    -H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream' \
    --data-binary @- "$resource"

# sops expects a JSON-encoded value; stdin keeps the token out of process listings.
jq .access_token <<<"$token" | run0 sops-easy set --value-stdin "$secretsFile" "$secretKey"
run0 chown "$(id -u):$(id -g)" "$secretsFile"

expires=$(date -d "@$(($(date +%s) + $(jq -r .expires_in <<<"$token")))" '+%Y-%m-%d %H:%M')
echo "Wrote a full-access T3 Code MCP token to $secretsFile under $secretKey."
echo "It expires $expires. Commit it and deploy the agent hosts."
