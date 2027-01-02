-- Quick menu: the "Quick menu" click-casting action opens this small menu. Raid markers 1-8, remove marker, set / clear focus. Every entry
-- is a secure button, so it works in combat too; opening, filling and closing happen in secure
-- snippets (the restricted environment), never in addon code.
local _, NUF = ...

local SIZE, GAP, PADDING = 24, 4, 8
local menu, header

-- run before a unit frame's click: a keyed Menu click (marked by the bindings as an attribute
-- "nufquick-<help|harm>-<keys><button>") opens the menu for the frame's unit and swallows the click
local PRE_CLICK = [[
  local unit = self:GetAttribute("unit")
  -- (a party pet's cell has its owner's unit plus "pet")
  if not unit and self:GetAttribute("useparent-unit") then
    local p = self:GetParent()
    unit = p and p:GetAttribute("unit")
    if unit then unit = (unit == "player") and "pet" or (unit .. (self:GetAttribute("unitsuffix") or "")) end
  end
  if not unit or not UnitExists(unit) then return end
  local keys = ""
  if IsAltKeyDown() then keys = keys .. "alt-" end
  if IsControlKeyDown() then keys = keys .. "ctrl-" end
  if IsShiftKeyDown() then keys = keys .. "shift-" end
  -- Target with a key: the macro gets the frame's unit as it is now
  local tgt = self:GetAttribute("nuftgt-" .. keys .. button)
  if tgt then self:SetAttribute(tgt, "/target " .. unit) end
  local side = SecureCmdOptionParse("[@" .. unit .. ",harm] harm; help")
  local key = side .. "-" .. keys .. button
  -- (a keyed Game Menu click: passed on to a secure button that opens the game's menu for this unit
  -- (GameMenuButton). Enemies get this quick menu instead: markers and focus, what that menu offers)
  if self:GetAttribute("nufgame-" .. key) and side == "help" then
    -- (party2pet -> partypet2, the usual name)
    local group, n = strmatch(unit, "^(%a+)(%d+)pet$")
    self:GetFrameRef("nufquick"):GetFrameRef("game"):SetAttribute("unit", group and (group .. "pet" .. n) or unit)
    return "nufmenu"
  end
  if not (self:GetAttribute("nufquick-" .. key) or self:GetAttribute("nufgame-" .. key)) then return end
  local m = self:GetFrameRef("nufquick")
  -- the same click again: closes it
  if m:IsShown() and m:GetAttribute("unit") == unit then
    m:Hide()
    return false
  end
  m:SetAttribute("unit", unit)
  for i = 0, 8 do
    m:GetFrameRef("mark" .. i):SetAttribute("macrotext", "/tm [@" .. unit .. "] " .. i)
  end
  m:ClearAllPoints()
  m:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 0, -6)
  -- the focus entries: Set Focus, and Clear Focus beside it while there is a focus. (Whether this unit
  -- is the focus the game doesn't tell a secure snippet: outside fights the addon picks the one that fits)
  m:GetFrameRef("focus"):Show()
  m:GetFrameRef("clear"):Hide()
  if UnitExists("focus") then m:GetFrameRef("clear2"):Show() else m:GetFrameRef("clear2"):Hide() end
  m:Show()
  m:SetAttribute("nufopened", unit)
  m:RegisterAutoHide(1.5)
  return false
]]

-- after an entry's click: the menu closes (the game runs the second snippet only if the first one
-- returns a message)
local PRE_ENTRY = [[ return nil, true ]]
local POST_ENTRY = [[ self:GetParent():Hide() ]]

local function iconButton(parent, texture)
  local b = CreateFrame("Button", nil, parent, "SecureActionButtonTemplate")
  b:SetSize(SIZE, SIZE)
  b:RegisterForClicks("AnyUp")
  b:SetAttribute("useOnKeyDown", false)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("CENTER")
  b.icon:SetSize(SIZE - 6, SIZE - 6)
  b.hl = b:CreateTexture(nil, "BACKGROUND")
  b.hl:SetAllPoints()
  b.hl:Hide()
  b:SetScript("OnEnter", function(self) self.hl:Show() end)
  b:SetScript("OnLeave", function(self) self.hl:Hide() end)
  b.icon:SetTexture(texture)
  header:WrapScript(b, "OnClick", PRE_ENTRY, POST_ENTRY)
  return b
end

local function markerTexture(index)
  if index == 0 then return "Interface\\Buttons\\UI-GroupLoot-Pass-Up" end
  return "Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. index
end

