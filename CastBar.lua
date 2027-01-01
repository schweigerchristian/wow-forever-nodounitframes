-- Cast bars for you, your target and your focus, just above each frame: spell icon at the outer side, name,
-- the remaining time, the bar running. Shown only while the unit casts or channels.
-- Interruptible casts in the text colour, uninterruptible ones in the label colour.
-- A cast's times may reach addons as hidden values: then the game runs the bar from its duration
-- object (SetTimerDuration) and the remaining time comes as a hidden number the text can show;
-- plain times the addon runs itself.
local _, NUF = ...
local issecret = NUF.issecret

local bars = {} -- key ("player" / "target" / "focus") -> bar

local function create(key)
  local f = NUF.frames[key]
  local bar = CreateFrame("StatusBar", nil, f)
  bar.key, bar.edged = key, true
  bar:SetStatusBarTexture(NUF.WHITE)
  bar:SetMinMaxValues(0, 1)
  bar:SetValue(0)
  bar.track = bar:CreateTexture(nil, "BACKGROUND")
  bar.track:SetAllPoints()
  bar.track:SetTexture(NUF.WHITE)
  bar.mask = bar:CreateMaskTexture()
  bar.mask:SetAllPoints()
  bar.track:AddMaskTexture(bar.mask)
  bar:GetStatusBarTexture():AddMaskTexture(bar.mask)
  bar.icon = bar:CreateTexture(nil, "ARTWORK")
  bar.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  -- name and time twice: light on the empty part, dark on the fill, each copy cut at the fill's
  -- edge, so the text stays readable while the bar runs over it
  bar.onFill = CreateFrame("Frame", nil, bar)
  bar.onTrack = CreateFrame("Frame", nil, bar)
  for _, h in ipairs({ bar.onFill, bar.onTrack }) do
    h:SetClipsChildren(true)
    h:SetFrameLevel(bar:GetFrameLevel() + 3)
  end
  bar.text = bar.onTrack:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  bar.time = bar.onTrack:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  bar.textDark = bar.onFill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  NUF:NameFont(bar.text)
  NUF:NameFont(bar.textDark)
  bar.timeDark = bar.onFill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  for _, fs in ipairs({ bar.text, bar.textDark }) do fs:SetWordWrap(false) end
  bar:Hide()
  bars[key] = bar
  return bar
end

local function enabled(key)
  if key == "player" then return NUF.db.playerCastBar end
  if key == "focus" then return NUF.db.focusCastBar end
  return NUF.db.castBar
end

function NUF:LayoutCastBar()
  if not next(bars) then return end
  if InCombatLockdown() then
    self:AfterCombat("castbar", function() self:LayoutCastBar() end)
    return
  end
  for key, bar in pairs(bars) do
    local f = self.frames[key]
    local h = 16
    local mirror = f.mirror
    bar:ClearAllPoints()
    bar.icon:ClearAllPoints()
    bar.icon:SetSize(h + 4, h + 4)
    -- the icon at the frame's outer side, the bar beside it, both just above the frame
    if mirror then
      bar.icon:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", 0, 4)
      bar:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 0, 6)
      bar:SetPoint("RIGHT", bar.icon, "LEFT", -6, 0)
    else
      bar.icon:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 0, 4)
      bar:SetPoint("BOTTOMLEFT", bar.icon, "BOTTOMRIGHT", 6, 2)
      bar:SetPoint("RIGHT", f, "RIGHT", 0, 0)
    end
    bar:SetHeight(h)
    bar:SetReverseFill(mirror and true or false)
    NUF:ShapeMask(bar.mask, math.min(NUF:Radius(), math.floor(h / 2)))
    NUF:GlossBar(bar, h)
    local fill = bar:GetStatusBarTexture()
    bar.onFill:ClearAllPoints()
    bar.onTrack:ClearAllPoints()
    if mirror then
      bar.onFill:SetPoint("TOPLEFT", fill, "TOPLEFT")
      bar.onFill:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT")
      bar.onTrack:SetPoint("TOPLEFT", bar, "TOPLEFT")
      bar.onTrack:SetPoint("BOTTOMRIGHT", fill, "BOTTOMLEFT")
    else
      bar.onFill:SetPoint("TOPLEFT", bar, "TOPLEFT")
      bar.onFill:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT")
      bar.onTrack:SetPoint("TOPLEFT", fill, "TOPRIGHT")
      bar.onTrack:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT")
    end
    for _, pair in ipairs({ { bar.text, bar.time, false }, { bar.textDark, bar.timeDark, true } }) do
      local text, time, dark = pair[1], pair[2], pair[3]
      NUF:SetFont(text, false, 11, nil, dark)
      NUF:SetFont(time, true, 10, nil, dark)
      text:ClearAllPoints()
      time:ClearAllPoints()
      -- placed on the bar itself (not on their clipping holders), so both copies line up
      time:SetPoint("RIGHT", bar, "RIGHT", -8, 0)
      time:SetJustifyH("RIGHT")
      text:SetPoint("LEFT", bar, "LEFT", 8, 0)
      text:SetPoint("RIGHT", bar, "RIGHT", -52, 0)
      text:SetJustifyH("LEFT")
    end
  end
  self:StyleCastBar()
