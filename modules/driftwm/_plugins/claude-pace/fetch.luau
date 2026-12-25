--!nonstrict
-- Reads Claude Code's OAuth login and publishes the subscription usage as the states
-- "usage" and "error". Port of client.js in the claude-pace GNOME extension.

local USAGE_URL = "https://api.anthropic.com/api/oauth/usage"
local TOKEN_URL = "https://platform.claude.com/v1/oauth/token"
-- Claude Code's public OAuth client.
local CLIENT_ID = "9d1c250a-e61b-44d9-88ed-5944d1962f5e"
local BETA = "anthropic-beta: oauth-2025-04-20"
-- The usage endpoint rate-limits requests that do not look like Claude Code.
local USAGE_AGENT = "User-Agent: claude-cli/2.1.281 (external, cli)"
local REFRESH_AGENT = "User-Agent: claude-cli/1.0"
local REFRESH_MARGIN_MS = 5 * 60 * 1000
local FETCH_INTERVAL_MS = 5 * 60 * 1000

local credentialsPath = (noctalia.getenv("CLAUDE_CONFIG_DIR") or noctalia.expandPath("~/.claude"))
  .. "/.credentials.json"

local function fail(message)
  noctalia.state.set("error", message)
end

local function readLogin()
  local contents = noctalia.readFile(credentialsPath)
  if not contents then
    return nil, "Not logged in: run `claude` and /login"
  end
  local credentials = noctalia.json.decode(contents)
  local login = credentials and credentials.claudeAiOauth
  if not login or not login.accessToken then
    return nil, "No Claude subscription login found"
  end
  return login, contents
end

local function expiresSoon(login)
  return (login.expiresAt or 0) - os.time() * 1000 < REFRESH_MARGIN_MS
end

-- Replaces one exact occurrence, so the rest of the file stays byte for byte the same.
local function replaceOnce(text, old, new)
  local first, last = string.find(text, old, 1, true)
  if not first then
    return nil
  end
  return string.sub(text, 1, first - 1) .. new .. string.sub(text, last + 1)
end

local function saveLogin(contents, old, new)
  local updated = replaceOnce(contents, old.accessToken, new.accessToken)
  if updated and new.refreshToken ~= old.refreshToken then
    updated = replaceOnce(updated, old.refreshToken, new.refreshToken)
  end
  updated = updated
    and replaceOnce(
      updated,
      string.format('"expiresAt":%.0f', old.expiresAt),
      string.format('"expiresAt":%.0f', new.expiresAt)
    )
  if not updated then
    return false
  end
  -- A new file is owner-only, and the rename never leaves a half-written login behind.
  local temporary = credentialsPath .. ".claude-pace"
  return noctalia.writeFile(temporary, updated) and noctalia.renameFile(temporary, credentialsPath)
end

local function refresh(stale, done)
  -- Claude Code may have refreshed since we read the file.
  local login, contents = readLogin()
  if not login then
    fail(contents)
    return
  end
  if login.accessToken ~= stale.accessToken and not expiresSoon(login) then
    done(login)
    return
  end
  noctalia.http({
    url = TOKEN_URL,
    method = "POST",
    headers = { "Content-Type: application/json", BETA, REFRESH_AGENT },
    body = noctalia.json.encode({
      grant_type = "refresh_token",
      client_id = CLIENT_ID,
      refresh_token = login.refreshToken,
    }),
  }, function(response)
    local token = response.ok and response.status == 200 and noctalia.json.decode(response.body)
    if not token then
      fail(`Login expired: run \`claude\` to log in again (HTTP {response.status})`)
      return
    end
    local fresh = {
      accessToken = token.access_token,
      refreshToken = token.refresh_token or login.refreshToken,
      expiresAt = (os.time() + token.expires_in) * 1000,
    }
    -- Write back so Claude Code keeps working if the refresh token rotated.
    if not saveLogin(contents, login, fresh) then
      noctalia.log("could not save the refreshed Claude login")
    end
    done(fresh)
  end)
end

local function requestUsage(login, mayRefresh)
  noctalia.http({
    url = USAGE_URL,
    headers = { `Authorization: Bearer {login.accessToken}`, BETA, USAGE_AGENT },
  }, function(response)
    if response.status == 401 and mayRefresh then
      refresh(login, function(fresh)
        requestUsage(fresh, false)
      end)
      return
    end
    local usage = response.ok and response.status == 200 and noctalia.json.decode(response.body)
    if not usage then
      fail(`Usage request failed (HTTP {response.status})`)
      return
    end
    noctalia.state.set("usage", {
      five_hour = usage.five_hour,
      seven_day = usage.seven_day,
      updatedAt = os.time(),
    })
    noctalia.state.set("error", "")
  end)
end

local function fetch()
  local login, problem = readLogin()
  if not login then
    fail(problem)
  elseif expiresSoon(login) then
    refresh(login, function(fresh)
      requestUsage(fresh, false)
    end)
  else
    requestUsage(login, true)
  end
end

noctalia.state.watch("refresh", fetch)

function update()
  noctalia.setUpdateInterval(FETCH_INTERVAL_MS)
  fetch()
end

function onResume()
  fetch()
end
