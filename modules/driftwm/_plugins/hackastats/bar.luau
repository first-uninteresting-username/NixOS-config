--!nonstrict

local function render(text)
  barWidget.setText(text or "Loading…")
end

barWidget.setGlyph("code")
barWidget.setTooltip("Coding time today")
noctalia.state.watch("text", render)
render(noctalia.state.get("text"))