end

function NUF:StyleCastBar()
  for _, bar in pairs(bars) do
    bar.track:SetVertexColor(self:Color("track"))
    bar.track:SetAlpha(math.max(0.6, self.db.alpha.track))
    bar.text:SetTextColor(self:Color("text"))
    bar.time:SetTextColor(self:Color("muted"))
    bar.textDark:SetTextColor(self:Color("ink"))
    bar.timeDark:SetTextColor(self:Color("ink"))
    for _, fs in ipairs({ bar.text, bar.time, bar.textDark, bar.timeDark }) do self:ApplyShadow(fs) end
  end
end

local function setName(bar, name)
  NUF:SetNameText(bar.text, name)
  NUF:SetNameText(bar.textDark, name)
end

local function setTime(bar, fmt, v)
  if not fmt then
    bar.time:SetText("")
    bar.timeDark:SetText("")
  else
    bar.time:SetFormattedText(fmt, v)
    bar.timeDark:SetFormattedText(fmt, v)
  end
end

local function stop(bar)
  bar.state = nil
  bar:Hide()
end

-- name, texture, start, finish, notInterruptible, channel, the cast's ID (channels: none)
local function castInfo(unit)
  local name, _, texture, startMS, endMS, _, castID, notInterruptible = UnitCastingInfo(unit)
  if name then return name, texture, startMS, endMS, notInterruptible, false, castID end
  if UnitChannelInfo then
    local cname, _, ctex, cstart, cend, _, cnot = UnitChannelInfo(unit)
    if cname then return cname, ctex, cstart, cend, cnot, true end
  end
end