local function entry(index)
  local b = iconButton(menu, markerTexture(index))
  b:SetAttribute("type", "macro")
  SecureHandlerSetFrameRef(menu, "mark" .. index, b)
  return b
end

-- the second row: SET FOCUS, or CLEAR FOCUS in its place / beside it
local function focusEntry(label, x, width)
  local b = CreateFrame("Button", nil, menu, "SecureActionButtonTemplate")
  b:SetPoint("TOPLEFT", x, -PADDING - SIZE - GAP - 4)
  b:SetSize(width, SIZE)
  b:RegisterForClicks("AnyUp")
  b:SetAttribute("useOnKeyDown", false)
  b.hl = b:CreateTexture(nil, "BACKGROUND")
  b.hl:SetAllPoints()
  b.hl:Hide()
  b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.text:SetPoint("LEFT", 6, 0)
  b.text:SetText(label)
  b:SetScript("OnEnter", function(self) self.hl:Show() end)
  b:SetScript("OnLeave", function(self) self.hl:Hide() end)
  header:WrapScript(b, "OnClick", PRE_ENTRY, POST_ENTRY)
  return b
end

-- outside fights: the open menu shows only the focus entry that fits its unit. In a fight addon code
-- may not touch secure buttons, and a hidden answer can't be used: then the snippet's choice stays
local function pickFocusEntry()
  if not menu or InCombatLockdown() or not menu:IsShown() then return end
  local unit = menu:GetAttribute("unit")
  local ok, same = pcall(UnitIsUnit, unit, "focus")
  if not ok or NUF.issecret(same) then return end
  menu.focus:SetShown(not same)
  menu.clear:SetShown(same and true or false)
  menu.clear2:Hide()
end

