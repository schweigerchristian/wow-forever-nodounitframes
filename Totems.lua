-- Totem timers under the player frame (their own row, below buffs and debuffs): one slot per element (fire, earth, water,
-- air), the totem's icon, the time left in its corner and a running swipe. Right click destroys
-- the totem (the game's secure "destroytotem" action, so it works in combat too).
-- Only classes with totems get them.
local _, NUF = ...
local issecret = NUF.issecret

local SLOTS = 4
local bar, slots

-- the time left: hours above 60 minutes, minutes above one, else seconds
local function fmt(left)
  if left > 3600 then return ("%dh"):format(math.ceil(left / 3600)) end
  if left >= 60 then return ("%dm"):format(math.ceil(left / 60)) end
  return ("%d"):format(math.ceil(left))
end

-- hidden times (fights, dungeons): the game counts down itself from the totem's duration object (the
-- hidden start and duration it takes from its own code only) and writes the time like on the buffs:
-- 2h, 9m, 45. False if it refuses
local function gameCountdown(s, slot)
  if not (GetTotemDuration and s.cd.SetCooldownFromDurationObject) then return false end
  return (pcall(function()
    s.cd:SetCooldownFromDurationObject(GetTotemDuration(slot))
    s.cd:SetHideCountdownNumbers(false)
  end))
end

local function update()
  if not bar then return end
  local now = GetTime()
  local shown = 0
  for i = 1, SLOTS do
    local s = slots[i]
    local have, _, start, duration, icon = GetTotemInfo(i)
    -- (measured in Dire Maul: "is a totem there" comes hidden for every slot, an empty one too; but
    -- an empty slot's time left comes as a plain 0, a standing totem's hidden)
    local left = GetTotemTimeLeft and GetTotemTimeLeft(i)
    local emptyHidden = issecret(have) and not issecret(left) and (left or 0) <= 0
    if emptyHidden then have = false end
    if issecret(have) and NUF.db.totems then
      -- in dungeons the game may hide whether a totem is down: the game shows or hides the slot
      -- itself (from the hidden yes/no), and the cooldown spiral counts down with its own numbers
      s.icon:SetTexture(icon)
      -- shown or not decided by the game from the hidden yes/no: on the slot, or (where frames
      -- can't) on each of its parts
      s:SetAlpha(1)
      if s.SetAlphaFromBoolean and pcall(s.SetAlphaFromBoolean, s, have, 1, 0) then
        s.partsHidden = nil
      else
        for _, part in ipairs({ s.edge, s.icon, s.timeHolder, s.cd }) do
          if part.SetAlphaFromBoolean then pcall(part.SetAlphaFromBoolean, part, have, 1, 0) end
        end
        s.partsHidden = true
      end
      s.active, s.finish, s.hidden = true, nil, true
      s.time:SetText("")
      s.gameNumbers = gameCountdown(s, i)
      if not s.gameNumbers then -- (then our seconds, see tick)
        s.cd:SetHideCountdownNumbers(true)
        pcall(s.cd.SetCooldown, s.cd, start, duration)
      end
      shown = shown + 1
    elseif have and not issecret(icon) and icon and NUF.db.totems then
      s.hidden = nil
      s.cd:SetHideCountdownNumbers(true)
      if s.partsHidden then
        for _, part in ipairs({ s.edge, s.icon, s.timeHolder, s.cd }) do part:SetAlpha(1) end
        s.partsHidden = nil
      end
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
      s.active, s.finish, s.hidden = false, nil, nil
      s.icon:SetTexture(nil)
      s.time:SetText("")
      s.cd:Clear()
      s:SetAlpha(0)
    end
  end
  -- (it holds secure buttons, so the game refuses this in a fight; the slots' alpha does the rest)
  if not InCombatLockdown() then bar:SetShown(NUF.db.totems) end
end

local function tick()
  local now = GetTime()
  for i = 1, SLOTS do
    local s = slots[i]
    if s.active and s.finish then
      local left = s.finish - now
      s.time:SetText(left > 0 and fmt(left) or "")
    elseif s.active and s.hidden and GetTotemTimeLeft then
      local left = GetTotemTimeLeft(i)
      if not issecret(left) and (left or 0) <= 0 then
        -- (ran out or was destroyed: the slot reads as empty again)
        s:SetAlpha(0)
        s.active, s.hidden = false, nil
        s.time:SetText("")
      elseif not s.gameNumbers then
        -- the game didn't take over the countdown: the seconds left, written as they are (no
        -- minutes: a hidden number can't be compared or divided)
        local ok = pcall(s.time.SetFormattedText, s.time, "%.0f", left)
        if not ok then s.time:SetText("") end
      end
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
    s:SetAttribute("useOnKeyDown", false) -- (else nothing happens with the game's "cast on key down")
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
    -- the game's own numbers (hidden times) look like ours: same font and corner, no "8:34"
    pcall(s.cd.SetCountdownFont, s.cd, "NodoUnitFramesAuraFont")
    pcall(s.cd.SetCountdownAbbrevThreshold, s.cd, 1)
    pcall(function()
      local secs = s.cd:GetCountdownFontString()
      secs:ClearAllPoints()
      secs:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", 2, -1)
      secs:SetJustifyH("RIGHT")
    end)
    local holder = CreateFrame("Frame", nil, s)
    holder:SetAllPoints()
    holder:SetFrameLevel(s:GetFrameLevel() + 5)
    s.timeHolder = holder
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
  bar:SetScript("OnEvent", function() NUF:Try("totems", update) end)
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
  local size = self:Cfg("player").buffSize
  -- a row of its own, under your buff and debuff rows
  bar:ClearAllPoints()
  -- (fixed distance under the frame: the game's aura rows can't be anchored to by a secure row)
  bar:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -4 - self:AuraRowsHeight("player"))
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