local function start(bar)
  if not enabled(bar.key) then stop(bar) return end
  local unit = NUF.frames[bar.key].unit
  if not UnitExists(unit) then stop(bar) return end
  local name, texture, startMS, endMS, notInterruptible, channel, castID = castInfo(unit)
  if not name then stop(bar) return end
  bar.castID, bar.channel = castID, channel
  -- some casts come without a name (the game's own hidden spells): then just "Casting"
  if not issecret(name) and name == "" then name = channel and "Channeling" or "Casting" end
  setName(bar, name)
  bar.icon:SetTexture(texture)
  -- (for /nuf debug: what the game handed over for this cast)
  local function kind(v)
    if v == nil then return "nil" end
    if issecret(v) then return "hidden" end
    return type(v) == "string" and ("%q"):format(v:sub(1, 30)) or tostring(v)
  end
  NUF.castInfoDebug = ("%s: name %s, icon %s, times %s, shown text %s"):format(bar.key, kind(name), kind(texture),
    (issecret(startMS) or issecret(endMS)) and "hidden" or "plain", kind(bar.text:GetText()))
  local r, g, b = NUF:Color("cast")
  if not issecret(notInterruptible) and notInterruptible then
    r, g, b = NUF:Color("castLocked")
  end
  bar:GetStatusBarTexture():SetVertexColor(r, g, b, 0.85)
  setTime(bar)
  if issecret(startMS) or issecret(endMS) then
    local durationFn = channel and UnitChannelDuration or UnitCastingDuration
    local ok, duration = false, nil
    if durationFn then ok, duration = pcall(durationFn, unit) end
    if ok and duration and bar.SetTimerDuration and pcall(bar.SetTimerDuration, bar, duration) then
      bar.state = { duration = duration }
      bar:Show()
    else
      stop(bar)
    end
    return
  end
  bar.state = { start = startMS / 1000, finish = endMS / 1000, channel = channel }
  bar:SetMinMaxValues(0, math.max(0.001, bar.state.finish - bar.state.start))
  bar:Show()
end

local function onUpdate(bar)
  local st = bar.state
  if not st then return end
  -- (for /nuf debug: how the two text halves are cut during a cast)
  local ok, text = pcall(string.format, "bar %.0f, fill %.0f, dark part %.0f, light part %.0f", bar:GetWidth() or 0,
    bar:GetStatusBarTexture():GetWidth() or 0, bar.onFill:GetWidth() or 0, bar.onTrack:GetWidth() or 0)
  NUF.castDebug = ok and text or "widths hidden"
  if st.duration then
    local d = st.duration
    local get = d.GetRemainingDuration or d.GetRemaining
    if not (get and pcall(setTime, bar, "%.1f s", get(d))) then setTime(bar) end
    return
  end
  local now = GetTime()
  if now >= st.finish then stop(bar) return end
  local total = st.finish - st.start
  local done = now - st.start
  bar:SetValue(st.channel and (total - done) or done)
  setTime(bar, "%.1f s", st.finish - now)
end

-- does this event end the cast the bar shows? Pressing another spell during a cast reports that one
-- as failed: the running cast goes on. IDs that are hidden can't be compared: then the bar stops
local function ends(bar, event, castID)
  if event == "UNIT_SPELLCAST_CHANNEL_STOP" then return true end
  if bar.channel then return false end -- (a channel ends with its own event)
  if issecret(castID) or issecret(bar.castID) or castID == nil or bar.castID == nil then return true end
  return castID == bar.castID
end

local START = {
  UNIT_SPELLCAST_START = true, UNIT_SPELLCAST_CHANNEL_START = true, UNIT_SPELLCAST_DELAYED = true,
  UNIT_SPELLCAST_CHANNEL_UPDATE = true, UNIT_SPELLCAST_INTERRUPTIBLE = true, UNIT_SPELLCAST_NOT_INTERRUPTIBLE = true,
}
local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event, unit, castID)
  if event == "PLAYER_TARGET_CHANGED" then
    if bars.target then start(bars.target) end
    return
  end
  for _, bar in pairs(bars) do
    if unit == NUF.frames[bar.key].unit then
      if START[event] then start(bar) elseif ends(bar, event, castID) then stop(bar) end
    end
  end
end)

-- a new focus, or it's in reach again (Frames.lua)
function NUF:UpdateFocusCast()
  if bars.focus and self.db.locked then start(bars.focus) end -- (unlocked: the sample cast stays)
end

-- the game's own player cast bar, out of the way while ours shows your casts
local function hideBlizzardBar()
  local b = PlayerCastingBarFrame or CastingBarFrame
  if not b then return end
  pcall(b.SetUnit, b, nil)
  pcall(b.UnregisterAllEvents, b)
  pcall(b.Hide, b)
end

function NUF:CreateCastBar()
  for _, key in ipairs({ "player", "target", "focus" }) do
    create(key):SetScript("OnUpdate", onUpdate)
  end
  self:LayoutCastBar()
  for _, e in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_START",
    "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_INTERRUPTIBLE",
    "UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "PLAYER_TARGET_CHANGED" }) do
    pcall(ev.RegisterEvent, ev, e)
  end
  if self.db.playerCastBar then self:AfterCombat("blizzcast", hideBlizzardBar) end
end

-- unlocked: sample casts so the bars' places can be seen
function NUF:CastBarPreview(on)
  for key, bar in pairs(bars) do
    if on and enabled(key) then
      bar.state = nil
      setName(bar, key == "player" and "Healing Wave" or "Chain Lightning")
      bar.icon:SetTexture(key == "player" and 136052 or 136015)
      bar:SetMinMaxValues(0, 1)
      bar:SetValue(0.6)
      setTime(bar, "%.1f s", 1.2)
      bar:GetStatusBarTexture():SetVertexColor(self:Color("cast"))
      bar:Show()
    else
      start(bar)
    end
  end
end

-- a cast bar switched on or off in the settings
function NUF:CastBarToggled(key)
  if bars[key] then start(bars[key]) end
  if key == "player" then
    if self.db.playerCastBar then
      self:AfterCombat("blizzcast", hideBlizzardBar)
    else
      self:Print("the game's cast bar comes back after /reload")
    end
  end
end
