-- The target's cast bar, just above the target frame: spell icon, name, the bar running. Shown only
-- while the target casts or channels. Interruptible casts in the text colour, uninterruptible ones
-- in the label colour.
-- The cast's times may reach addons as hidden values: then the game runs the bar itself from a
-- duration object (SetTimerDuration); with plain times the addon runs it.
local _, NUF = ...
local issecret = NUF.issecret

local bar
local state -- { start, finish, channel } with plain times (ms), or nil while the game runs the bar

local function create()
  local f = NUF.frames.target
  bar = CreateFrame("StatusBar", nil, f)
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
  local holder = CreateFrame("Frame", nil, bar)
  holder:SetAllPoints()
  holder:SetFrameLevel(bar:GetFrameLevel() + 3)
  bar.text = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  bar.text:SetWordWrap(false)
  bar.time = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  bar:Hide()
  NUF.castBar = bar
end

function NUF:LayoutCastBar()
  if not bar then return end
  if InCombatLockdown() then
    self:AfterCombat("castbar", function() self:LayoutCastBar() end)
    return
  end
  local f = self.frames.target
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
  NUF:ShapeMask(bar.mask, math.min(self.db.radius, math.floor(h / 2)))
  NUF:SetFont(bar.text, false, 11)
  NUF:SetFont(bar.time, true, 10)
  bar.text:ClearAllPoints()
  bar.time:ClearAllPoints()
  bar.text:SetPoint("LEFT", 8, 0)
  bar.text:SetPoint("RIGHT", bar.time, "LEFT", -6, 0)
  bar.text:SetJustifyH("LEFT")
  bar.time:SetPoint("RIGHT", -8, 0)
  self:StyleCastBar()
end

function NUF:StyleCastBar()
  if not bar then return end
  bar.track:SetVertexColor(self:Color("track"))
  bar.track:SetAlpha(math.max(0.6, self.db.alpha.track))
  bar.text:SetTextColor(self:Color("text"))
  bar.time:SetTextColor(self:Color("muted"))
  for _, fs in ipairs({ bar.text, bar.time }) do self:ApplyShadow(fs) end
end

local function stop()
  state = nil
  bar:Hide()
end

-- the info for a cast or a channel: name, texture, start, finish, notInterruptible, channel
local function castInfo(unit)
  local name, _, texture, startMS, endMS, _, _, notInterruptible = UnitCastingInfo(unit)
  if name then return name, texture, startMS, endMS, notInterruptible, false end
  if UnitChannelInfo then
    local cname, _, ctex, cstart, cend, _, cnot = UnitChannelInfo(unit)
    if cname then return cname, ctex, cstart, cend, cnot, true end
  end
end

local function start()
  if not NUF.db.castBar then stop() return end
  local unit = NUF.frames.target.unit
  if not UnitExists(unit) then stop() return end
  local name, texture, startMS, endMS, notInterruptible, channel = castInfo(unit)
  if not name then stop() return end
  bar.text:SetText(name)
  bar.icon:SetTexture(texture)
  local r, g, b = NUF:Color("text")
  if notInterruptible ~= nil and not issecret(notInterruptible) and notInterruptible then
    r, g, b = NUF:Color("muted")
  end
  bar:GetStatusBarTexture():SetVertexColor(r, g, b, 0.85)
  bar.time:SetText("")
  -- hidden times: the game runs the bar from its duration object
  local durationFn = channel and UnitChannelDuration or UnitCastingDuration
  if (issecret(startMS) or issecret(endMS)) and durationFn and bar.SetTimerDuration then
    local ok, duration = pcall(durationFn, unit)
    if ok and duration and pcall(bar.SetTimerDuration, bar, duration) then
      state = nil
      bar:Show()
      return
    end
    stop()
    return
  end
  if issecret(startMS) or issecret(endMS) then stop() return end
  state = { start = startMS / 1000, finish = endMS / 1000, channel = channel }
  bar:SetMinMaxValues(0, math.max(0.001, state.finish - state.start))
  bar:Show()
end

local function onUpdate()
  if not state then return end
  local now = GetTime()
  if now >= state.finish then stop() return end
  local total = state.finish - state.start
  local done = now - state.start
  bar:SetValue(state.channel and (total - done) or done)
  bar.time:SetFormattedText("%.1f s", state.finish - now)
end

local ev = CreateFrame("Frame")
local START = {
  UNIT_SPELLCAST_START = true, UNIT_SPELLCAST_CHANNEL_START = true, UNIT_SPELLCAST_DELAYED = true,
  UNIT_SPELLCAST_CHANNEL_UPDATE = true, UNIT_SPELLCAST_INTERRUPTIBLE = true, UNIT_SPELLCAST_NOT_INTERRUPTIBLE = true,
}
ev:SetScript("OnEvent", function(_, event, unit)
  if not bar then return end
  if event == "PLAYER_TARGET_CHANGED" then start() return end
  if unit ~= NUF.frames.target.unit then return end
  if START[event] then start() else stop() end
end)

function NUF:CreateCastBar()
  create()
  self:LayoutCastBar()
  for _, e in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_START",
    "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_INTERRUPTIBLE",
    "UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "PLAYER_TARGET_CHANGED" }) do
    pcall(ev.RegisterEvent, ev, e)
  end
  bar:SetScript("OnUpdate", onUpdate)
end

-- unlocked: a sample cast so the bar's place can be seen
function NUF:CastBarPreview(on)
  if not bar then return end
  if on then
    state = nil
    bar.text:SetText("Chain Lightning")
    bar.icon:SetTexture(136015)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0.6)
    bar.time:SetText("1.2 s")
    bar:GetStatusBarTexture():SetVertexColor(self:Color("text"))
    bar:Show()
  else
    start()
  end
end
