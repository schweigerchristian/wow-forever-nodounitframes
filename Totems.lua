-- Totem timers under the player frame (their own row, below buffs and debuffs): one slot per element (fire, earth, water,
-- air), the totem's icon, the time left in its corner and a running swipe. Right click destroys
-- the totem (the game's secure "destroytotem" action, so it works in combat too).
-- Only classes with totems get them.
local _, NUF = ...
local issecret = NUF.issecret

local SLOTS = 4
local bar, slots

local function fmt(left)
  if left >= 60 then return ("%dm"):format(math.ceil(left / 60)) end
  return ("%d"):format(math.ceil(left))
end

local function update()
  if not bar then return end
  local now = GetTime()
  local shown = 0
  for i = 1, SLOTS do
    local s = slots[i]
    local have, _, start, duration, icon = GetTotemInfo(i)
    if have and icon and NUF.db.totems then
      s.icon:SetTexture(icon)
      s:SetAlpha(1)
      s.active = true
      if not issecret(start) and not issecret(duration) and duration and duration > 0 then
        s.finish = start + duration
        s.cd:SetCooldown(start, duration)
      else
        s.finish = nil
        pcall(s.cd.SetCooldown, s.cd, start, duration)
      end
      shown = shown + 1
    else
      s.active, s.finish = false, nil
      s.icon:SetTexture(nil)
      s.time:SetText("")
      s.cd:Clear()
      s:SetAlpha(0)
    end
  end
  bar:SetShown(NUF.db.totems)
end

local function tick()
  local now = GetTime()
  for i = 1, SLOTS do
    local s = slots[i]
    if s.active and s.finish then
      local left = s.finish - now
      s.time:SetText(left > 0 and fmt(left) or "")
    end
  end
end

function NUF:CreateTotems()
  local _, class = UnitClass("player")
  if class ~= "SHAMAN" or not GetTotemInfo then return end
  if InCombatLockdown() then
    self:AfterCombat("totems", function() self:CreateTotems() end)
    return
  end
  local f = self.frames.player
  bar = CreateFrame("Frame", nil, f)
  slots = {}
  for i = 1, SLOTS do
    -- secure button: right click destroys the totem in slot i
    local s = CreateFrame("Button", nil, bar, "SecureActionButtonTemplate")
    s:RegisterForClicks("RightButtonUp")
    s:SetAttribute("type2", "destroytotem")
    s:SetAttribute("totem-slot", i)
    s.edge = s:CreateTexture(nil, "BACKGROUND")
    s.edge:SetPoint("TOPLEFT", -1, 1)
    s.edge:SetPoint("BOTTOMRIGHT", 1, -1)
    s.edge:SetTexture(NUF.WHITE)
    s.icon = s:CreateTexture(nil, "ARTWORK")
    s.icon:SetAllPoints()
    s.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    s.cd = CreateFrame("Cooldown", nil, s, "CooldownFrameTemplate")
    s.cd:SetAllPoints()
    s.cd:SetReverse(true)
    s.cd:SetDrawEdge(false)
    s.cd:SetHideCountdownNumbers(true)
    local holder = CreateFrame("Frame", nil, s)
    holder:SetAllPoints()
    holder:SetFrameLevel(s:GetFrameLevel() + 5)
    s.time = holder:CreateFontString(nil, "OVERLAY", "NodoUnitFramesAuraFont")
    s.time:SetPoint("BOTTOMRIGHT", 2, -1)
    s.time:SetJustifyH("RIGHT")
    s:SetScript("OnEnter", function(self)
      if GameTooltip.SetTotem then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetTotem(i)
        GameTooltip:AddLine("Right click: destroy", 0.64, 0.66, 0.61)
        GameTooltip:Show()
      end
    end)
    s:SetScript("OnLeave", function() GameTooltip:Hide() end)
    s:SetAlpha(0)
    slots[i] = s
  end
  bar:SetScript("OnUpdate", tick)
  bar:RegisterEvent("PLAYER_TOTEM_UPDATE")
  bar:RegisterEvent("PLAYER_ENTERING_WORLD")
  bar:SetScript("OnEvent", update)
  self:LayoutTotems()
  update()
end

-- under the player frame, fire - earth - water - air from left to right
function NUF:LayoutTotems()
  if not bar then return end
  if InCombatLockdown() then
    self:AfterCombat("layoutTotems", function() self:LayoutTotems() end)
    return
  end
  local f = self.frames.player
  local size = self.db.auraSize
  -- a row of its own, under your buff and debuff rows
  local rows = (self.db.showBuffs.player and 1 or 0) + (self.db.showDebuffs.player and 1 or 0)
  bar:ClearAllPoints()
  bar:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -4 - rows * (size + 4))
  bar:SetSize(SLOTS * (size + 3) - 3, size)
  local br, bg, bb = self:Color("border")
  for i, s in ipairs(slots) do
    s:ClearAllPoints()
    s:SetSize(size, size)
    s:SetPoint("TOPLEFT", (i - 1) * (size + 3), 0)
    s.edge:SetVertexColor(br, bg, bb, 1)
  end
  update()
end
