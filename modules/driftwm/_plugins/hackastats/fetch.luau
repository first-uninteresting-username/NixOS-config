--!nonstrict
-- Publishes today's coding time, or why it is missing, as the state "text".

local FETCH_INTERVAL_MS = 30 * 1000

local function readSettings()
  local contents = noctalia.readFile("~/.wakatime.cfg")
  local settings = {}
  local section = nil
  for line in string.gmatch(contents or "", "[^\r\n]+") do
    local name = string.match(line, "^%s*%[(.-)%]%s*$")
    if name then
      section = name
    elseif section == "settings" then
      local key, value = string.match(line, "^%s*([%w_]+)%s*=%s*(.-)%s*$")
      if key then
        settings[key] = value
      end
    end
  end
  return settings
end

local function fetch()
  local settings = readSettings()
  if not settings.api_key or not settings.api_url then
    noctalia.state.set("text", "No API key")
    return
  end
  local key = noctalia.string.urlEncode(settings.api_key)
  noctalia.http({
    url = `{settings.api_url}/users/current/statusbar/today?api_key={key}`,
  }, function(response)
    local body = response.ok and response.status == 200 and noctalia.json.decode(response.body)
    local total = body and body.data and body.data.grand_total
    noctalia.state.set("text", total and total.text or "Server unavailable")
  end)
end

function update()
  noctalia.setUpdateInterval(FETCH_INTERVAL_MS)
  fetch()
end
