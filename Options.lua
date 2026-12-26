-- Settings window (/nuf): look (sizes, switches, health text, colours) and click casting.
-- Drawn in the same look as the frames; everything applies at once (secure parts after combat).
local _, NUF = ...

local W, H = 780, 720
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

local function section(parent, text, x, y)
  local fs = label(parent, text:upper(), true, 10)
  fs:SetPoint("TOPLEFT", x, y)
  return fs
end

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
    local fr, fg, fb = C(active and "health" or "surface")
    local br, bg, bb = C(active and "health" or self.warn and "hostile" or "border")
    NUF:StyleBox(self.box, math.min(NUF.db.radius, math.floor(self:GetHeight() / 2)), fr, fg, fb, br, bg, bb, 1)
    self.text:SetTextColor(C(active and "ink" or "text"))
  end
  b:SetScript("OnEnter", function(self) local r, g, bl = C("health") self.box.border:SetVertexColor(r, g, bl, 1) end)
  b:SetScript("OnLeave", function(self) self:Paint(self.active) end)
  b:SetScript("OnClick", onClick)
  b:Paint(false)
  return b
end

-- a slider: label, track, round knob, value
local function slider(parent, text, x, y, min, max, step, get, set, fmt)
  local f = CreateFrame("Frame", nil, parent)
  f:SetPoint("TOPLEFT", x, y)
  f:SetSize(320, 34)
  local name = label(f, text, false, 12)
  name:SetPoint("TOPLEFT")
  local value = label(f, "", true, 10, "incoming")
  value:SetPoint("TOPRIGHT")
  local s = CreateFrame("Slider", nil, f)
  s:SetOrientation("HORIZONTAL")
  s:SetPoint("TOPLEFT", 0, -20)
  s:SetPoint("TOPRIGHT", 0, -20)
  s:SetHeight(14)
  s:SetMinMaxValues(min, max)
  s:SetValueStep(step)
  if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
  s:EnableMouseWheel(true)
  local track = s:CreateTexture(nil, "BACKGROUND")
  track:SetPoint("LEFT")
  track:SetPoint("RIGHT")
  track:SetHeight(6)
  local thumb = s:CreateTexture(nil, "OVERLAY")
  thumb:SetSize(14, 14)
  thumb:SetTexture(NUF.MEDIA .. "Circle")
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
    thumb:SetVertexColor(C("health"))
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
  name:SetPoint("LEFT", track, "RIGHT", 10, 0)
  local function paint()
    local on = get()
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
      NUF.db.colors[key] = { nr, ng, nb }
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
  section(p, "Size", 0, 0)
  local y = -22
  local rows = {
    { "Scale", 0.5, 2, 0.05, "scale", true, pct },
    { "Width", 180, 420, 5, "width", true, px },
    { "Height", 44, 110, 1, "height", true, px },
    { "Target of target width", 120, 320, 5, "totWidth", true, px },
    { "Opacity", 0.2, 1, 0.05, "opacity", false, pct },
    { "Corner radius", 0, 16, 1, "radius", true, px },
    { "Out of range", 0.1, 1, 0.05, "rangeAlpha", false, pct },
  }
  for _, r in ipairs(rows) do
    local get, set = num(r[5], r[6])
    slider(p, r[1], 0, y, r[2], r[3], r[4], get, set, r[7])
    y = y - 40
  end

  section(p, "Show", 380, 0)
  local switches = {
    { "Role icons", "roleIcons" }, { "Class colours", "classColors" }, { "Power bar", "powerBar", true },
    { "Portrait", "portrait", true }, { "Incoming heals", "incomingHeals" }, { "Fade out of range", "fadeOutOfRange" },
    { "Low health in critical colour", "lowHealth" }, { "schweiger.ing fonts", "ownFonts", true },
    { "Hide Blizzard frames", "hideBlizzard" },
  }
  local ty = -22
  for _, s in ipairs(switches) do
    local key, layout = s[2], s[3]
    toggle(p, s[1], 380, ty, function() return db()[key] end, function(v)
      db()[key] = v
      if key == "hideBlizzard" then
        if v then NUF:AfterCombat("blizzard", function() NUF:HideBlizzardFrames() end)
        else NUF:Print("Blizzard's frames come back after /reload") end
      end
      if layout then NUF:Layout() else NUF:Restyle() end
      if key == "ownFonts" then NUF:RebuildOptions() end
    end)
    ty = ty - 24
  end
  local lock = toggle(p, "Frames locked", 380, ty, function() return db().locked end, function(v) NUF:SetLocked(v) end)
  ty = ty - 36

  section(p, "Health text", 380, ty)
  ty = ty - 22
  local modes = { "both", "value", "percent", "none" }
  local modeNames = { both = "Value / max", value = "Value", percent = "Percent", none = "Off" }
  local cycles = {}
  for i, k in ipairs({ { "player", "Player" }, { "target", "Target" }, { "tot", "Target of target" } }) do
    local l = label(p, k[2], false, 12)
    l:SetPoint("TOPLEFT", 380, ty - 4)
    local c = cycle(p, 130, modes, modeNames, function() return db().healthText[k[1]] end, function(v)
      db().healthText[k[1]] = v
      NUF:Restyle()
    end)
    c:SetPoint("TOPLEFT", 380 + 200, ty)
    cycles[i] = c
    refreshers[#refreshers + 1] = function() l:SetTextColor(C("text")) c:Refresh() end
    ty = ty - 28
  end

  local cy = math.min(-22 - 40 * #rows, ty) - 14
  section(p, "Colours", 0, cy)
  cy = cy - 22
  for i, c in ipairs(NUF.COLOR_KEYS) do
    local col, row = (i - 1) % 4, math.floor((i - 1) / 4)
    swatch(p, c[1], c[2], col * 180, cy - row * 28)
  end
  local reset = button(p, "Reset to schweiger.ing", 190, 24, function()
    wipe(NUF.db.colors)
    NUF:Restyle()
    NUF:RefreshOptions()
  end)
  reset:SetPoint("TOPLEFT", 0, cy - 4 * 28 - 6)
  refreshers[#refreshers + 1] = function() reset:Paint(false) end
end

----------------------------------------------------------------------------------------------------
-- Click casting page

local function editbox(parent, w)
  local e = CreateFrame("EditBox", nil, parent)
  e:SetSize(w, 22)
  e:SetAutoFocus(false)
  e:SetTextInsets(7, 7, 0, 0)
  NUF:SetFont(e, false, 11)
  e.box = NUF:CreateBox(e, "BACKGROUND")
  e.hint = label(e, "", true, 9)
  e.hint:SetPoint("LEFT", 7, 0)
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  e:HookScript("OnTextChanged", function(self) self.hint:SetShown(self:GetText() == "") end)
  function e:Paint()
    local fr, fg, fb = C("track")
    local br, bg, bb = C("border")
    NUF:StyleBox(self.box, math.min(NUF.db.radius, 6), fr * 0.8, fg * 0.8, fb * 0.8, br, bg, bb, 1)
    self:SetTextColor(C("text"))
    self.hint:SetTextColor(C("muted"))
  end
  return e
end

-- a spell from the spellbook dropped on the box: its name (and rank, if not the highest)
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
  if rank and ranks[#ranks] and ranks[#ranks].rank == rank then rank = nil end -- your highest: "max"
  return name, rank
end

local ROW_H = 32
local rowPool = {}

local function actionCells(row, side, x)
  local cells = {}
  cells.kind = cycle(row, 64, NUF.KINDS, NUF.KIND_NAMES,
    function() return row.binding[side].kind end,
    function(v) row.binding[side].kind = v row:Refresh() NUF:ApplyAllBindings() end)
  cells.kind:SetPoint("LEFT", x, 0)
  cells.spell = editbox(row, 120)
  cells.spell:SetPoint("LEFT", cells.kind, "RIGHT", 6, 0)
  cells.spell.hint:SetText("type or drop a spell")
  cells.rank = editbox(row, 48)
  cells.rank:SetPoint("LEFT", cells.spell, "RIGHT", 4, 0)
  cells.rank:SetNumeric(true)
  cells.rank.hint:SetText("max")

  local function save()
    local a = row.binding[side]
    local name = cells.spell:GetText():match("^%s*(.-)%s*$")
    a.spell = name ~= "" and name or nil
    a.rank = tonumber(cells.rank:GetText())
    NUF:ApplyAllBindings()
  end
  cells.spell:SetScript("OnEditFocusLost", save)
  cells.rank:SetScript("OnEditFocusLost", save)
  local function drop(self)
    local name, rank = cursorSpell()
    if not name then return end
    ClearCursor()
    local a = row.binding[side]
    a.kind, a.spell, a.rank = "spell", name, rank
    row:Refresh()
    NUF:ApplyAllBindings()
  end
  for _, e in ipairs({ cells.spell, cells.rank }) do
    e:SetScript("OnReceiveDrag", drop)
    e:HookScript("OnMouseDown", function(self) if GetCursorInfo() == "spell" then drop(self) end end)
  end
  -- which ranks you know, on the rank box
  cells.rank:SetScript("OnEnter", function(self)
    local a = row.binding[side]
    local ranks = NUF:Ranks(a.spell)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(a.spell or "Rank")
    if #ranks == 0 then
      GameTooltip:AddLine("Not in your spellbook.", 1, 0.4, 0.3)
    else
      GameTooltip:AddLine(("Ranks known: 1 – %d. Empty = your highest."):format(ranks[#ranks].rank), 0.8, 0.8, 0.8, true)
    end
    GameTooltip:Show()
  end)
  cells.rank:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return cells
end

local function makeRow(list)
  local row = CreateFrame("Frame", nil, list)
  row:SetSize(W - 60, ROW_H)
  row.mod = cycle(row, 92, NUF.MODS, NUF.MOD_NAMES, function() return row.binding.mod end,
    function(v) row.binding.mod = v NUF:ApplyAllBindings() NUF:RefreshBindings() end)
  row.mod:SetPoint("LEFT", 0, 0)
  local buttons, buttonNames = {}, {}
  for _, b in ipairs(NUF.BUTTONS) do buttons[#buttons + 1] = b[1] buttonNames[b[1]] = b[2] end
  row.button = cycle(row, 82, buttons, buttonNames, function() return row.binding.button end,
    function(v) row.binding.button = v NUF:ApplyAllBindings() NUF:RefreshBindings() end)
  row.button:SetPoint("LEFT", row.mod, "RIGHT", 6, 0)
  row.help = actionCells(row, "help", 196)
  row.harm = actionCells(row, "harm", 448)
  row.remove = button(row, "×", 24, 22, function()
    for i, b in ipairs(NUF.db.bindings) do
      if b == row.binding then table.remove(NUF.db.bindings, i) break end
    end
    NUF:ApplyAllBindings()
    NUF:RefreshBindings()
  end)
  row.remove:SetPoint("LEFT", 698, 0)
  function row:Refresh()
    self.mod:Refresh()
    self.button:Refresh()
    self.remove:Paint(false)
    for _, side in ipairs({ "help", "harm" }) do
      local cells, a = self[side], self.binding[side]
      cells.kind:Refresh()
      local spell = a.kind == "spell"
      cells.spell:SetShown(spell)
      cells.rank:SetShown(spell)
      cells.spell:Paint()
      cells.rank:Paint()
      cells.spell:SetText(a.spell or "")
      cells.rank:SetText(a.rank and tostring(a.rank) or "")
      cells.spell:SetCursorPosition(0)
    end
  end
  return row
end

local list, notice, dupNote
function NUF:RefreshBindings()
  if not list then return end
  for _, r in ipairs(rowPool) do r:Hide() end
  for i, b in ipairs(self.db.bindings) do
    for _, side in ipairs({ "help", "harm" }) do b[side] = b[side] or { kind = "none" } end
    local row = rowPool[i] or makeRow(list)
    rowPool[i] = row
    row.binding = b
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    row:Refresh()
    row:Show()
  end
  -- the same modifier + button twice: the lower row wins; both are marked
  local count = {}
  for _, b in ipairs(self.db.bindings) do
    local k = b.mod .. "|" .. b.button
    count[k] = (count[k] or 0) + 1
  end
  for i, b in ipairs(self.db.bindings) do
    local dup = count[b.mod .. "|" .. b.button] > 1
    local row = rowPool[i]
    row.mod.warn, row.button.warn = dup, dup
    row.mod:Paint(false)
    row.button:Paint(false)
  end
  if dupNote then
    local any = false
    for _, n in pairs(count) do if n > 1 then any = true end end
    dupNote:SetShown(any)
  end
  list:SetHeight(math.max(1, #self.db.bindings * ROW_H))
  if notice then notice:SetShown(InCombatLockdown()) end
end

local function buildBindings(p)
  local head = {
    { "MODIFIER", 0 }, { "BUTTON", 98 }, { "ON FRIENDS · YOU · PARTY", 196 }, { "RANK", 196 + 64 + 6 + 120 + 4 },
    { "ON ENEMIES", 448 }, { "RANK", 448 + 64 + 6 + 120 + 4 },
  }
  for _, h in ipairs(head) do
    local l = label(p, h[1], true, 9)
    l:SetPoint("TOPLEFT", h[2], 0)
  end
  local scroll = CreateFrame("ScrollFrame", nil, p)
  scroll:SetPoint("TOPLEFT", 0, -18)
  scroll:SetPoint("BOTTOMRIGHT", 0, 70)
  list = CreateFrame("Frame", nil, scroll)
  list:SetSize(W - 60, 1)
  scroll:SetScrollChild(list)
  scroll:EnableMouseWheel(true)
  scroll:SetScript("OnMouseWheel", function(self, d)
    local max = math.max(0, list:GetHeight() - self:GetHeight())
    self:SetVerticalScroll(math.min(max, math.max(0, self:GetVerticalScroll() - d * ROW_H * 2)))
  end)

  local add = button(p, "+ Add binding", 140, 24, function()
    table.insert(NUF.db.bindings, { mod = "shift", button = 3, help = { kind = "none" }, harm = { kind = "none" } })
    NUF:RefreshBindings()
  end)
  add:SetPoint("BOTTOMLEFT", 0, 34)
  local defaults = button(p, "Class defaults", 140, 24, function()
    NUF.db.bindings = NUF:DefaultBindings()
    NUF:ApplyAllBindings()
    NUF:RefreshBindings()
  end)
  defaults:SetPoint("LEFT", add, "RIGHT", 8, 0)
  notice = label(p, "IN COMBAT · CHANGES APPLY WHEN THE FIGHT IS OVER", true, 10, "hostile")
  notice:SetPoint("LEFT", defaults, "RIGHT", 16, 0)
  notice:Hide()
  dupNote = label(p, "ORANGE: SAME KEY TWICE · THE LOWER ROW WINS", true, 10, "hostile")
  dupNote:SetPoint("BOTTOMRIGHT", 0, 40)
  dupNote:Hide()
  local help = label(p, "Drag a spell from your spellbook onto a box, or type its name. Rank empty = your highest rank. "
    .. "Works on the player, target and target-of-target frames. Right click on a choice steps back.", false, 11, "muted")
  help:SetPoint("BOTTOMLEFT", 0, 0)
  help:SetPoint("BOTTOMRIGHT", 0, 0)
  help:SetJustifyH("LEFT")
  help:SetWordWrap(true)
  refreshers[#refreshers + 1] = function()
    add:Paint(false)
    defaults:Paint(false)
    NUF:RefreshBindings()
  end
end

----------------------------------------------------------------------------------------------------
-- window

local function selectTab(i)
  for n, page in ipairs(pages) do page:SetShown(n == i) end
  for n, t in ipairs(tabs) do
    t.active = n == i
    t:Paint(t.active)
  end
end

local function build()
  win = CreateFrame("Frame", "NodoUnitFramesOptions", UIParent)
  win:SetSize(W, H)
  win:SetPoint("CENTER")
  win:SetFrameStrata("DIALOG")
  win:SetMovable(true)
  win:EnableMouse(true)
  win:SetClampedToScreen(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", win.StopMovingOrSizing)
  tinsert(UISpecialFrames, "NodoUnitFramesOptions")
  win.box = NUF:CreateBox(win)

  local over = label(win, "SCHWEIGER.ING LOOK · WOW FOREVER · " .. NUF.version, true, 10)
  over:SetPoint("TOPLEFT", 28, -22)
  local title = label(win, "NodoUnitFrames", false, 22)
  title:SetPoint("TOPLEFT", 28, -38)
  local close = button(win, "×", 26, 26, function() win:Hide() end)
  close:SetPoint("TOPRIGHT", -20, -20)

  tabs, pages = {}, {}
  for i, name in ipairs({ "Look", "Click casting" }) do
    local t = button(win, name, 130, 26, function() selectTab(i) end)
    t:SetPoint("TOPLEFT", 28 + (i - 1) * 138, -76)
    tabs[i] = t
    local page = CreateFrame("Frame", nil, win)
    page:SetPoint("TOPLEFT", 28, -120)
    page:SetPoint("BOTTOMRIGHT", -28, 22)
    pages[i] = page
  end
  buildLook(pages[1])
  buildBindings(pages[2])
  refreshers[#refreshers + 1] = function()
    local sr, sg, sb = C("surface")
    local br, bg, bb = C("border")
    NUF:StyleBox(win.box, math.min(NUF.db.radius + 6, 16), sr * 0.85, sg * 0.85, sb * 0.85, br, bg, bb, 0.97)
    over:SetTextColor(C("muted"))
    title:SetTextColor(C("text"))
    close:Paint(false)
    for _, t in ipairs(tabs) do t:Paint(t.active) end
  end
  win:SetScript("OnShow", function() NUF:RefreshOptions() end)
  win:RegisterEvent("PLAYER_REGEN_DISABLED")
  win:RegisterEvent("PLAYER_REGEN_ENABLED")
  win:SetScript("OnEvent", function() if win:IsShown() and notice then notice:SetShown(InCombatLockdown()) end end)
  selectTab(1)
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
  list, notice, dupNote = nil, nil, nil
  wipe(rowPool)
  wipe(refreshers)
  _G.NodoUnitFramesOptions = nil
  build()
  if shown then win:Show() selectTab(1) end
end

function NUF:ToggleOptions()
  if not win then build() end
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
