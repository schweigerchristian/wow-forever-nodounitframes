-- Totem timers under the player frame (their own row, below buffs and debuffs): one slot per element (fire, earth, water,
-- air), the totem's icon, the time left in its corner and a running swipe. Right click destroys
-- the totem (the game's secure "destroytotem" action, so it works in combat too).
-- Only classes with totems get them.
local _, NUF = ...
local issecret = NUF.issecret

local SLOTS = 4
local bar, slots

-- the time left: 1, 2 ... 59, 1m ... 59m, 1h ...
local function fmt(left)
  if left >= 3600 then return ("%dh"):format(math.floor(left / 3600)) end
  if left >= 60 then return ("%dm"):format(math.floor(left / 60)) end
  return ("%d"):format(math.min(59, math.ceil(left)))
end

-- the same rules for hidden times (fights, dungeons): addon code can't compare those, a formatter of
-- the game can. Tried out on plain numbers first; false if the game's answers aren't ours
local formatter
local function hiddenFormatter()
  if formatter ~= nil then return formatter end
  formatter = false
  local R = Enum.NumericRuleFormatRounding
  if not (R and C_StringUtil and C_StringUtil.CreateNumericRuleFormatter) then return false end
  for _, num in ipairs({ "%d", "%.0f" }) do
    local ok, f = pcall(function()
      local f = C_StringUtil.CreateNumericRuleFormatter()
      f:SetBreakpoints({
        { threshold = 0, step = 1, rounding = R.Up, max = 59, format = num },
        { threshold = 60, format = num .. "m", components = { { div = 60, step = 1, rounding = R.Down } } },
        { threshold = 3600, format = num .. "h", components = { { div = 3600, step = 1, rounding = R.Down } } },
      })
      for _, v in ipairs({ 0.4, 1, 45, 59.6, 60, 119, 514, 3599, 3600, 7300 }) do
        if f:FormatNumber(v) ~= fmt(v) then return false end
      end
      return f
    end)
    if ok and f then formatter = f break end
  end
  return formatter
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
      -- itself (from the hidden yes/no)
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
      -- (the hidden start and duration the game takes from its own code only: its duration object
      -- runs the spiral, and tick writes the time left from it)
      local ok, d = pcall(function() return GetTotemDuration(i) end)
      s.duration = ok and d or nil
      if not (s.duration and pcall(s.cd.SetCooldownFromDurationObject, s.cd, s.duration)) then
        s.duration = nil
        pcall(s.cd.SetCooldown, s.cd, start, duration)
      end
      -- without our formatter the spiral's own numbers count (9m / 45, minutes rounded the game's way)
      s.gameNumbers = s.duration ~= nil and not hiddenFormatter()
      s.cd:SetHideCountdownNumbers(not s.gameNumbers)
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
        if s.duration then
          if not pcall(function() s.time:SetText(s.duration:FormatRemainingDuration(formatter)) end) then
            -- (refused: the spiral's own numbers from now on)
            formatter, s.gameNumbers = false, true
            s.time:SetText("")
            s.cd:SetHideCountdownNumbers(false)
          end
        elseif not pcall(s.time.SetFormattedText, s.time, "%.0f", left) then
          -- (no duration object: the seconds left, written as they are)
          s.time:SetText("")
        end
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
