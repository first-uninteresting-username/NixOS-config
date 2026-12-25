--!nonstrict

local pace = require("./pace.luau")

-- The time marker moves even when usage does not, so redraw more often than we fetch.
local REDRAW_INTERVAL_MS = 30 * 1000
local BAR_WIDTH = 36
local BAR_HEIGHT = 8

local function meter(window, data, now, tooltip)
  if not data or not data.utilization then
    return ui.row({ key = window.key, gap = 4, align = "center" }, {
      ui.label({ text = window.label, color = "on_surface_variant", fontWeight = "bold" }),
      ui.label({ text = "–" }),
    })
  end

  local elapsed = pace.elapsedFraction(data.resets_at, window.seconds, now)
  local delta = pace.paceDelta(data.utilization, elapsed)
  local color = noctalia.getConfig(`{pace.paceLevel(delta)}_color`)
  local used = `{math.round(data.utilization)}%`

  local detail = `{used} used`
  if elapsed then
    local left = pace.formatDuration(pace.parseTime(data.resets_at) - now)
    detail ..= `, {math.round(elapsed * 100)}% of window elapsed, resets in {left}`
  end
  table.insert(tooltip, { window.name, detail })

  return ui.row({ key = window.key, gap = 4, align = "center" }, {
    ui.label({ text = window.label, color = "on_surface_variant", fontWeight = "bold" }),
    ui.label({ text = used, color = color, fontWeight = "bold" }),
    ui.progress({
      progress = math.clamp(data.utilization / 100, 0, 1),
      marker = elapsed,
      markerColor = "primary",
      fill = color,
      track = "on_surface/0.15",
      radius = 2,
      width = BAR_WIDTH,
      height = BAR_HEIGHT,
    }),
    ui.label({ text = pace.formatDelta(delta), color = "on_surface_variant" }),
  })
end

local function render()
  local usage = noctalia.state.get("usage")
  local problem = noctalia.state.get("error")
  local now = os.time()
  local tooltip = {}
  local children = {}

  for _, window in pace.windows do
    table.insert(children, meter(window, usage and usage[window.key], now, tooltip))
  end
  if problem and problem ~= "" then
    table.insert(children, ui.label({ key = "error", text = "!", color = "error", fontWeight = "bold" }))
    table.insert(tooltip, { "Error", problem })
  elseif usage then
    table.insert(tooltip, { "Updated", `{pace.formatDuration(now - usage.updatedAt)} ago` })
  end

  local container = barWidget.isVertical() and ui.column or ui.row
  barWidget.render(container({ gap = 10, align = "center" }, children))
  barWidget.setTooltip(tooltip)
end

noctalia.state.watch("usage", render)
noctalia.state.watch("error", render)

function update()
  noctalia.setUpdateInterval(REDRAW_INTERVAL_MS)
  render()
end

function onClick()
  noctalia.state.set("refresh", os.time())
end
