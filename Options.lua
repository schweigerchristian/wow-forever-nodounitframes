-- Settings window (/nuf): look (sizes, switches, health text, colours) and click casting.
-- Drawn in the same look as the frames; everything applies at once (secure parts after combat).
local _, NUF = ...

local W, H = 780, 700
local TAB_GAP = 8
local TABS = { { "Look", 72 }, { "Frames", 80 }, { "Group", 78 }, { "Colours", 88 }, { "Click casting", 120 },
  { "Spell Indicators", 140 }, { "Profiles", 92 } }
local win, pages, tabs
local refreshers = {}

local function C(key) return NUF:Color(key) end

local function label(parent, text, mono, size, key)
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  NUF:SetFont(fs, mono, size or (mono and 10 or 12))
  fs:SetText(text)
  fs:SetTextColor(C(key or (mono and "muted" or "text")))
  fs:SetJustifyH("LEFT")
  return fs
end

-- headings in capitals; the Blizzard theme writes them like the game does
local function caps(text)
  if not NUF.blizzard then return text:upper() end
  return (text:lower():gsub("%a+", function(w) return w == "of" and w or w:sub(1, 1):upper() .. w:sub(2) end))
end

local function section(parent, text, x, y, plain)
  local fs = label(parent, NUF.blizzard and text or text:upper(), true, NUF.blizzard and 11 or 10, "heading")
  fs:SetPoint("TOPLEFT", x, y)
  if NUF.blizzard and not plain then
    -- a bronze line after the heading, fading out
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetTexture(NUF.WHITE)
    line:SetHeight(1)
    line:SetWidth(190)
    line:SetPoint("LEFT", fs, "RIGHT", 10, 0)
    local r, g, b = C("border")
    if not (CreateColor and pcall(line.SetGradient, line, "HORIZONTAL", CreateColor(r, g, b, 1), CreateColor(r, g, b, 0))) then
      line:SetVertexColor(r, g, b, 0.5)
    end
  end
  return fs
end

-- the Blizzard theme's buttons: fill, border and text, for the red ones, the tabs and the choices
local BUTTONS = {
  action = { { 0.43, 0.03, 0.015 }, { 0.47, 0.45, 0.42 }, { 1, 0.82, 0 } },
  tab    = { { 0.14, 0.10, 0.06 }, { 0.37, 0.28, 0.13 }, { 1, 0.82, 0 } },
  choice = { { 0.14, 0.10, 0.06 }, { 0.55, 0.42, 0.21 }, { 1, 1, 1 } },
  active = { { 0.33, 0.23, 0.09 }, { 0.85, 0.66, 0.25 }, { 1, 1, 1 } },
}

-- a rounded button with a text
local function button(parent, text, w, h, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h or 24)
  b.box = NUF:CreateBox(b, "ARTWORK")
  b.text = label(b, text, true, 10, "text")
  b.text:SetPoint("CENTER")
  b.text:SetJustifyH("CENTER")
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  function b:Paint(active)
    if NUF.blizzard then
      local look = BUTTONS[active and "active" or self.kind or "action"]
      local f, e, t = look[1], look[2], look[3]
      if self.warn then e = { C("aggro") } end
      NUF:StyleBox(self.box, 3, f[1], f[2], f[3], e[1], e[2], e[3], 1)
      self.text:SetTextColor(t[1], t[2], t[3])
      return
    end
    local fr, fg, fb = C(active and "health" or "surface")
    local br, bg, bb = C(active and "health" or self.warn and "hostile" or "border")
    NUF:StyleBox(self.box, math.min(NUF:Radius(), math.floor(self:GetHeight() / 2)), fr, fg, fb, br, bg, bb, 1)
    self.text:SetTextColor(C(active and "ink" or "text"))
  end
  b:SetScript("OnEnter", function(self) local r, g, bl = C("accent") self.box.border:SetVertexColor(r, g, bl, 1) end)
  b:SetScript("OnLeave", function(self) self:Paint(self.active) end)
  b:SetScript("OnClick", onClick)
  b:Paint(false)
  return b
end

-- the Blizzard theme's slider: a dark groove with a bronze edge and an upright gold knob
local function goldSlider(s, track, thumb, w, h)
  NUF:ShapeTexture(thumb, 2)
  thumb:SetSize(w, h)
  local edge = s:CreateTexture(nil, "BORDER")
  edge:SetPoint("TOPLEFT", track, "TOPLEFT", -1, 1)
  edge:SetPoint("BOTTOMRIGHT", track, "BOTTOMRIGHT", 1, -1)
  NUF:ShapeRing(edge, 3, 1)
  edge:SetVertexColor(C("border"))
end

-- the Blizzard theme's switch: the game's own check box
local function checkBox(track, knob)
  track:SetTexture("Interface\\Buttons\\UI-CheckBox-Up")
  track:SetSize(24, 24)
  knob:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
  knob:SetAllPoints(track)
end

