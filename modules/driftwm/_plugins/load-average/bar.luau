--!nonstrict

barWidget.setGlyph("activity")

function update()
  noctalia.setUpdateInterval(2000)
  local stats = noctalia.systemStats()
  local load = stats and stats.loadAvg
  if not load or not load[1] then
    barWidget.setText("–")
    return
  end
  barWidget.setText(string.format("%.2f", load[1]))
  barWidget.setTooltip({
    { "1 minute", string.format("%.2f", load[1]) },
    { "5 minutes", string.format("%.2f", load[2]) },
    { "15 minutes", string.format("%.2f", load[3]) },
  })
end
