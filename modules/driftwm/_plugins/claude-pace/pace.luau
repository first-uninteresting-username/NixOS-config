--!nonstrict
-- Port of pace.js in the claude-pace GNOME extension.

local M = {}

M.windows = {
  { key = "five_hour", label = "5h", name = "5-hour session", seconds = 5 * 3600 },
  { key = "seven_day", label = "7d", name = "Weekly", seconds = 7 * 24 * 3600 },
}

-- Unix time of an ISO 8601 timestamp such as 2026-12-25T23:00:00.5+01:00.
function M.parseTime(text)
  local year, month, day, hour, minute, second, rest =
    string.match(text or "", "^(%d+)-(%d+)-(%d+)T(%d+):(%d+):(%d+)(.*)$")
  if not year then
    return nil
  end
  -- Days since 1970 in the Gregorian calendar, with years that start in March.
  local y, m = tonumber(year), tonumber(month)
  if m <= 2 then
    y -= 1
    m += 12
  end
  local days = 365 * y + y // 4 - y // 100 + y // 400 + (153 * (m - 3) + 2) // 5 + tonumber(day) - 719469
  local time = days * 86400 + tonumber(hour) * 3600 + tonumber(minute) * 60 + tonumber(second)
  local sign, offsetHour, offsetMinute = string.match(rest, "([+-])(%d%d):?(%d%d)$")
  if sign then
    local offset = tonumber(offsetHour) * 3600 + tonumber(offsetMinute) * 60
    time -= sign == "+" and offset or -offset
  end
  return time
end

-- Fraction (0..1) of the window that has already passed.
function M.elapsedFraction(resetsAt, seconds, now)
  local reset = M.parseTime(resetsAt)
  if not reset then
    return nil
  end
  return math.clamp(1 - (reset - now) / seconds, 0, 1)
end

-- Percentage points of usage ahead (+) or under (-) an even burn rate.
function M.paceDelta(utilization, elapsed)
  return elapsed and utilization - elapsed * 100
end

function M.paceLevel(delta)
  if not delta or delta <= 0 then
    return "under"
  end
  return delta <= 10 and "near" or "over"
end

function M.formatDuration(seconds)
  seconds = math.max(0, math.round(seconds))
  local days = seconds // 86400
  local hours = seconds % 86400 // 3600
  local minutes = seconds % 3600 // 60
  if days > 0 then
    return `{days}d {hours}h`
  elseif hours > 0 then
    return `{hours}h {minutes}m`
  end
  return `{minutes}m`
end

function M.formatDelta(delta)
  if not delta then
    return ""
  end
  local rounded = math.round(delta)
  return rounded > 0 and `+{rounded}` or tostring(rounded)
end

return M