-- Game Menu on a click with a key. On a unit button the game refuses "togglemenu" with a key held, on
-- a plain secure button it doesn't: the unit button passes the click on to this one ("click"), and the
-- game opens its menu itself. (Opened from addon code it taints the game's menu system until a reload,
-- and other menus then fail in fights: the damage meter's, for one.) Only out of fights
local gameMenu
function NUF:GameMenuButton()
  if gameMenu then return gameMenu end
  -- (shown, but nothing to see or hit: the game closes a menu whose owner is hidden)
  gameMenu = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
  gameMenu:SetSize(1, 1)
  gameMenu:SetPoint("TOPLEFT")
  gameMenu:EnableMouse(false)
  gameMenu:RegisterForClicks("AnyUp")
  gameMenu:SetAttribute("useOnKeyDown", false)
  gameMenu:SetAttribute("type", "togglemenu")
  return gameMenu
end

function NUF:CreateQuickMenu()
  if menu then return end
  if InCombatLockdown() then
    self:AfterCombat("quickmenu", function() self:CreateQuickMenu() end)
    return
  end
  header = header or CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
  menu = CreateFrame("Frame", "NodoUnitFramesQuickMenu", UIParent, "SecureHandlerBaseTemplate")
  menu:SetFrameStrata("DIALOG")
  menu:EnableMouse(true)
  menu:Hide()
  menu.box = NUF:CreateBox(menu)
  local w = PADDING * 2 + 9 * SIZE + 8 * GAP
  menu:SetSize(w, PADDING * 2 + SIZE * 2 + GAP + 4)
  menu.entries = {}
  -- markers 1-8, then "remove"
  for i = 1, 9 do
    local index = i <= 8 and i or 0
    local b = entry(index)
    b:SetPoint("TOPLEFT", PADDING + (i - 1) * (SIZE + GAP), -PADDING)
    menu.entries[#menu.entries + 1] = b
  end
  -- focus (the row ends before the ×: nothing may take its clicks)
  local half = math.floor((w - 2 * PADDING - SIZE - 2 * GAP) / 2)
  menu.focus = focusEntry("SET FOCUS", PADDING, half)
  menu.focus:SetAttribute("type", "focus")
  menu.focus:SetAttribute("useparent-unit", true)
  menu.clear = focusEntry("CLEAR FOCUS", PADDING, half)
  menu.clear2 = focusEntry("CLEAR FOCUS", PADDING + half + GAP, half)
  for _, b in ipairs({ menu.clear, menu.clear2 }) do
    b:SetAttribute("type", "macro")
    b:SetAttribute("macrotext", "/clearfocus")
    b:Hide()
  end
  SecureHandlerSetFrameRef(menu, "game", self:GameMenuButton())
  for _, key in ipairs({ "focus", "clear", "clear2" }) do SecureHandlerSetFrameRef(menu, key, menu[key]) end
  menu:SetScript("OnShow", pickFocusEntry)
  menu:SetScript("OnAttributeChanged", function(_, name) if name == "nufopened" then pickFocusEntry() end end)
  local watch = CreateFrame("Frame")
  watch:RegisterEvent("PLAYER_FOCUS_CHANGED")
  watch:RegisterEvent("PLAYER_TARGET_CHANGED")
  watch:SetScript("OnEvent", pickFocusEntry)
  -- close: the ×, Esc while the menu is open, or the same click again
  local close = CreateFrame("Button", "NodoUnitFramesQuickMenuClose", menu, "SecureHandlerClickTemplate")
  close:SetSize(SIZE, SIZE)
  close:SetPoint("TOPRIGHT", -PADDING, -PADDING - SIZE - GAP - 4)
  close:RegisterForClicks("AnyUp")
  close:SetAttribute("_onclick", [[ self:GetParent():Hide() ]])
  close.text = close:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  close.text:SetPoint("CENTER")
  close.text:SetText("×")
  close.hl = close:CreateTexture(nil, "BACKGROUND")
  close.hl:SetAllPoints()
  close.hl:Hide()
  close:SetScript("OnEnter", function(self) self.hl:Show() end)
  close:SetScript("OnLeave", function(self) self.hl:Hide() end)
  menu.close = close
  SecureHandlerSetFrameRef(menu, "close", close)
  header:WrapScript(menu, "OnShow", [[ self:SetBindingClick(true, "ESCAPE", "NodoUnitFramesQuickMenuClose") ]])
  header:WrapScript(menu, "OnHide", [[ self:ClearBindings() ]])
  -- the rest of the game's unit menu (role, party, PvP, loot ...). Opened by the addon, so the game
  -- blocks the few entries only it may run (markers, focus: those are the secure ones above)
  local more = CreateFrame("Button", nil, menu)
  more:SetPoint("TOPRIGHT", -PADDING, -PADDING - SIZE - GAP - 4)
  more:SetSize((w - 2 * PADDING - GAP) / 2, SIZE)
  more.hl = more:CreateTexture(nil, "BACKGROUND")
  more.hl:SetAllPoints()
  more.hl:Hide()
  more.text = more:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  more.text:SetPoint("LEFT", 6, 0)
  more.text:SetText("MORE …")
  more:SetScript("OnEnter", function(self) self.hl:Show() end)
  more:SetScript("OnLeave", function(self) self.hl:Hide() end)
  menu.more = more
  more:Hide() -- (opened the game's menu from the addon: see GameMenuButton)
  self.quickMenuReady = true
  for _, f in ipairs(self.groupButtons or {}) do self:AddQuickMenuTo(f) end
  for _, f in pairs(self.frames) do
    SecureHandlerSetFrameRef(f, "nufquick", menu)
    header:WrapScript(f, "OnClick", PRE_CLICK)
  end
  self:StyleQuickMenu()
end

function NUF:StyleQuickMenu()
  if not menu then return end
  local sr, sg, sb = self:Color("surface")
  local br, bg, bb = self:Color("border")
  NUF:StyleBox(menu.box, math.min(NUF:Radius(), 10), sr, sg, sb, br, bg, bb, 0.97)
  local tr, tg, tb = self:Color("track")
  for _, b in ipairs(menu.entries) do
    self:ShapeTexture(b.hl, math.min(NUF:Radius(), 6))
    b.hl:SetVertexColor(tr, tg, tb, 1)
  end
  for _, b in ipairs({ menu.focus, menu.clear, menu.clear2, menu.more, menu.close }) do
    self:ShapeTexture(b.hl, math.min(NUF:Radius(), 6))
    b.hl:SetVertexColor(tr, tg, tb, 1)
    self:SetFont(b.text, true, b == menu.close and 14 or 10)
    b.text:SetTextColor(self:Color("text"))
  end
end

-- a frame made later (a group cell): the same click snippet (out of combat)
function NUF:AddQuickMenuTo(f)
  if not menu or f.nufQuick then return end
  f.nufQuick = true
  SecureHandlerSetFrameRef(f, "nufquick", menu)
  header:WrapScript(f, "OnClick", PRE_CLICK)
end

----------------------------------------------------------------------------------------------------
-- ground markers (the coloured pillars): a small icon of its own, to be put anywhere. A click opens a
-- row beside it, also in fights (secure snippets again). Left click on a marker takes the pillar up
-- and the mouse places it (one that stands moves there), right click removes it, the last entry removes
-- all. In a raid the game lets only the leader and assistants do this

-- in the order of the target markers. The game numbers the pillars its own way: star, circle, diamond,
-- triangle, moon, square, cross, skull
local PILLARS = {
  { 5, 1, 0.9, 0.2 }, { 6, 1, 0.5, 0.1 }, { 3, 0.75, 0.3, 0.95 }, { 2, 0.2, 0.85, 0.2 },
  { 7, 0.75, 0.85, 0.95 }, { 1, 0.2, 0.6, 1 }, { 4, 0.95, 0.2, 0.15 }, { 8, 0.95, 0.95, 0.9 },
}
local PILLAR_POS = { "LEFT", "UIParent", "LEFT", 40, 0 }
local STRIP = 13 -- the icon's right part, with the arrow
local pillars

-- the arrow points to where the row opens, and back while it's open
local function pillarArrow()
  if not pillars then return end
  if (pillars.toLeft or false) ~= pillars.panel:IsShown() then
    pillars.arrow:SetTexCoord(1, 0, 0, 1)
  else
    pillars.arrow:SetTexCoord(0, 1, 0, 1)
  end
end

local function pillarTip(self)
  GameTooltip:SetOwner(self, "ANCHOR_TOP")
  if self.pillar then
    GameTooltip:AddLine("Left click: place", 1, 1, 1)
    GameTooltip:AddLine("Right click: remove", 1, 1, 1)
  else
    GameTooltip:AddLine("Remove all ground markers", 1, 1, 1)
  end
  GameTooltip:Show()
end

local function pillarEntry(parent, index)
  local b = iconButton(parent, markerTexture(index))
  local p = PILLARS[index]
  if p then
    -- left: as the game's own raid bar does it, take away the one that stands, then place. By macro,
    -- because the secure action "worldmarker" does only one of the two per click
    b:SetAttribute("*type1", "macro")
    b:SetAttribute("*macrotext1", (SLASH_CLEAR_WORLD_MARKER1 or "/cwm") .. " " .. p[1] .. "\n"
      .. (SLASH_WORLD_MARKER1 or "/wm") .. " " .. p[1])
    b:SetAttribute("*type2", "worldmarker")
    b:SetAttribute("*action2", "clear")
    b:SetAttribute("marker", p[1])
    -- the icon small on top of a pillar in its colour
    b.icon:ClearAllPoints()
    b.icon:SetPoint("TOP", 0, -1)
    b.icon:SetSize(12, 12)
    b.pillar = b:CreateTexture(nil, "ARTWORK")
    b.pillar:SetPoint("BOTTOM", 0, 2)
    b.pillar:SetSize(6, SIZE - 16)
    b.pillar:SetColorTexture(p[2], p[3], p[4], 1)
  else
    -- remove all ("clear" without a marker): three grey pillars behind the red cross, so that it
    -- doesn't look like a button that closes the row
    b:SetAttribute("type", "worldmarker")
    b:SetAttribute("action", "clear")
    b.icon:SetDrawLayer("OVERLAY")
    b.icon:SetSize(14, 14)
    for i = -1, 1 do
      local t = b:CreateTexture(nil, "ARTWORK")
      t:SetPoint("BOTTOM", i * 7, 2)
      t:SetSize(4, i == 0 and SIZE - 5 or SIZE - 10)
      t:SetColorTexture(0.6, 0.6, 0.6, 1)
    end
  end
  b:HookScript("OnEnter", pillarTip)
  b:HookScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

function NUF:CreatePillars()
  if pillars then return end
  if InCombatLockdown() then
    self:AfterCombat("pillars", function() self:CreatePillars() end)
    return
  end
  header = header or CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
  local b = CreateFrame("Button", "NodoUnitFramesPillars", UIParent, "SecureHandlerClickTemplate")
  b:SetSize(28 + STRIP, 28)
  b:SetFrameStrata("MEDIUM")
  b:SetClampedToScreen(true)
  b:SetMovable(true)
  b:RegisterForClicks("AnyUp")
  b:RegisterForDrag("LeftButton")
  b.box = NUF:CreateBox(b)
  -- the icon: a UFO (white, coloured in StylePillars), and a narrow strip on its right with the arrow
  b.sign = b:CreateTexture(nil, "ARTWORK")
  b.sign:SetTexture(NUF.path .. "Media\\Ufo")
  b.sign:SetSize(24, 24)
  b.sign:SetPoint("LEFT", 3, 0)
  b.line = b:CreateTexture(nil, "ARTWORK")
  b.line:SetWidth(1)
  b.line:SetPoint("TOPRIGHT", -STRIP, -2)
  b.line:SetPoint("BOTTOMRIGHT", -STRIP, 2)
  b.arrow = b:CreateTexture(nil, "ARTWORK")
  b.arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
  b.arrow:SetSize(12, 12)
  b.arrow:SetPoint("CENTER", b, "RIGHT", -STRIP / 2, 0)
  local panel = CreateFrame("Frame", nil, b, "SecureHandlerBaseTemplate")
  panel:SetSize(PADDING * 2 + 9 * SIZE + 8 * GAP, PADDING * 2 + SIZE)
  panel:SetFrameStrata("DIALOG")
  panel:EnableMouse(true)
  panel:Hide()
  panel.box = NUF:CreateBox(panel)
  panel.entries = {}
  for i = 1, 9 do
    local e = pillarEntry(panel, i <= 8 and i or 0)
    e:SetPoint("TOPLEFT", PADDING + (i - 1) * (SIZE + GAP), -PADDING)
    panel.entries[i] = e
  end
  b.panel = panel
  panel:HookScript("OnShow", pillarArrow)
  panel:HookScript("OnHide", pillarArrow)
  SecureHandlerSetFrameRef(b, "panel", panel)
  b:SetAttribute("_onclick", [[
    local p = self:GetFrameRef("panel")
    if p:IsShown() then p:Hide() else p:Show() end
  ]])

  -- moving: drag it, out of fights
  local function stop()
    if not b.moving then return end
    b.moving = nil
    b:StopMovingOrSizing()
    b:SetUserPlaced(false)
    local x, y = b:GetCenter()
    local ux, uy = UIParent:GetCenter()
    self.db.pos.pillars = { "CENTER", "UIParent", "CENTER", math.floor(x - ux + 0.5), math.floor(y - uy + 0.5) }
    self:LayoutPillars()
  end
  b:SetScript("OnDragStart", function()
    if InCombatLockdown() then return end
    b.moving = true
    GameTooltip:Hide()
    b:StartMoving()
  end)
  b:SetScript("OnDragStop", stop)
  b:RegisterEvent("PLAYER_REGEN_DISABLED") -- (a fight starts while dragging: put down before the game locks it)
  b:SetScript("OnEvent", stop)
  b:SetScript("OnEnter", function()
    GameTooltip:SetOwner(b, "ANCHOR_TOP")
    GameTooltip:AddLine("Ground markers")
    GameTooltip:AddLine("Click: open or close", 1, 1, 1)
    GameTooltip:AddLine("Drag: move (out of fights)", 0.7, 0.7, 0.7)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  pillars = b
  self:LayoutPillars()
  self:StylePillars()
end

-- place and visibility; the row opens towards the middle of the screen
function NUF:LayoutPillars()
  if not pillars then return end
  if InCombatLockdown() then
    self:AfterCombat("layoutPillars", function() self:LayoutPillars() end)
    return
  end
  local p = self.db.pos.pillars or PILLAR_POS
  pillars:ClearAllPoints()
  pillars:SetPoint(p[1], _G[p[2]] or UIParent, p[3], p[4], p[5])
  local right = (pillars:GetCenter() or 0) > (UIParent:GetCenter() or 0)
  pillars.panel:ClearAllPoints()
  if right then
    pillars.panel:SetPoint("RIGHT", pillars, "LEFT", -4, 0)
  else
    pillars.panel:SetPoint("LEFT", pillars, "RIGHT", 4, 0)
  end
  pillars.toLeft = right
  pillarArrow()
  pillars:SetShown(self.db.pillars)
end

function NUF:StylePillars()
  if not pillars then return end
  local sr, sg, sb = self:Color("surface")
  local br, bg, bb = self:Color("border")
  for _, f in ipairs({ pillars, pillars.panel }) do
    NUF:StyleBox(f.box, math.min(NUF:Radius(), 10), sr, sg, sb, br, bg, bb, 0.97)
  end
  pillars.line:SetColorTexture(br, bg, bb, 1)
  pillars.sign:SetVertexColor(self:Color("accent"))
  local tr, tg, tb = self:Color("track")
  for _, e in ipairs(pillars.panel.entries) do
    self:ShapeTexture(e.hl, math.min(NUF:Radius(), 6))
    e.hl:SetVertexColor(tr, tg, tb, 1)
  end
end