-- a slider: label, track, round knob, value
local function slider(parent, text, x, y, min, max, step, get, set, fmt)
  local f = CreateFrame("Frame", nil, parent)
  f:SetPoint("TOPLEFT", x, y)
  f:SetSize(320, 34)
  local name = label(f, text, false, 12)
  name:SetPoint("TOPLEFT")
  local value = label(f, "", true, 10, "value")
  value:SetPoint("TOPRIGHT")
  local s = CreateFrame("Slider", nil, f)
  s:SetOrientation("HORIZONTAL")
  s:SetPoint("TOPLEFT", 0, -20)
  s:SetPoint("TOPRIGHT", 0, -20)
  s:SetHeight(14)
  s:SetMinMaxValues(min, max)
  s:SetValueStep(step)
  if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
  s:EnableMouseWheel(not parent.noWheel)
  local track = s:CreateTexture(nil, "BACKGROUND")
  track:SetPoint("LEFT")
  track:SetPoint("RIGHT")
  track:SetHeight(6)
  local thumb = s:CreateTexture(nil, "OVERLAY")
  thumb:SetSize(14, 14)
  thumb:SetTexture(NUF.MEDIA .. "Circle")
  if NUF.blizzard then goldSlider(s, track, thumb, 9, 15) end
  s:SetThumbTexture(thumb)
  local function show(v)
    value:SetText(fmt and fmt(v) or tostring(v))
  end
  s:SetScript("OnValueChanged", function(self, v, user)
    v = math.floor(v / step + 0.5) * step
    show(v)
    if user ~= false and self.ready then set(v) end
  end)
  s:SetScript("OnMouseWheel", function(self, d) self:SetValue(self:GetValue() + d * step) end)
  refreshers[#refreshers + 1] = function()
    NUF:ShapeTexture(track, 3)
    track:SetVertexColor(C("track"))
    thumb:SetVertexColor(C("thumb"))
    name:SetTextColor(C("text"))
    s.ready = false
    s:SetValue(get())
    show(get())
    s.ready = true
  end
  return f
end

-- an on/off switch with a label
local function toggle(parent, text, x, y, get, set)
  local b = CreateFrame("Button", nil, parent)
  b:SetPoint("TOPLEFT", x, y)
  b:SetSize(300, 22)
  local track = b:CreateTexture(nil, "ARTWORK")
  track:SetSize(30, 16)
  track:SetPoint("LEFT")
  local knob = b:CreateTexture(nil, "OVERLAY")
  knob:SetSize(12, 12)
  knob:SetTexture(NUF.MEDIA .. "Circle")
  local name = label(b, text, false, 12)
  name:SetPoint("LEFT", track, "RIGHT", NUF.blizzard and 6 or 10, 0)
  if NUF.blizzard then checkBox(track, knob) end
  local function paint()
    local on = get()
    if NUF.blizzard then knob:SetShown(on and true or false) name:SetTextColor(C("text")) return end
    NUF:ShapeTexture(track, 8)
    track:SetVertexColor(C(on and "health" or "track"))
    knob:ClearAllPoints()
    knob:SetPoint(on and "RIGHT" or "LEFT", track, on and "RIGHT" or "LEFT", on and -2 or 2, 0)
    knob:SetVertexColor(C(on and "ink" or "muted"))
    name:SetTextColor(C("text"))
  end
  b:SetScript("OnClick", function() set(not get()) paint() end)
  refreshers[#refreshers + 1] = paint
  return b
end

-- a button that steps through a list of choices (right click: back)
local function cycle(parent, w, choices, names, get, set)
  local b = button(parent, "", w, 22)
  b.kind = "choice"
  b:SetScript("OnClick", function(_, mouse)
    local cur = get()
    local idx = 1
    for i, v in ipairs(choices) do if v == cur then idx = i end end
    idx = idx + (mouse == "RightButton" and -1 or 1)
    if idx < 1 then idx = #choices elseif idx > #choices then idx = 1 end
    set(choices[idx])
    b.text:SetText(names[choices[idx]] or tostring(choices[idx]))
  end)
  function b:Refresh()
    self:Paint(false)
    self.text:SetText(names[get()] or tostring(get()))
  end
  return b
end

local function colorPicker(r, g, b, onChange)
  local function current()
    local nr, ng, nb = ColorPickerFrame:GetColorRGB()
    onChange(nr, ng, nb)
  end
  local function cancel(prev)
    if type(prev) == "table" then
      onChange(prev.r or prev[1] or r, prev.g or prev[2] or g, prev.b or prev[3] or b)
    else
      onChange(r, g, b)
    end
  end
  -- the game's picker can offer transparency; these colours have none, so its switch is hidden
  -- while we use the picker and comes back when it closes
  local hidden = {}
  local function hideTransparency(frame)
    for _, child in ipairs({ frame:GetChildren() }) do
      if child.GetObjectType and child:GetObjectType() == "CheckButton" and child:IsShown() then
        child:Hide()
        hidden[#hidden + 1] = child
      end
      hideTransparency(child)
    end
  end
  if not ColorPickerFrame.nufHooked then
    ColorPickerFrame.nufHooked = true
    ColorPickerFrame:HookScript("OnHide", function()
      for _, c in ipairs(ColorPickerFrame.nufHidden or {}) do c:Show() end
      ColorPickerFrame.nufHidden = nil
    end)
  end
  if ColorPickerFrame.SetupColorPickerAndShow then
    ColorPickerFrame:SetupColorPickerAndShow({ r = r, g = g, b = b, hasOpacity = false,
      swatchFunc = current, cancelFunc = cancel })
  else
    ColorPickerFrame.hasOpacity = false
    ColorPickerFrame.previousValues = { r, g, b }
    ColorPickerFrame.func, ColorPickerFrame.cancelFunc = current, cancel
    ColorPickerFrame:SetColorRGB(r, g, b)
    ColorPickerFrame:Hide()
    ColorPickerFrame:Show()
  end
  hideTransparency(ColorPickerFrame)
  ColorPickerFrame.nufHidden = hidden
end

local function swatch(parent, key, text, x, y)
  local b = CreateFrame("Button", nil, parent)
  b:SetPoint("TOPLEFT", x, y)
  b:SetSize(170, 22)
  local chip = b:CreateTexture(nil, "ARTWORK")
  chip:SetSize(18, 18)
  chip:SetPoint("LEFT")
  local edge = b:CreateTexture(nil, "ARTWORK", nil, -1)
  edge:SetSize(20, 20)
  edge:SetPoint("CENTER", chip)
  local name = label(b, text, true, 10)
  name:SetPoint("LEFT", chip, "RIGHT", 8, 0)
  local function paint()
    NUF:ShapeTexture(chip, 4)
    NUF:ShapeTexture(edge, 5)
    chip:SetVertexColor(C(key))
    edge:SetVertexColor(C("border"))
    name:SetTextColor(C("muted"))
  end
  b:SetScript("OnClick", function()
    local r, g, bl = C(key)
    colorPicker(r, g, bl, function(nr, ng, nb)
      NUF:CustomColors()[key] = { nr, ng, nb }
      NUF:Restyle()
      NUF:RefreshOptions()
    end)
  end)
  refreshers[#refreshers + 1] = paint
  return b
end

----------------------------------------------------------------------------------------------------
-- Look page

local function pct(v) return ("%d %%"):format(math.floor(v * 100 + 0.5)) end
local function px(v) return ("%d px"):format(v) end

local function buildLook(p)
  local db = function() return NUF.db end
  local function num(key, layout)
    return function() return db()[key] end, function(v)
      db()[key] = v
      if layout then NUF:Layout() else NUF:Restyle() end
    end
  end
  section(p, "All frames", 0, 0)
  local y = -22
  local rows = {
    { "Scale", 0.5, 2, 0.05, "scale", true, pct },
    { "Opacity", 0.2, 1, 0.05, "opacity", false, pct },
    { "Corner radius", 0, 16, 1, "radius", true, px },
    { "Out of range", 0.1, 1, 0.05, "rangeAlpha", false, pct },
    { "Shadow distance", 1, 3, 1, "shadowDistance", true, px },
    { "Shadow strength", 0.2, 1, 0.05, "shadowAlpha", true, pct },
  }
  for _, r in ipairs(rows) do
    if not (NUF.blizzard and r[5] == "radius") then -- (the Blizzard theme has its own corners and font)
      local get, set = num(r[5], r[6])
      slider(p, r[1], 0, y, r[2], r[3], r[4], get, set, r[7])
      y = y - 40
    end
  end

  section(p, "Cast bars and totems", 0, y - 10)
  y = y - 32
  toggle(p, "Your casts (replaces the game's bar)", 0, y, function() return db().playerCastBar end, function(v)
    db().playerCastBar = v
    NUF:CastBarToggled("player")
  end)
  toggle(p, "The target's casts", 0, y - 22, function() return db().castBar end, function(v)
    db().castBar = v
    NUF:CastBarToggled("target")
  end)
  toggle(p, "The focus's casts", 0, y - 44, function() return db().focusCastBar end, function(v)
    db().focusCastBar = v
    NUF:CastBarToggled("focus")
  end)
  toggle(p, "Totem timers under your frame", 0, y - 66, function() return db().totems end, function(v)
    db().totems = v
    NUF:LayoutTotems()
  end)

  section(p, "Show", 380, 0)
  local switches = {
    { "Role icons in party and raid", "roleIcons" }, { "Class colours in party and raid", "classColors" },
    { "Incoming heals", "incomingHeals" }, { "Fade out of range", "fadeOutOfRange" },
    { "Low health in critical colour", "lowHealth" }, { "Addon fonts", "ownFonts", true },
    { "Text shadow", "textShadow", true }, { "Text outline", "textOutline", true },
    { "Hide Blizzard frames", "hideBlizzard" }, { "Minimap button", "minimapButton" },
    { "Combo points on the target", "comboPoints" }, { "Ground markers icon", "pillars" },
  }
  local ty = -22
  for _, s in ipairs(switches) do
    local key, layout = s[2], s[3]
    if not (NUF.blizzard and key == "ownFonts") then
    toggle(p, s[1], 380, ty, function() return db()[key] end, function(v)
      db()[key] = v
      if key == "hideBlizzard" then
        if v then NUF:AfterCombat("blizzard", function() NUF:HideBlizzardFrames() end)
        else NUF:Print("Blizzard's frames come back after /reload") end
      end
      if key == "minimapButton" then NUF:UpdateMinimapButton() return end
      if key == "pillars" then NUF:LayoutPillars() return end
      if key == "comboPoints" then NUF:UpdateComboPoints() return end
      if layout then NUF:Layout() else NUF:Restyle() end
      if key == "ownFonts" or key == "textShadow" or key == "textOutline" then NUF:RebuildOptions() end
    end)
    ty = ty - 22
    end
  end
  toggle(p, "Snap to grid while unlocked", 380, ty, function() return db().snap end, function(v) db().snap = v end)
  ty = ty - 36
  local note = label(p, "Size, texts, power, portrait and auras are set per frame in the Frames tab. "
    .. "Debuffs carry a frame in their type's colour: Magic blue, Curse purple, Disease brown, Poison green.",
    false, 11, "muted")
  note:SetPoint("TOPLEFT", 380, ty)
  note:SetWidth(330)
  note:SetJustifyH("LEFT")
  note:SetWordWrap(true)
  refreshers[#refreshers + 1] = function() note:SetTextColor(C("muted")) end
end

----------------------------------------------------------------------------------------------------
-- Frames page: one table, a column per frame, a row per setting

-- a switch without a label
local function miniToggle(parent, x, y, get, set)
  local b = CreateFrame("Button", nil, parent)
  b:SetPoint("TOPLEFT", x, y)
  b:SetSize(30, 16)
  local track = b:CreateTexture(nil, "ARTWORK")
  track:SetAllPoints()
  local knob = b:CreateTexture(nil, "OVERLAY")
  knob:SetSize(12, 12)
  knob:SetTexture(NUF.MEDIA .. "Circle")
  if NUF.blizzard then
    track:ClearAllPoints()
    track:SetPoint("LEFT", -4, 0)
    checkBox(track, knob)
  end
  local function paint()
    local on = get()
    if NUF.blizzard then knob:SetShown(on and true or false) return end
    NUF:ShapeTexture(track, 8)
    track:SetVertexColor(C(on and "health" or "track"))
    knob:ClearAllPoints()
    knob:SetPoint(on and "RIGHT" or "LEFT", track, on and "RIGHT" or "LEFT", on and -2 or 2, 0)
    knob:SetVertexColor(C(on and "ink" or "muted"))
  end
  b:SetScript("OnClick", function() set(not get()) paint() end)
  refreshers[#refreshers + 1] = paint
  return b
end

-- a slider without a label: track, knob, value on the right
local function miniSlider(parent, x, y, w, min, max, step, get, set, fmt)
  local f = CreateFrame("Frame", nil, parent)
  f:SetPoint("TOPLEFT", x, y)
  f:SetSize(w, 16)
  local value = label(f, "", true, 9, "value")
  value:SetPoint("RIGHT")
  value:SetWidth(40)
  value:SetJustifyH("RIGHT")
  local s = CreateFrame("Slider", nil, f)
  s:SetOrientation("HORIZONTAL")
  s:SetPoint("LEFT")
  s:SetPoint("RIGHT", -44, 0)
  s:SetHeight(14)
  s:SetMinMaxValues(min, max)
  s:SetValueStep(step)
  if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
  s:EnableMouseWheel(not parent.noWheel)
  local track = s:CreateTexture(nil, "BACKGROUND")
  track:SetPoint("LEFT")
  track:SetPoint("RIGHT")
  track:SetHeight(4)
  local thumb = s:CreateTexture(nil, "OVERLAY")
  thumb:SetSize(12, 12)
  thumb:SetTexture(NUF.MEDIA .. "Circle")
  if NUF.blizzard then goldSlider(s, track, thumb, 8, 14) end
  s:SetThumbTexture(thumb)
  local function show(v) value:SetText(fmt and fmt(v) or tostring(v)) end
  s:SetScript("OnValueChanged", function(self, v, user)
    v = math.floor(v / step + 0.5) * step
    show(v)
    if user ~= false and self.ready then set(v) end
  end)
  -- (setting the wheel script would switch the wheel on again: in a scrolling table the page gets it)
  if not parent.noWheel then
    s:SetScript("OnMouseWheel", function(self, d) self:SetValue(self:GetValue() + d * step) end)
  end
  refreshers[#refreshers + 1] = function()
    NUF:ShapeTexture(track, 2)
    track:SetVertexColor(C("track"))
    thumb:SetVertexColor(C("thumb"))
    s.ready = false
    s:SetValue(get())
    show(get())
    s.ready = true
  end
  return f
end

local function count(v) return tostring(v) end

-- the table: groups of rows; per row a control kind and what a change redraws
-- (kinds: toggle, slider, cycle; redraw: layout, style, auras, reload = after /reload, enable, scale;
-- only = the columns that have this setting)
local FRAME_ROWS = {
  { "Enable", "enabled", "toggle", nil, nil, nil, nil, "enable", only = { tot = true, focus = true } },
  { group = "Size" },
  { "Width", "width", "slider", 120, 420, 5, px, "layout" },
  { "Height", "height", "slider", 30, 110, 1, px, "layout" },
  { "Scale", "scale", "slider", 0.5, 1.5, 0.05, pct, "scale" },
  { group = "Layout" },
  { "Direction", "mirror", "cycle", { false, true }, { [false] = "Left → right", [true] = "Mirrored" }, nil, nil, "layout" },
  { "Role icon", "roleIcon", "toggle", nil, nil, nil, nil, "style" },
  { "Portrait", "portrait", "toggle", nil, nil, nil, nil, "layout" },
  { "Portrait side", "portraitSide", "cycle", { "left", "right" }, { left = "Left", right = "Right" }, nil, nil, "layout" },
  { group = "Health" },
  { "Value", "healthText", "cycle", { "both", "value", "none" }, { both = "x of y", value = "Value", none = "Off" }, nil, nil, "style" },
  { "Percentage", "percent", "toggle", nil, nil, nil, nil, "style" },
  { "Numbers", "numbers", "cycle", { "short", "full" }, { short = "Short · 4.5K", full = "Full · 4,436" }, nil, nil, "style" },
  { "In class color", "classColor", "toggle", nil, nil, nil, nil, "style" },
  { group = "Power" },
  { "Power bar", "power", "toggle", nil, nil, nil, nil, "layout" },
  { "Power text", "powerText", "cycle", { "none", "value", "both", "percent" },
    { none = "Off", value = "Value", both = "x of y", percent = "Percent" }, nil, nil, "layout" },
  { group = "Buffs", reload = true },
  { "Show", "buffs", "toggle", nil, nil, nil, nil, "auras" },
  { "Icon size *", "buffSize", "slider", 12, 36, 1, px, "reload" },
  { "Max icons *", "buffMax", "slider", 1, 24, 1, count, "reload" },
  { "Time left *", "buffTimers", "toggle", nil, nil, nil, nil, "reload" },
  { group = "Debuffs", reload = true },
  { "Show", "debuffs", "toggle", nil, nil, nil, nil, "auras" },
  { "Icon size *", "debuffSize", "slider", 12, 36, 1, px, "reload" },
  { "Max icons *", "debuffMax", "slider", 1, 24, 1, count, "reload" },
  { "Time left *", "debuffTimers", "toggle", nil, nil, nil, nil, "reload" },
}

-- a scrolling area for a table: rows go into the returned child, the column headers stay on the page
-- above it. Mouse wheel scrolls; a thin bar at the right shows (and drags) the position when the
-- rows don't fit (small screens / high UI scale).
local function scrollArea(p, top, width, bottom)
  local sf = CreateFrame("ScrollFrame", nil, p)
  sf:SetPoint("TOPLEFT", 0, top)
  sf:SetPoint("BOTTOMLEFT", 0, bottom or 30)
  sf:SetWidth(width)
  local child = CreateFrame("Frame", nil, sf)
  child:SetSize(width - 14, 10)
  child.noWheel = true
  sf:SetScrollChild(child)
  local bar = CreateFrame("Slider", nil, p)
  bar:SetOrientation("VERTICAL")
  bar:SetPoint("TOPLEFT", sf, "TOPRIGHT", -8, 0)
  bar:SetPoint("BOTTOMLEFT", sf, "BOTTOMRIGHT", -8, 0)
  bar:SetWidth(8)
  bar:SetMinMaxValues(0, 0)
  bar:SetValueStep(1)
  local track = bar:CreateTexture(nil, "BACKGROUND")
  track:SetPoint("TOP")
  track:SetPoint("BOTTOM")
  track:SetWidth(4)
  local thumb = bar:CreateTexture(nil, "OVERLAY")
  thumb:SetSize(6, 40)
  bar:SetThumbTexture(thumb)
  bar:SetScript("OnValueChanged", function(_, v) sf:SetVerticalScroll(v) end)
  -- without Done(): the height is measured from what's in the child (lowest edge)
  local function measure()
    local top = child:GetTop()
    if not top then return false end
    local low = top
    local function take(o)
      if o:IsShown() then
        local b = o:GetBottom()
        if b and b < low then low = b end
      end
    end
    for _, o in ipairs({ child:GetChildren() }) do take(o) end
    for _, o in ipairs({ child:GetRegions() }) do take(o) end
    child:SetHeight(math.max(10, top - low + 8))
    return true
  end
  local range
  range = function()
    if not child.fixed and not measure() then
      if C_Timer then C_Timer.After(0, range) end
      return
    end
    local max = math.max(0, child:GetHeight() - sf:GetHeight())
    bar:SetMinMaxValues(0, max)
    if bar:GetValue() > max then bar:SetValue(max) end
    bar:SetShown(max > 0)
    local h = sf:GetHeight()
    if h > 0 then thumb:SetHeight(math.max(24, h * h / math.max(h, child:GetHeight()))) end
  end
  sf:SetScript("OnSizeChanged", range)
  sf:SetScript("OnShow", function() if C_Timer then C_Timer.After(0, range) else range() end end)
  sf:EnableMouseWheel(true)
  sf:SetScript("OnMouseWheel", function(_, d) bar:SetValue(bar:GetValue() - d * 40) end)
  refreshers[#refreshers + 1] = function()
    NUF:ShapeTexture(track, 2)
    track:SetVertexColor(C("track"))
    NUF:ShapeTexture(thumb, 3)
    thumb:SetVertexColor(C("muted"))
    range()
  end
  -- the rows are in: the child gets their height
  function child:Done(height)
    self.fixed = true
    self:SetHeight(height)
    range()
  end
  return child
end

local reloadNote
local function buildFrames(p)
  local COL_X, COL_W, ROW_H, GROUP_GAP = 110, 150, 20, 8
  local keys = { { "player", "PLAYER" }, { "target", "TARGET" }, { "tot", "TARGET OF TARGET" }, { "focus", "FOCUS" } }
  for i, k in ipairs(keys) do
    local h = label(p, caps(k[2]), true, 10, "title")
    h:SetPoint("TOPLEFT", COL_X + (i - 1) * COL_W, 0)
    refreshers[#refreshers + 1] = function() h:SetTextColor(C("title")) end
  end
  local page = p
  p = scrollArea(page, -18, COL_X + #keys * COL_W + 10)
  local y = 0
  for _, row in ipairs(FRAME_ROWS) do
    if row.group then
      y = y - GROUP_GAP
      section(p, row.group, 0, y + 2)
      y = y - 14
    else
      local name, field, kind = row[1], row[2], row[3]
      local l = label(p, name, false, 12)
      l:SetPoint("TOPLEFT", 0, y - 2)
      refreshers[#refreshers + 1] = function() l:SetTextColor(C("text")) end
      for i, k in ipairs(keys) do
        local key = k[1]
        local x = COL_X + (i - 1) * COL_W
        local here = not row.only or row.only[key]
        local get = function() return NUF:Cfg(key)[field] end
        local set = function(v)
          local redraw = row[8]
          if redraw == "scale" then NUF:SetFrameScale(key, v) return end
          NUF:Cfg(key)[field] = v
          if redraw == "layout" then NUF:Layout()
          elseif redraw == "style" then NUF.fullOK = nil NUF.percentOK = nil NUF:Restyle()
          elseif redraw == "auras" then NUF:LayoutAuras()
          elseif redraw == "enable" then NUF:FrameToggled(key)
          elseif redraw == "reload" and reloadNote then reloadNote:Show() end
        end
        if not here then
          -- (this setting isn't for this column)
        elseif kind == "toggle" then
          miniToggle(p, x, y - 1, get, set)
        elseif kind == "slider" then
          miniSlider(p, x, y, COL_W - 16, row[4], row[5], row[6], get, set, row[7])
        else
          local c = cycle(p, COL_W - 24, row[4], row[5], get, set)
          c:SetHeight(18)
          c:SetPoint("TOPLEFT", x, y)
          refreshers[#refreshers + 1] = function() c:Refresh() end
        end
      end
      y = y - ROW_H
    end
  end
  local foot = label(p, "* takes effect after a reload (the game sets aura icons up only when it makes them)",
    false, 11, "muted")
  foot:SetPoint("TOPLEFT", 0, y - 12)
  refreshers[#refreshers + 1] = function() foot:SetTextColor(C("muted")) end
  p:Done(-y + 34)
  local reload = button(page, "Reload now", 120, 22, function()
    if not InCombatLockdown() then ReloadUI() end
  end)
  reload:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
  reload:Hide()
  reloadNote = reload
  refreshers[#refreshers + 1] = function() reload:Paint(false) end
end

----------------------------------------------------------------------------------------------------
-- Group page: the party / raid grid

local GROUP_ROWS = {
  { group = "Size" },
  { "Scale", "scale", "slider", 0.5, 2, 0.05, pct, "layout" },
  { "Cell width", "width", "slider", 50, 180, 1, px, "layout" },
  { "Cell height", "height", "slider", 20, 90, 1, px, "layout" },
  { "Spacing", "spacing", "slider", 0, 12, 1, px, "layout" },
  { group = "Layout" },
  { "Direction", "direction", "cycle", { "vertical", "horizontal" }, { vertical = "Vertical", horizontal = "Horizontal" }, nil, nil, "layout" },
  { "Pets per line", "perLine", "slider", 1, 10, 1, function(v) return tostring(v) end, "layout", only = "pets" },
  { "Sort by", "sort", "cycle", { "group", "name", "class", "role" },
    { group = "Group order", name = "Name", class = "Class", role = "Role" }, nil, nil, "layout", notFor = "pets" },
  { "Portrait", "portrait", "toggle", nil, nil, nil, nil, "layout" },
  { "Name size", "fontSize", "slider", 8, 16, 1, px, "layout" },
  { group = "Health and power" },
  { "Value", "healthText", "cycle", { "none", "value", "both" }, { none = "Off", value = "Value", both = "x of y" }, nil, nil, "style" },
  { "Percentage", "percent", "toggle", nil, nil, nil, nil, "style" },
  { "Numbers", "numbers", "cycle", { "short", "full" }, { short = "Short · 4.5K", full = "Full · 4,436" }, nil, nil, "style" },
  { "Power bar", "power", "toggle", nil, nil, nil, nil, "layout" },
  { "Power height", "powerHeight", "slider", 1, 10, 1, px, "layout" },
  { group = "Debuffs" },
  { "Show", "debuffs", "toggle", nil, nil, nil, nil, "units" },
  { "Icon size *", "debuffSize", "slider", 8, 24, 1, px, "reload" },
  { "Max icons *", "debuffMax", "slider", 1, 6, 1, function(v) return tostring(v) end, "reload" },
  { group = "Your beneficial effects" },
  { "Show", "hots", "toggle", nil, nil, nil, nil, "units" },
  { "Icon size *", "hotSize", "slider", 8, 20, 1, px, "reload" },
  { "Max icons *", "hotMax", "slider", 1, 6, 1, function(v) return tostring(v) end, "reload" },
  { group = "Raid target markers" },
  { "Show", "marker", "toggle", nil, nil, nil, nil, "style", notFor = "pets" },
  { "Icon size", "markerSize", "slider", 8, 40, 1, px, "layout", notFor = "pets" },
  { group = "Show" },
  { "Grid on", "enabled", "toggle", nil, nil, nil, nil, "layout", notFor = "pets" },
  { "In a raid", "raid", "toggle", nil, nil, nil, nil, "layout", only = "pets" },
  { "In a party", "party", "toggle", nil, nil, nil, nil, "layout", only = "pets" },
}

local function buildGroup(p)
  local COL_X, COL_W, ROW_H, GROUP_GAP = 170, 180, 20, 8
  local reloadBtn = button(p, "Reload now", 120, 22, function()
    if not InCombatLockdown() then ReloadUI() end
  end)
  reloadBtn:SetPoint("BOTTOMRIGHT", 0, 0)
  reloadBtn:Hide()
  refreshers[#refreshers + 1] = function() reloadBtn:Paint(false) end

  local modes = { { "party", "PARTY (5)" }, { "raid", "RAID" }, { "pets", "PETS" } }
  for i, m in ipairs(modes) do
    local h = label(p, caps(m[2]), true, 10, "title")
    h:SetPoint("TOPLEFT", COL_X + (i - 1) * COL_W, 0)
    refreshers[#refreshers + 1] = function() h:SetTextColor(C("title")) end
  end
  local page = p
  p = scrollArea(page, -18, COL_X + 3 * COL_W + 10, 64)
  local y = 0
  for _, row in ipairs(GROUP_ROWS) do
    if row.group then
      y = y - GROUP_GAP
      section(p, row.group, 0, y + 2)
      y = y - 14
    else
      local name, field, kind = row[1], row[2], row[3]
      local l = label(p, name, false, 12)
      l:SetPoint("TOPLEFT", 0, y - 2)
      refreshers[#refreshers + 1] = function() l:SetTextColor(C("text")) end
      for i, m in ipairs(modes) do
        local mode = m[1]
        local x = COL_X + (i - 1) * COL_W
        if (row.only and row.only ~= mode) or row.notFor == mode then
          -- (this setting isn't for this column)
        else
        local get = function() return NUF:GroupCfg(mode)[field] end
        local set = function(v)
          NUF:GroupCfg(mode)[field] = v
          local redraw = row[8]
          if redraw == "layout" then NUF:LayoutGroup()
          elseif redraw == "style" then
            NUF.fullOK, NUF.percentOK = nil, nil
            for _, cell in ipairs(NUF.groupButtons or {}) do NUF:UpdateCell(cell) end
          elseif redraw == "units" then
            for _, cell in ipairs(NUF.groupButtons or {}) do NUF:GroupUnitChanged(cell) end
          elseif redraw == "reload" then reloadBtn:Show() end
          if NUF.testMode then NUF:LayoutTest() end
        end
        if kind == "toggle" then
          miniToggle(p, x, y - 1, get, set)
        elseif kind == "slider" then
          miniSlider(p, x, y, COL_W - 20, row[4], row[5], row[6], get, set, row[7])
        else
          local c = cycle(p, COL_W - 28, row[4], row[5], get, set)
          c:SetHeight(18)
          c:SetPoint("TOPLEFT", x, y)
          refreshers[#refreshers + 1] = function() c:Refresh() end
        end
        end
      end
      y = y - ROW_H
    end
  end
  p:Done(-y + 8)
  p = page
  -- below the table (fixed): things for all three
  local strip = CreateFrame("Frame", nil, p)
  strip:SetPoint("BOTTOMLEFT", 0, 30)
  strip:SetPoint("BOTTOMRIGHT", 0, 30)
  strip:SetHeight(24)
  local blizz = toggle(strip, "Hide Blizzard's frames", 0, -1, function() return NUF.db.group.hideBlizzard end,
    function(v)
      NUF.db.group.hideBlizzard = v
      if not v then NUF:Print("Blizzard's party and raid frames come back after /reload") end
    end)
  if blizz and blizz.SetWidth then blizz:SetWidth(220) end
  local tl = label(strip, "Test mode", false, 12)
  tl:SetPoint("LEFT", 250, 0)
  local test = cycle(strip, 150, { false, "party", "raid" }, { [false] = "Off", party = "Party · 5", raid = "Raid · 40" },
    function() return NUF.testMode or false end, function(v) NUF:SetTestMode(v or nil) end)
  test:SetHeight(18)
  test:SetPoint("LEFT", tl, "RIGHT", 10, 0)
  refreshers[#refreshers + 1] = function() tl:SetTextColor(C("text")) test:Refresh() end
  local resetPos = button(strip, "Reset positions", 130, 22, function() NUF:ResetGroupPositions() end)
  resetPos:SetPoint("LEFT", test, "RIGHT", 16, 0)
  refreshers[#refreshers + 1] = function() resetPos:Paint(false) end
  local note = label(p, "Drag a grid by its outline (test mode or unlocked). Raid groups snap together; Shift + drag "
    .. "moves the whole raid. A fight ends the test. * after a reload.", false, 11, "muted")
  note:SetPoint("BOTTOMLEFT", 0, 4)
  note:SetPoint("RIGHT", reloadBtn, "LEFT", -10, 0)
  note:SetJustifyH("LEFT")
  note:SetWordWrap(true)
  refreshers[#refreshers + 1] = function() note:SetTextColor(C("muted")) end
end

local function buildColours(p)
  -- the themes: a card each, with its main colours
  section(p, "Theme", 0, 0)
  for i, t in ipairs(NUF.THEMES) do
    local card = CreateFrame("Button", nil, p)
    card:SetSize(345, 62)
    card:SetPoint("TOPLEFT", (i - 1) * 357, -20)
    card.box = NUF:CreateBox(card)
    local name = label(card, t[2], false, 13)
    name:SetPoint("TOPLEFT", 12, -9)
    local about = label(card, t[3], false, 11, "muted")
    about:SetPoint("BOTTOMLEFT", 12, 9)
    for n, key in ipairs({ "surface", "border", "health", "mana", "title" }) do
      local chip = card:CreateTexture(nil, "ARTWORK")
      chip:SetSize(20, 14)
      chip:SetPoint("TOPRIGHT", -12 - (5 - n) * 22, -9)
      local c = t[4][key] or t[4].text
      chip:SetColorTexture(c[1], c[2], c[3])
    end
    local function paint()
      local active = NUF.db.theme == t[1]
      local tr, tg, tb = C(active and "track" or "surface")
      local br, bg, bb = C(active and "accent" or "border")
      NUF:StyleBox(card.box, math.min(NUF:Radius(), 8), tr, tg, tb, br, bg, bb, 1)
      name:SetTextColor(C(active and "accent" or "text"))
      about:SetTextColor(C("muted"))
    end
    card:SetScript("OnEnter", function() local r, g, b = C("accent") card.box.border:SetVertexColor(r, g, b, 1) end)
    card:SetScript("OnLeave", paint)
    card:SetScript("OnClick", function() NUF:UseTheme(t[1]) end)
    refreshers[#refreshers + 1] = paint
  end
  local hint = label(p, "Switching reloads the interface. Each theme keeps its own colours.", false, 11, "muted")
  hint:SetPoint("TOPLEFT", 0, -90)
  refreshers[#refreshers + 1] = function() hint:SetTextColor(C("muted")) end

  local top = -122
  section(p, "Colours", 0, top)
  for i, c in ipairs(NUF.COLOR_KEYS) do
    local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
    swatch(p, c[1], c[2], col * 240, top - 24 - row * 30)
  end
  local rows = math.ceil(#NUF.COLOR_KEYS / 3)
  local reset = button(p, "Reset to the theme's", 190, 24, function()
    wipe(NUF:CustomColors())
    NUF.db.alpha.surface, NUF.db.alpha.border, NUF.db.alpha.track = 1, 1, 1
    NUF:Restyle()
    NUF:RefreshOptions()
  end)
  reset:SetPoint("TOPLEFT", 0, top - 24 - rows * 30 - 10)
  refreshers[#refreshers + 1] = function() reset:Paint(false) end

  -- transparency of the frame's background, its border and the empty part of the bars
  local y = top - 24 - rows * 30 - 60
  section(p, "Transparency", 0, y)
  y = y - 22
  for i, k in ipairs({ { "surface", "Background" }, { "border", "Border" }, { "track", "Empty bar" } }) do
    slider(p, k[2], 0, y - (i - 1) * 42, 0, 1, 0.05,
      function() return NUF.db.alpha[k[1]] end,
      function(v) NUF.db.alpha[k[1]] = v NUF:Restyle() end, pct)
  end
end

----------------------------------------------------------------------------------------------------
-- Click casting page: a table of slots, rows = mouse buttons, columns = modifier keys, one tab for
-- friends (you, party, friendly targets) and one for enemies. Left click a slot: choose; right
-- click: rank; drag a spell from the spellbook onto it.

local ICON_TARGET = "Interface\\Icons\\Ability_Hunter_SniperShot"
local ICON_MENU = "Interface\\Icons\\INV_Misc_Note_01"
local ICON_QUICK = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"
local ICON_EMPTY = "Interface\\Icons\\INV_Misc_QuestionMark"

local function spellIcon(name)
  if not name then return ICON_EMPTY end
  local tex = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(name)
  if not tex and GetSpellTexture then tex = GetSpellTexture(name) end
  return tex or ICON_EMPTY
end

-- your spellbook's spells, one entry per spell (its highest rank's icon), sorted by name
local function spellbook()
  local out, seen = {}, {}
  local SB = C_SpellBook
  if not (SB and SB.GetNumSpellBookSkillLines) then return out end
  local bank = Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
  local spellType = Enum.SpellBookItemType and Enum.SpellBookItemType.Spell
  for i = 1, SB.GetNumSpellBookSkillLines() do
    local line = SB.GetSpellBookSkillLineInfo(i)
    if line and not line.shouldHide then
      for idx = line.itemIndexOffset + 1, line.itemIndexOffset + line.numSpellBookItems do
        local info = SB.GetSpellBookItemInfo(idx, bank)
        if info and info.name and not info.isPassive and (not spellType or info.itemType == spellType) then
          if not seen[info.name] then
            seen[info.name] = { name = info.name, icon = info.iconID or spellIcon(info.name) }
            out[#out + 1] = seen[info.name]
          end
        end
      end
    end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

-- a spell on the cursor (dragged from the spellbook): its name, rank (nil = your highest) and id
local function cursorSpell()
  local kind, a, b, c = GetCursorInfo()
  if kind ~= "spell" then return nil end
  local id = c or (type(b) == "number" and b) or nil
  if not id and a and C_SpellBook and C_SpellBook.GetSpellBookItemInfo then
    local info = C_SpellBook.GetSpellBookItemInfo(a, Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0)
    id = info and info.spellID
  end
  if not id then return nil end
  local name = NUF.SpellName(id)
  local sub = C_Spell and C_Spell.GetSpellSubtext and C_Spell.GetSpellSubtext(id) or (GetSpellSubtext and GetSpellSubtext(id))
  local rank = sub and tonumber(sub:match("(%d+)"))
  local ranks = NUF:Ranks(name)
  if rank and ranks[#ranks] and ranks[#ranks].rank == rank then rank = nil end
  return name, rank, id
end

-- a popup list next to a slot: entries { text, icon, func, sub }; with a search box when long
local popup
local function showPopup(anchor, entries, searchable)
  if not popup then
    popup = CreateFrame("Frame", nil, win)
    popup:SetFrameStrata("FULLSCREEN_DIALOG")
    popup:SetSize(250, 330)
    popup:EnableMouse(true)
    popup.box = NUF:CreateBox(popup)
    popup.search = CreateFrame("EditBox", nil, popup)
    popup.search:SetPoint("TOPLEFT", 8, -8)
    popup.search:SetPoint("TOPRIGHT", -8, -8)
    popup.search:SetHeight(22)
    popup.search:SetAutoFocus(false)
    popup.search:SetTextInsets(7, 7, 0, 0)
    popup.search.box = NUF:CreateBox(popup.search, "BACKGROUND")
    popup.search:SetScript("OnEscapePressed", function() popup:Hide() end)
    popup.search:SetScript("OnTextChanged", function() popup:Fill() end)
    popup.scroll = CreateFrame("ScrollFrame", nil, popup)
    popup.list = CreateFrame("Frame", nil, popup.scroll)
    popup.list:SetSize(234, 1)
    popup.scroll:SetScrollChild(popup.list)
    popup.scroll:EnableMouseWheel(true)
    popup.scroll:SetScript("OnMouseWheel", function(self, d)
      local max = math.max(0, popup.list:GetHeight() - self:GetHeight())
      self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - d * 60)))
    end)
    popup.rows = {}
    function popup:Fill()
      local filter = self.searchable and self.search:GetText():lower() or ""
      local y, n = 0, 0
      for _, r in ipairs(self.rows) do r:Hide() end
      for _, e in ipairs(self.entries) do
        if filter == "" or e.fixed or e.text:lower():find(filter, 1, true) then
          n = n + 1
          local r = self.rows[n]
          if not r then
            r = CreateFrame("Button", nil, self.list)
            r:SetSize(234, 26)
            r.hl = r:CreateTexture(nil, "BACKGROUND")
            r.hl:SetAllPoints()
            r.hl:SetTexture(NUF.WHITE)
            r.hl:Hide()
            r.icon = r:CreateTexture(nil, "ARTWORK")
            r.icon:SetSize(20, 20)
            r.icon:SetPoint("LEFT", 6, 0)
            r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            r.text = label(r, "", false, 12)
            r.text:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
            r.text:SetPoint("RIGHT", -6, 0)
            r:SetScript("OnEnter", function(b) b.hl:Show() end)
            r:SetScript("OnLeave", function(b) b.hl:Hide() end)
            self.rows[n] = r
          end
          r.hl:SetVertexColor(C("track"))
          r.icon:SetShown(e.icon ~= nil)
          if e.icon then r.icon:SetTexture(e.icon) end
          r.text:ClearAllPoints()
          r.text:SetPoint("LEFT", e.icon and r.icon or r, e.icon and "RIGHT" or "LEFT", e.icon and 8 or 10, 0)
          r.text:SetPoint("RIGHT", -6, 0)
          r.text:SetText(e.text)
          r.text:SetTextColor(C(e.current and "accent" or "text"))
          r:SetScript("OnClick", function() popup:Hide() e.func() end)
          r:ClearAllPoints()
          r:SetPoint("TOPLEFT", 0, -y)
          r:Show()
          y = y + 26
        end
      end
      self.list:SetHeight(math.max(1, y))
      local h = math.min(330, y + (self.searchable and 42 or 12))
      self:SetHeight(h)
      self.scroll:SetVerticalScroll(0)
    end
  end
  popup.entries, popup.searchable = entries, searchable
  local sr, sg, sb = C("surface")
  local br, bg, bb = C("border")
  NUF:StyleBox(popup.box, math.min(NUF:Radius(), 10), sr, sg, sb, br, bg, bb, 1)
  NUF:SetFont(popup.search, false, 11)
  popup.search:SetTextColor(C("text"))
  local tr, tg, tb = C("track")
  NUF:StyleBox(popup.search.box, math.min(NUF:Radius(), 6), tr * 0.8, tg * 0.8, tb * 0.8, br, bg, bb, 1)
  popup.search:SetShown(searchable)
  popup.search:SetText("")
  popup.scroll:ClearAllPoints()
  popup.scroll:SetPoint("TOPLEFT", 8, searchable and -36 or -6)
  popup.scroll:SetPoint("BOTTOMRIGHT", -8, 6)
  popup:ClearAllPoints()
  popup:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -4)
  popup:Show()
  popup:Fill()
  if searchable then popup.search:SetFocus() end
end

local side = "help"
local slots = {}
local SLOT_W, SLOT_H = 142, 52

local function describe(a)
  if a.kind == "target" then return "Target", "", ICON_TARGET end
  if a.kind == "menu" then return "Game Menu", "Blizzard menu", ICON_MENU end
  if a.kind == "quick" then return "NUF Menu", "markers · focus", ICON_QUICK end
  if a.kind == "spell" and a.spell then
    return a.spell, a.rank and ("Rank %d"):format(a.rank) or "Highest rank", spellIcon(a.spell)
  end
  return nil
end

local function chooseFor(slot)
  local cur = NUF:GetAction(slot.mod, slot.button, side)
  local function set(act) NUF:SetAction(slot.mod, slot.button, side, act) NUF:RefreshBindings() end
  local entries = {
    { text = "Target", icon = ICON_TARGET, fixed = true, current = cur.kind == "target", func = function() set({ kind = "target" }) end },
    { text = "Game Menu", icon = ICON_MENU, fixed = true, current = cur.kind == "menu", func = function() set({ kind = "menu" }) end },
    { text = "NUF Menu (markers, focus)", icon = ICON_QUICK, fixed = true, current = cur.kind == "quick", func = function() set({ kind = "quick" }) end },
    { text = "Clear", fixed = true, func = function() set({ kind = "none" }) end },
  }
  for _, sp in ipairs(spellbook()) do
    entries[#entries + 1] = { text = sp.name, icon = sp.icon, current = cur.kind == "spell" and cur.spell == sp.name,
      func = function() set({ kind = "spell", spell = sp.name }) end }
  end
  showPopup(slot, entries, true)
end

local function rankFor(slot)
  local cur = NUF:GetAction(slot.mod, slot.button, side)
  if cur.kind ~= "spell" then return end
  local function set(rank) NUF:SetAction(slot.mod, slot.button, side, { kind = "spell", spell = cur.spell, rank = rank }) NUF:RefreshBindings() end
  local entries = { { text = "Highest rank", current = cur.rank == nil, func = function() set(nil) end } }
  for _, r in ipairs(NUF:Ranks(cur.spell)) do
    entries[#entries + 1] = { text = ("Rank %d"):format(r.rank), current = cur.rank == r.rank, func = function() set(r.rank) end }
  end
  if #entries == 1 then entries[2] = { text = "Not in your spellbook", func = function() end } end
  showPopup(slot, entries, false)
end

-- dragging a slot's icon: onto another slot moves it there (the two swap), outside the window
-- throws it away, anywhere else in the window puts it back
local ghost
local function ghostFrame()
  if ghost then return ghost end
  ghost = CreateFrame("Frame", nil, UIParent)
  ghost:SetFrameStrata("TOOLTIP")
  ghost:SetSize(34, 34)
  ghost.icon = ghost:CreateTexture(nil, "ARTWORK")
  ghost.icon:SetAllPoints()
  ghost.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  ghost.label = label(ghost, "", true, 9, "hostile")
  ghost.label:SetPoint("TOP", ghost, "BOTTOM", 0, -3)
  ghost:SetScript("OnUpdate", function(self)
    local x, y = GetCursorPosition()
    local sc = UIParent:GetEffectiveScale()
    self:ClearAllPoints()
    self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / sc + 10, y / sc - 10)
    local outside = not win:IsMouseOver()
    self.icon:SetAlpha(outside and 0.4 or 0.9)
    self.label:SetText(outside and "REMOVE" or "")
  end)
  ghost:Hide()
  return ghost
end

local function slotUnderMouse()
  for _, s in ipairs(slots) do
    if s:IsVisible() and s:IsMouseOver() then return s end
  end
end

local function makeSlot(parent, mod, n)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(SLOT_W, SLOT_H)
  b.mod, b.button = mod, n
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b.frame = b:CreateTexture(nil, "ARTWORK", nil, -1)
  b.frame:SetSize(40, 40)
  b.frame:SetPoint("LEFT", 0, 0)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetSize(38, 38)
  b.icon:SetPoint("CENTER", b.frame)
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.iconMask = b:CreateMaskTexture()
  b.iconMask:SetAllPoints(b.icon)
  b.icon:AddMaskTexture(b.iconMask)
  b.name = label(b, "", false, 11)
  b.name:SetPoint("TOPLEFT", b.frame, "TOPRIGHT", 8, -2)
  b.name:SetWidth(SLOT_W - 50)
  b.name:SetWordWrap(true)
  b.name:SetMaxLines(2)
  b.rank = label(b, "", true, 9)
  b.rank:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -2)
  b:SetScript("OnClick", function(self, mouse)
    if GetCursorInfo() == "spell" then
      local name, rank = cursorSpell()
      ClearCursor()
      if name then NUF:SetAction(self.mod, self.button, side, { kind = "spell", spell = name, rank = rank }) NUF:RefreshBindings() end
      return
    end
    if mouse == "RightButton" then rankFor(self) else chooseFor(self) end
  end)
  b:RegisterForDrag("LeftButton")
  b:SetScript("OnDragStart", function(self)
    local a = NUF:GetAction(self.mod, self.button, side)
    if a.kind == "none" then return end
    GameTooltip:Hide()
    if popup then popup:Hide() end
    local _, _, icon = describe(a)
    local g = ghostFrame()
    g.icon:SetTexture(icon)
    g:Show()
    self.dragging = a
    self.icon:SetAlpha(0.3)
  end)
  b:SetScript("OnDragStop", function(self)
    local a = self.dragging
    self.dragging = nil
    if ghost then ghost:Hide() end
    if not a then return end
    local target = slotUnderMouse()
    if target and target ~= self then
      local old = NUF:GetAction(target.mod, target.button, side)
      NUF:SetAction(target.mod, target.button, side, a)
      NUF:SetAction(self.mod, self.button, side, old)
    elseif not target and not win:IsMouseOver() then
      NUF:SetAction(self.mod, self.button, side, { kind = "none" })
    end
    NUF:RefreshBindings()
  end)
  b:SetScript("OnReceiveDrag", function(self)
    local name, rank = cursorSpell()
    if not name then return end
    ClearCursor()
    NUF:SetAction(self.mod, self.button, side, { kind = "spell", spell = name, rank = rank })
    NUF:RefreshBindings()
  end)
  b:SetScript("OnEnter", function(self)
    self.frame:SetVertexColor(C("accent"))
    local a = NUF:GetAction(self.mod, self.button, side)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if a.kind == "spell" and a.spell then
      GameTooltip:AddLine(a.spell)
      GameTooltip:AddLine(a.rank and ("Rank %d"):format(a.rank) or "Highest rank", 0.8, 0.8, 0.8)
    else
      GameTooltip:AddLine(NUF.MOD_NAMES[self.mod] .. " + " .. NUF.BUTTONS[self.button][2])
    end
    GameTooltip:AddLine("Left click: choose · Right click: rank · or drop a spell here", 0.64, 0.66, 0.61, true)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function(self) self:Paint() GameTooltip:Hide() end)
  function b:Paint()
    local a = NUF:GetAction(self.mod, self.button, side)
    local name, sub, icon = describe(a)
    NUF:ShapeTexture(self.frame, math.min(NUF:Radius(), 8))
    -- (the icon is square: a plain rounded mask scaled to it, the game's sliced masks cut icons apart)
    local r = math.max(0, math.min(NUF:Radius(), 8) - 1)
    local file = r > 0 and NUF:RoundTexture(math.min(16, math.floor(r * 64 / 38 + 0.5))) or NUF.WHITE
    self.iconMask:SetTexture(file, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    if name then
      self.icon:SetTexture(icon)
      self.icon:SetDesaturated(false)
      self.icon:SetAlpha(1)
      self.frame:SetVertexColor(C("border"))
      self.name:SetText(name)
      self.rank:SetText(sub)
    else
      self.icon:SetTexture(NUF.WHITE)
      self.icon:SetVertexColor(1, 1, 1)
      self.icon:SetAlpha(0)
      self.frame:SetVertexColor(C("track"))
      self.name:SetText("")
      self.rank:SetText("")
    end
    self.name:SetTextColor(C("text"))
    self.rank:SetTextColor(C("muted"))
  end
  return b
end

local sideTabs, notice
function NUF:RefreshBindings()
  for _, s in ipairs(slots) do s:Paint() end
  if sideTabs then
    for k, t in pairs(sideTabs) do t.active = k == side t:Paint(t.active) end
  end
  if notice then notice:SetShown(InCombatLockdown()) end
end

local function buildBindings(p)
  sideTabs = {}
  for i, k in ipairs({ { "help", "On friends" }, { "harm", "On enemies" } }) do
    local t = button(p, k[2], 120, 24, function() side = k[1] NUF:RefreshBindings() end)
    t.kind = "tab"
    t:SetPoint("TOPLEFT", (i - 1) * 128, 0)
    sideTabs[k[1]] = t
  end
  local x0, y0 = 100, -44
  local heads = {}
  for c, mod in ipairs(NUF.MODS) do
    local h = label(p, NUF.MOD_NAMES[mod]:upper(), true, 10)
    h:SetPoint("TOPLEFT", x0 + (c - 1) * (SLOT_W + 8), y0)
    heads[#heads + 1] = h
  end
  local page = p
  p = scrollArea(page, y0 - 20, page:GetWidth() > 0 and page:GetWidth() or (W - 56), 70)
  for n, bt in ipairs(NUF.BUTTONS) do
    local y = -(n - 1) * (SLOT_H + 10)
    local l = label(p, bt[2], false, 12)
    l:SetPoint("TOPLEFT", 0, y - 16)
    heads[#heads + 1] = l
    for c, mod in ipairs(NUF.MODS) do
      local s = makeSlot(p, mod, n)
      s:SetPoint("TOPLEFT", x0 + (c - 1) * (SLOT_W + 8), y)
      slots[#slots + 1] = s
    end
  end
  -- below the slots: the triangle for debuffs you can dispel (the cells' debuff icons are in Group)
  local dy = -#NUF.BUTTONS * (SLOT_H + 10) - 8
  section(p, "Dispellable debuffs", 0, dy, true)
  local dispelNote = label(p, "", false, 11, "muted")
  dispelNote:SetPoint("TOPLEFT", 170, dy + 1)
  local function noteText()
    local late = NUF.dispelPending
    dispelNote:SetText(late and "Takes effect after a /reload" or "A triangle in the corner of party, raid and pet cells")
    dispelNote:SetTextColor(C(late and "hostile" or "muted"))
  end
  local function dispel(key, units)
    return function() return NUF.db.dispel[key] end, function(v)
      NUF.db.dispel[key] = v
      NUF:UpdateDispel(units)
      noteText()
    end
  end
  local get, set = dispel("show", true)
  toggle(p, "Show the triangle", 0, dy - 22, get, set):SetWidth(200)
  get, set = dispel("onlyOwn")
  toggle(p, "Only own (you can dispel it)", 220, dy - 22, get, set):SetWidth(220)
  get, set = dispel("size")
  slider(p, "Size", 470, dy - 20, 8, 24, 1, get, set, px):SetWidth(220)
  for i, t in ipairs(NUF.DISPEL_TYPES) do swatch(p, t[2], t[1], (i - 1) * 172, dy - 58) end
  refreshers[#refreshers + 1] = noteText
  p:Done(-dy + 84)
  p = page
  local defaults = button(p, "Class defaults", 140, 24, function()
    NUF.charDB.binds = NUF:DefaultBindings()
    NUF:ApplyAllBindings()
    NUF:RefreshBindings()
  end)
  defaults:SetPoint("BOTTOMLEFT", 0, 34)
  notice = label(p, "IN COMBAT · CHANGES APPLY WHEN THE FIGHT IS OVER", true, 10, "hostile")
  notice:SetPoint("LEFT", defaults, "RIGHT", 16, 0)
  notice:Hide()
  local help = label(p, "On friends: you, your party and friendly targets. On enemies: what the same click does on a "
    .. "unit you can attack. Left click a slot to choose, right click for the rank, or drag a spell from your spellbook onto it.",
    false, 11, "muted")
  help:SetPoint("BOTTOMLEFT", 0, 0)
  help:SetPoint("BOTTOMRIGHT", 0, 0)
  help:SetJustifyH("LEFT")
  help:SetWordWrap(true)
  refreshers[#refreshers + 1] = function()
    defaults:Paint(false)
    for _, h in ipairs(heads) do h:SetTextColor(C(h:GetText():upper() == h:GetText() and "muted" or "text")) end
    NUF:RefreshBindings()
  end
end


----------------------------------------------------------------------------------------------------
-- Spell Indicators page: ten places for spells (drag in, sort, drag out), the chosen one's settings,
-- and the bar's (SpellBar.lua)

local indicatorNotice
local chosen -- the entry being set up

local INDICATOR_HELP = {
  ready = "Lights up while the spell is ready. Spells with charges also show how many are left.",
  time = "For buffs that run out, like Slice and Dice: in colour with the time left while it's on you, grey when it's not. "
    .. "With a strength above 0 it also glows in your colour while the buff is missing.",
  buff = "Shows this buff's charges on yourself and warns in your colour when it's gone. In fights the game draws "
    .. "the buff over the warning, so the warning glows only inside the icon.",
}

local function buildIndicators(p)
  local function db() return NUF:SpellBarDB() end
  local function changed()
    NUF:RefreshSpellBar()
    NUF:RefreshOptions()
  end
  local cells = {}
  section(p, "Spells", 0, 0)

  local function drop(i)
    local _, _, id = cursorSpell()
    if not id then return false end
    ClearCursor()
    local entry, why = NUF:AddIndicator(id, i)
    if entry then chosen = entry else NUF:Print(why) end
    NUF:RefreshOptions()
    return true
  end

  for i = 1, NUF.INDICATORS_MAX do
    local b = CreateFrame("Button", nil, p)
    b:SetSize(44, 44)
    b:SetPoint("TOPLEFT", (i - 1) * 54, -22)
    b.box = NUF:CreateBox(b)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 3, -3)
    b.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b:SetScript("OnReceiveDrag", function() drop(i) end)
    b:SetScript("OnClick", function()
      if drop(i) then return end
      if db().slots[i] then
        chosen = db().slots[i]
        NUF:RefreshOptions()
      end
    end)
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function(self)
      local entry = db().slots[i]
      if not entry then return end
      GameTooltip:Hide()
      self.dragging = entry
      self.icon:SetAlpha(0.3)
      local g = ghostFrame()
      g.icon:SetTexture(C_Spell.GetSpellTexture(entry.id))
      g:Show()
    end)
    b:SetScript("OnDragStop", function(self)
      local entry = self.dragging
      self.dragging = nil
      self.icon:SetAlpha(1)
      if ghost then ghost:Hide() end
      if not entry or not self:IsVisible() then return end
      for j, cell in ipairs(cells) do
        if cell:IsMouseOver() then
          chosen = entry
          NUF:MoveIndicator(entry, j)
          NUF:RefreshOptions()
          return
        end
      end
      if not win:IsMouseOver() then
        local nextOne = NUF:RemoveIndicator(entry)
        if chosen == entry then chosen = nextOne end
        NUF:RefreshOptions()
      end
    end)
    b:SetScript("OnEnter", function(self)
      local entry = db().slots[i]
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(entry and entry.name or "Empty")
      if not entry then GameTooltip:AddLine("Drag a spell here from your spellbook.", 1, 1, 1)
      elseif not NUF:IndicatorKnown(entry) then
        GameTooltip:AddLine("You don't have this spell right now, so the bar skips it.", C("hostile"))
      end
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    cells[i] = b
  end
  local help = label(p, "Drag spells in from your spellbook, drag them to sort, drag one out of the window to remove it. Click one to set it up.",
    false, 11, "muted")
  help:SetPoint("TOPLEFT", 0, -74)

  -- the chosen spell
  local one = CreateFrame("Frame", nil, p)
  one:SetPoint("TOPLEFT", 0, -108)
  one:SetSize(710, 176)
  one.noWheel = true
  local name = section(one, "", 0, 0, true)
  local preview = NUF:CreateIndicatorIcon(one)
  preview:SetPoint("TOPLEFT", 14, -36)
  local modes = {}
  for i, m in ipairs({ { "ready", "Ready" }, { "time", "Buff time" }, { "buff", "Buff charges" } }) do
    local b = button(one, m[2], 120, 24, function()
      NUF:IndicatorMode(chosen, m[1])
      chosen.picked = true
      changed()
    end)
    b.kind = "tab"
    b:SetPoint("TOPLEFT", 84 + (i - 1) * 128, -22)
    modes[m[1]] = b
  end
  local what = label(one, "", false, 11, "muted")
  what:SetPoint("TOPLEFT", 84, -54)
  what:SetWidth(600)
  what:SetWordWrap(true)
  slider(one, "Strength", 84, -92, 0, 1, 0.05, function() return chosen and chosen.strength or 0 end, function(v)
    if chosen then chosen.strength = v changed() end
  end, pct):SetWidth(280)
  local color = button(one, "Colour", 120, 24, function()
    local entry = chosen
    local c = entry.color
    colorPicker(c[1], c[2], c[3], function(r, g, b)
      entry.color = { r, g, b }
      changed()
    end)
  end)
  color:SetPoint("TOPLEFT", 400, -96)
  local chip = color:CreateTexture(nil, "OVERLAY")
  chip:SetSize(12, 12)
  chip:SetPoint("LEFT", 8, 0)
  local remove = button(one, "Remove", 120, 24, function()
    chosen = NUF:RemoveIndicator(chosen)
    NUF:RefreshOptions()
  end)
  remove:SetPoint("TOPLEFT", 528, -96)
  toggle(one, "Pulse", 84, -140, function() return chosen and chosen.pulse end, function(v)
    if chosen then chosen.pulse = v changed() end
  end):SetWidth(120)
  local sound = toggle(one, "Sound when ready in a fight", 220, -140, function() return chosen and chosen.sound end,
    function(v) if chosen then chosen.sound = v end end)

  -- the bar
  local y = -300
  section(p, "The bar", 0, y)
  slider(p, "Size", 0, y - 22, 16, 80, 2, function() return db().size end, function(v)
    NUF:SpellBarSize(v)
    NUF:RefreshSpellBar()
  end, px)
  slider(p, "Gap", 380, y - 22, 0, 30, 1, function() return db().gap end, function(v)
    db().gap = v
    NUF:RefreshSpellBar()
  end, px)
  local ways = {}
  for i, w in ipairs({ { false, "Horizontal" }, { true, "Vertical" } }) do
    local b = button(p, w[2], 120, 24, function()
      db().vertical = w[1]
      changed()
    end)
    b.kind = "tab"
    b:SetPoint("TOPLEFT", (i - 1) * 128, y - 68)
    ways[i] = b
  end
  local home = button(p, "Back to the player frame", 200, 24, function() NUF:ResetSpellBarPlace() end)
  home:SetPoint("TOPLEFT", 380, y - 68)
  for i, t in ipairs({ { "Show the bar", "off", true }, { "Glow in fights only", "fightOnly" },
    { "Count the seconds left unused", "seconds" }, { "Chat summary after a fight", "report" } }) do
    toggle(p, t[1], (i - 1) % 2 * 380, y - 106 - math.floor((i - 1) / 2) * 24,
      function() return (db()[t[2]] and true or false) ~= (t[3] or false) end,
      function(v)
        db()[t[2]] = v ~= (t[3] or false)
        NUF:RefreshSpellBar()
      end)
  end
  local move = label(p, "Drag the bar on your screen while this page is open. It stays with your player frame. Kept per character.",
    false, 11, "muted")
  move:SetPoint("TOPLEFT", 0, y - 162)
  indicatorNotice = label(p, "IN COMBAT · CHANGES APPLY WHEN THE FIGHT IS OVER", true, 10, "hostile")
  indicatorNotice:SetPoint("TOPLEFT", 0, y - 184)

  refreshers[#refreshers + 1] = function()
    if not db() then return end
    local found
    for i, cell in ipairs(cells) do
      local entry = db().slots[i]
      if entry and entry == chosen then found = true end
      cell.icon:SetTexture(entry and C_Spell.GetSpellTexture(entry.id) or nil)
      cell.icon:SetDesaturated(entry ~= nil and not NUF:IndicatorKnown(entry))
    end
    if not found then chosen = db().slots[1] end
    for i, cell in ipairs(cells) do
      local fr, fg, fb = C("track")
      local br, bg, bb = C(chosen and db().slots[i] == chosen and "accent" or "border")
      NUF:StyleBox(cell.box, math.min(NUF:Radius(), 8), fr, fg, fb, br, bg, bb, 1, 2)
    end
    one:SetShown(chosen ~= nil)
    if chosen then
      name:SetText(chosen.name:upper())
      NUF:IndicatorPreview(preview, chosen)
      for mode, b in pairs(modes) do
        b.active = chosen.mode == mode
        b:Paint(b.active)
      end
      what:SetText(INDICATOR_HELP[chosen.mode])
      chip:SetColorTexture(chosen.color[1], chosen.color[2], chosen.color[3])
      sound:SetShown(chosen.mode == "ready")
    end
    ways[1].active, ways[2].active = not db().vertical, db().vertical
    for _, b in ipairs({ ways[1], ways[2], color, remove, home }) do b:Paint(b.active) end
    for _, t in ipairs({ help, what, move, name }) do t:SetTextColor(C("muted")) end
    indicatorNotice:SetShown(InCombatLockdown())
  end
end

----------------------------------------------------------------------------------------------------
-- Profiles page: the profiles (who uses which), save as, export / import as one line of text

-- a text field in the window's look
local function inputBox(parent, w, h, multi)
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetSize(w, h)
  holder.box = NUF:CreateBox(holder)
  local eb
  if multi then
    local sf = CreateFrame("ScrollFrame", nil, holder)
    sf:SetPoint("TOPLEFT", 8, -6)
    sf:SetPoint("BOTTOMRIGHT", -8, 6)
    eb = CreateFrame("EditBox", nil, sf)
    eb:SetMultiLine(true)
    eb:SetWidth(w - 16)
    eb:SetHeight(h - 12)
    sf:SetScrollChild(eb)
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, d)
      local max = math.max(0, eb:GetHeight() - self:GetHeight())
      self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - d * 30)))
    end)
    eb:SetScript("OnCursorChanged", function(_, _, y, _, ch)
      local top, view = sf:GetVerticalScroll(), sf:GetHeight()
      y = -y
      if y < top then sf:SetVerticalScroll(y) elseif y + ch > top + view then sf:SetVerticalScroll(y + ch - view) end
    end)
    holder:EnableMouse(true)
    holder:SetScript("OnMouseDown", function() eb:SetFocus() end)
  else
    eb = CreateFrame("EditBox", nil, holder)
    eb:SetPoint("TOPLEFT", 8, 0)
    eb:SetPoint("BOTTOMRIGHT", -8, 0)
  end
  eb:SetAutoFocus(false)
  eb:SetMaxLetters(0)
  eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  holder.edit = eb
  refreshers[#refreshers + 1] = function()
    local sr, sg, sb = C("surface")
    local br, bg, bb = C("border")
    NUF:StyleBox(holder.box, math.min(NUF:Radius(), 6), sr * 0.7, sg * 0.7, sb * 0.7, br, bg, bb, 1)
    NUF:SetFont(eb, multi, multi and 9 or 12)
    eb:SetTextColor(C("text"))
  end
  return holder
end

local function buildProfiles(p)
  local rows, message = {}, nil
  local function say(text, bad)
    message:SetText(text or "")
    message:SetTextColor(C(bad and "hostile" or "incoming"))
  end

  section(p, "Profiles", 0, 0)
  local mine = label(p, "", false, 12)
  mine:SetPoint("TOPLEFT", 0, -20)
  mine:SetWidth(340)
  mine:SetJustifyH("LEFT")

  -- the list: name, who uses it, use / delete
  local refresh
  for i = 1, 12 do
    local r = CreateFrame("Frame", nil, p)
    r:SetSize(340, 26)
    r:SetPoint("TOPLEFT", 0, -46 - (i - 1) * 30)
    r.box = NUF:CreateBox(r)
    r.name = label(r, "", false, 12)
    r.name:SetPoint("TOPLEFT", 10, -3)
    r.name:SetWidth(140)
    r.users = label(r, "", true, 9)
    r.users:SetPoint("BOTTOMLEFT", 10, 3)
    r.users:SetWidth(140)
    -- copy: takes this profile's settings over into the one in use (asks once more)
    r.copy = button(r, "Copy", 58, 20, function()
      if r.copyArmed then
        local ok, err = NUF:CopyProfileFrom(r.profile)
        if not ok then say(err, true) end
      else
        r.copyArmed = true
        r.copy.text:SetText("Sure?")
        r.copy.warn = true
        r.copy:Paint(false)
        say(("copy %s into %s? its settings replace yours, then a reload"):format(r.profile, NUF:ProfileName()))
      end
    end)
    r.copy:SetPoint("RIGHT", -132, 0)
    r.use = button(r, "Use", 58, 20, function() NUF:UseProfile(r.profile) end)
    r.use:SetPoint("RIGHT", -69, 0)
    r.del = button(r, "Delete", 58, 20, function()
      if r.armed then
        local ok, err = NUF:DeleteProfile(r.profile)
        say(ok and ("deleted: " .. r.profile) or err, not ok)
        refresh()
      else
        r.armed = true
        r.del.text:SetText("Sure?")
        r.del.warn = true
        r.del:Paint(false)
      end
    end)
    r.del:SetPoint("RIGHT", -6, 0)
    rows[i] = r
  end

  -- save as
  local saveLabel = label(p, "Save the current settings as a new profile", false, 12)
  local saveName = inputBox(p, 200, 24)
  local saveBtn = button(p, "Save as", 130, 24, function()
    local name = saveName.edit:GetText()
    local ok, err = NUF:SaveProfileAs(name)
    if ok then
      saveName.edit:SetText("")
      saveName.edit:ClearFocus()
      say("saved: " .. name .. " · " .. (NUF.charKey:match("^(.-) %- ") or "") .. " uses it now")
    else
      say(err, true)
    end
  end)
  saveName.edit:SetScript("OnEnterPressed", function() saveBtn:Click() end)

  refresh = function()
    local names = NUF:ProfileNames()
    local current = NUF:ProfileName()
    mine:SetText(("%s uses |cff%s%s|r"):format(NUF.charKey:match("^(.-) %- ") or NUF.charKey,
      (function() local r, g, b = C("accent") return ("%02x%02x%02x"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5)) end)(), current))
    mine:SetTextColor(C("text"))
    local shown = 0
    for i, r in ipairs(rows) do
      local name = names[i]
      r:SetShown(name ~= nil)
      if name then
        shown = i
        r.profile = name
        r.armed, r.copyArmed = false, false
        r.del.text:SetText("Delete")
        r.del.warn = nil
        r.copy.text:SetText("Copy")
        r.copy.warn = nil
        local active = name == current
        r.name:SetText(name)
        r.name:SetTextColor(C(active and "accent" or "text"))
        local users = NUF:ProfileUsers(name)
        r.users:SetText(#users > 0 and table.concat(users, ", ") or "not in use")
        r.users:SetTextColor(C("muted"))
        r.use:SetShown(not active)
        r.del:SetShown(not active)
        r.copy:SetShown(not active)
        r.copy:Paint(false)
        r.use:Paint(false)
        r.del:Paint(false)
        local sr, sg, sb = C("surface")
        local br, bg, bb = C(active and "accent" or "border")
        NUF:StyleBox(r.box, math.min(NUF:Radius(), 6), sr, sg, sb, br, bg, bb, 1, 1, active and 1 or 0.6)
      end
    end
    local y = -46 - shown * 30 - 16
    saveLabel:ClearAllPoints()
    saveLabel:SetPoint("TOPLEFT", 0, y)
    saveLabel:SetTextColor(C("text"))
    saveName:ClearAllPoints()
    saveName:SetPoint("TOPLEFT", 0, y - 20)
    saveBtn:ClearAllPoints()
    saveBtn:SetPoint("LEFT", saveName, "RIGHT", 10, 0)
    saveBtn:Paint(false)
  end
  refreshers[#refreshers + 1] = refresh

  -- right: share
  local rx = 380
  section(p, "Share", rx, 0)
  local help = label(p, "Export puts the current profile into the box as one line: copy it with Ctrl+A, Ctrl+C "
    .. "and post it (guild chat, Discord). To take one over, paste it into the box, name it and import. "
    .. "Click casting stays per character and isn't shared.", false, 11, "muted")
  help:SetPoint("TOPLEFT", rx, -20)
  help:SetWidth(330)
  help:SetJustifyH("LEFT")
  help:SetWordWrap(true)
  local text = inputBox(p, 330, 200, true)
  text:SetPoint("TOPLEFT", rx, -86)
  local export = button(p, "Export current", 140, 24, function()
    text.edit:SetText(NUF:ExportProfile())
    text.edit:SetFocus()
    text.edit:HighlightText()
    say("copy it with Ctrl+C")
  end)
  export:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -10)
  local importLabel = label(p, "Import as", false, 12)
  importLabel:SetPoint("TOPLEFT", export, "BOTTOMLEFT", 0, -16)
  local importName = inputBox(p, 180, 24)
  importName:SetPoint("TOPLEFT", importLabel, "BOTTOMLEFT", 0, -6)
  local import = button(p, "Import", 140, 24, function()
    local name = importName.edit:GetText()
    local ok, err = NUF:ImportProfile(name, text.edit:GetText())
    if ok then
      say("imported: " .. name .. " · press Use to switch to it")
      importName.edit:SetText("")
      text.edit:SetText("")
      refresh()
    else
      say(err, true)
    end
  end)
  import:SetPoint("LEFT", importName, "RIGHT", 10, 0)
  message = label(p, "", true, 10, "incoming")
  message:SetPoint("TOPLEFT", importName, "BOTTOMLEFT", 0, -14)
  message:SetWidth(330)
  message:SetJustifyH("LEFT")
  local note = label(p, "Use: switch to that profile. Copy: take its settings over into yours. Both reload the "
    .. "interface; Save as doesn't.", false, 11, "muted")
  note:SetPoint("BOTTOMLEFT", 0, 0)
  refreshers[#refreshers + 1] = function()
    help:SetTextColor(C("muted"))
    importLabel:SetTextColor(C("text"))
    note:SetTextColor(C("muted"))
    export:Paint(false)
    import:Paint(false)
  end
end

----------------------------------------------------------------------------------------------------
-- window

local currentTab = 1
local function selectTab(i)
  currentTab = i
  for n, page in ipairs(pages) do page:SetShown(n == i) end
  for n, t in ipairs(tabs) do
    t.active = n == i
    t:Paint(t.active)
  end
end

local function build()
  win = CreateFrame("Frame", "NodoUnitFramesOptions", UIParent)
  win:SetSize(W, H)
  local pos = NUF.db.optionsPos
  if pos then win:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else win:SetPoint("CENTER") end
  win:SetFrameStrata("DIALOG")
  win:SetMovable(true)
  win:EnableMouse(true)
  win:SetClampedToScreen(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint(1)
    NUF.db.optionsPos = { p, rp, math.floor(x + 0.5), math.floor(y + 0.5) }
  end)
  tinsert(UISpecialFrames, "NodoUnitFramesOptions")
  win.box = NUF:CreateBox(win)

  local over = label(win, "UNIT FRAMES · WOW FOREVER · " .. NUF.version, true, 10)
  over:SetPoint("TOPLEFT", 28, -22)
  local title = label(win, "NodoUnitFrames", false, 22)
  title:SetPoint("TOPLEFT", 28, -38)
  local plaque
  if NUF.blizzard then
    -- the name on a plaque over the top edge, like the game's dialogs
    plaque = CreateFrame("Frame", nil, win)
    plaque:SetSize(280, 38)
    plaque:SetPoint("CENTER", win, "TOP", 0, -2)
    plaque.box = NUF:CreateBox(plaque)
    title:SetParent(plaque)
    title:ClearAllPoints()
    title:SetPoint("CENTER")
    NUF:SetFont(title, false, 18)
    over:SetText("Unit frames · WoW Forever · " .. NUF.version)
  end
  -- close: an X drawn from two lines (the font's × is tiny)
  local close = button(win, "", 28, 28, function() win:Hide() end)
  close:SetPoint("TOPRIGHT", -20, -20)
  close.lines = {}
  for i, angle in ipairs({ math.pi / 4, -math.pi / 4 }) do
    local l = close:CreateTexture(nil, "OVERLAY")
    l:SetColorTexture(1, 1, 1)
    l:SetSize(14, 2)
    l:SetPoint("CENTER")
    l:SetRotation(angle)
    close.lines[i] = l
  end

  -- lock, above the tabs at the right (lines up with the last tab's right edge)
  local lockRight = 28 - TAB_GAP
  for _, t in ipairs(TABS) do lockRight = lockRight + t[2] + TAB_GAP end
  miniToggle(win, lockRight - 30, -48, function() return NUF.db.locked end, function(v) NUF:SetLocked(v) end)
  local lockLabel = label(win, caps("Lock"), true, 10)
  lockLabel:SetPoint("TOPRIGHT", win, "TOPLEFT", lockRight - 38, -50)
  refreshers[#refreshers + 1] = function() lockLabel:SetTextColor(C("muted")) end

  tabs, pages = {}, {}
  local x = 28
  for i, tab in ipairs(TABS) do
    local t = button(win, tab[1], tab[2], 26, function() selectTab(i) end)
    t.kind = "tab"
    t:SetPoint("TOPLEFT", x, -76)
    x = x + tab[2] + TAB_GAP
    tabs[i] = t
    local page = CreateFrame("Frame", nil, win)
    page:SetPoint("TOPLEFT", 28, -120)
    page:SetPoint("BOTTOMRIGHT", -28, 22)
    pages[i] = page
  end
  buildLook(scrollArea(pages[1], 0, W - 56, 0))
  buildFrames(pages[2])
  buildGroup(pages[3])
  buildColours(scrollArea(pages[4], 0, W - 56, 0))
  buildBindings(pages[5])
  local indicators = scrollArea(pages[6], 0, W - 56, 0)
  buildIndicators(indicators)
  pages[6]:SetScript("OnShow", function() NUF:EditSpellBar(true) end)
  pages[6]:SetScript("OnHide", function() NUF:EditSpellBar(false) if ghost then ghost:Hide() end end)
  buildProfiles(pages[7])
  refreshers[#refreshers + 1] = function()
    local sr, sg, sb = C("surface")
    local br, bg, bb = C("border")
    NUF:StyleBox(win.box, math.min(NUF:Radius() + 6, 16), sr * 0.85, sg * 0.85, sb * 0.85, br, bg, bb, 0.97)
    over:SetTextColor(C("muted"))
    title:SetTextColor(C("title"))
    if plaque then
      local r, g, b = C("ring")
      NUF:StyleBox(plaque.box, 6, sr * 1.9, sg * 1.9, sb * 1.9, r, g, b, 1)
    end
    close:Paint(false)
    for _, l in ipairs(close.lines) do l:SetVertexColor(C("title")) end
    for _, t in ipairs(tabs) do t:Paint(t.active) end
  end
  -- never taller than the screen (the tables scroll instead)
  local function room() return UIParent:GetHeight() / (win:GetScale() or 1) - 20 end
  local function fit()
    win:SetHeight(math.max(360, math.min(NUF.db.optionsHeight or H, room())))
  end
  -- resize (height): the striped corner at the bottom right
  win:SetResizable(true)
  local grip = CreateFrame("Button", nil, win)
  grip:SetSize(16, 16)
  grip:SetPoint("BOTTOMRIGHT", -8, 8)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  grip:SetScript("OnMouseDown", function()
    local maxH = math.max(360, room())
    if win.SetResizeBounds then win:SetResizeBounds(W, 360, W, maxH)
    else win:SetMinResize(W, 360) win:SetMaxResize(W, maxH) end
    win:StartSizing("BOTTOMRIGHT")
  end)
  grip:SetScript("OnMouseUp", function()
    win:StopMovingOrSizing()
    win:SetWidth(W)
    NUF.db.optionsHeight = math.floor(win:GetHeight() + 0.5)
    local p, _, rp, x, y = win:GetPoint(1)
    NUF.db.optionsPos = { p, rp, math.floor(x + 0.5), math.floor(y + 0.5) }
  end)
  refreshers[#refreshers + 1] = function()
    for _, t in ipairs({ grip:GetNormalTexture(), grip:GetPushedTexture() }) do t:SetVertexColor(C("muted")) end
  end
  win:SetScript("OnShow", function() fit() NUF:RefreshOptions() end)
  win:RegisterEvent("UI_SCALE_CHANGED")
  win:RegisterEvent("DISPLAY_SIZE_CHANGED")
  win:RegisterEvent("PLAYER_REGEN_DISABLED")
  win:RegisterEvent("PLAYER_REGEN_ENABLED")
  win:SetScript("OnEvent", function(_, event)
    if event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then fit() return end
    if win:IsShown() and notice then notice:SetShown(InCombatLockdown()) end
    if indicatorNotice then indicatorNotice:SetShown(InCombatLockdown()) end
  end)
  win:HookScript("OnHide", function() if popup then popup:Hide() end end)
  selectTab(currentTab)
  -- (a new frame starts shown: hidden here, so the first Show runs OnShow and paints everything)
  win:Hide()
end

function NUF:RefreshOptions()
  if not win then return end
  for _, fn in ipairs(refreshers) do fn() end
end

-- fonts changed: the window is drawn again with them
function NUF:RebuildOptions()
  if not win then return end
  local shown = win:IsShown()
  win:Hide()
  win:SetParent(nil)
  win = nil
  notice, sideTabs, popup, reloadNote, indicatorNotice = nil, nil, nil, nil, nil
  wipe(slots)
  wipe(refreshers)
  _G.NodoUnitFramesOptions = nil
  build()
  if shown then win:Show() end
end

-- page: the tab to show (by name)
function NUF:ToggleOptions(page)
  if not win then build() end
  for i, t in ipairs(TABS) do if t[1] == page then selectTab(i) end end
  if win:IsShown() then win:Hide() else win:Show() end
end

-- a page in the game's settings with a button to the window
function NUF:RegisterSettingsPanel()
  if not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
  local panel = CreateFrame("Frame")
  local t = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  t:SetPoint("TOPLEFT", 16, -16)
  t:SetText("NodoUnitFrames")
  local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  open:SetSize(180, 26)
  open:SetPoint("TOPLEFT", 16, -50)
  open:SetText("Open settings (/nuf)")
  open:SetScript("OnClick", function()
    if HideUIPanel and SettingsPanel then HideUIPanel(SettingsPanel) end
    NUF:ToggleOptions()
  end)
  pcall(function()
    local cat = Settings.RegisterCanvasLayoutCategory(panel, "NodoUnitFrames")
    Settings.RegisterAddOnCategory(cat)
  end)
end

----------------------------------------------------------------------------------------------------
-- minimap button: the totem. Left click: settings; right click: lock / unlock; drag it around the
-- minimap's edge.

local mmButton

local function placeMinimapButton()
  local a = math.rad(NUF.db.minimapAngle or 200)
  local r = Minimap:GetWidth() / 2 + 5
  mmButton:ClearAllPoints()
  mmButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

function NUF:CreateMinimapButton()
  if mmButton or not Minimap then return end
  local b = CreateFrame("Button", "NodoUnitFramesMinimapButton", Minimap)
  mmButton = b
  b:SetSize(31, 31)
  b:SetFrameStrata("MEDIUM")
  b:SetFrameLevel(Minimap:GetFrameLevel() + 8)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:RegisterForDrag("LeftButton")
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
  bg:SetSize(22, 22)
  bg:SetPoint("CENTER")
  local icon = b:CreateTexture(nil, "ARTWORK")
  icon:SetTexture(NUF.MEDIA .. "MinimapIcon")
  icon:SetSize(21, 21)
  icon:SetPoint("CENTER")
  b.icon = icon
  local border = b:CreateTexture(nil, "OVERLAY")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetSize(53, 53)
  border:SetPoint("TOPLEFT")
  b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  b:SetScript("OnMouseDown", function() icon:SetSize(19, 19) end)
  b:SetScript("OnMouseUp", function() icon:SetSize(21, 21) end)
  b:SetScript("OnClick", function(_, mouse)
    if mouse == "RightButton" then NUF:SetLocked(not NUF.db.locked) else NUF:ToggleOptions() end
  end)
  b:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
      local mx, my = Minimap:GetCenter()
      local cx, cy = GetCursorPosition()
      local sc = Minimap:GetEffectiveScale()
      NUF.db.minimapAngle = math.deg(math.atan2(cy / sc - my, cx / sc - mx)) % 360
      placeMinimapButton()
    end)
  end)
  b:SetScript("OnDragStop", function(self)
    self:SetScript("OnUpdate", nil)
    icon:SetSize(21, 21)
  end)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("NodoUnitFrames")
    GameTooltip:AddLine("Left click: settings", 1, 1, 1)
    GameTooltip:AddLine("Right click: " .. (NUF.db.locked and "unlock frames" or "lock frames"), 1, 1, 1)
    GameTooltip:AddLine("Drag: move this button", 0.7, 0.7, 0.7)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  self:UpdateMinimapButton()
end

function NUF:UpdateMinimapButton()
  if not mmButton then return end
  placeMinimapButton()
  mmButton:SetShown(self.db.minimapButton)
end
