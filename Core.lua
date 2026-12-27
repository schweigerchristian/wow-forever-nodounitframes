-- NodoUnitFrames: player, target and target-of-target frames with click casting, in the schweiger.ing look.
-- Core: saved settings, colours, helpers, the combat queue and the slash command.
local ADDON, NUF = ...
_G.NodoUnitFrames = NUF

NUF.version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")
  or (GetAddOnMetadata and GetAddOnMetadata(ADDON, "Version")) or "?"
NUF.path = "Interface\\AddOns\\" .. ADDON .. "\\"

-- the schweiger.ing colours (uschi nextcloud/custom.css, heimnetz netzstatus.css)
NUF.LOOK = {
  health   = { 0.714, 0.796, 0.325 }, -- #b6cb53 apple green
  hostile  = { 0.871, 0.345, 0.200 }, -- #de5833 warning orange
  neutral  = { 0.890, 0.773, 0.357 }, -- #e3c55b
  incoming = { 0.773, 0.847, 0.416 }, -- #c5d86a
  target   = { 0.933, 0.941, 0.918 }, -- #eef0ea white border for your target
  surface  = { 0.118, 0.129, 0.106 }, -- #1e211b
  track    = { 0.176, 0.192, 0.157 }, -- #2d3128 empty bar
  border   = { 0.176, 0.192, 0.157 }, -- #2d3128
  mana     = { 0.435, 0.624, 0.816 }, -- #6f9fd0
  rage     = { 0.788, 0.322, 0.290 }, -- #c9524a
  energy   = { 0.890, 0.773, 0.357 }, -- #e3c55b
  text     = { 0.933, 0.941, 0.918 }, -- #eef0ea
  muted    = { 0.639, 0.663, 0.608 }, -- #a3a99b
  ink      = { 0.114, 0.125, 0.102 }, -- #1d201a text on light bars
  shadow   = { 0, 0, 0 },
}
-- per frame (the Frames tab): size, layout, texts, power, buffs and debuffs
NUF.FRAME_DEFAULTS = {
  player = { width = 280, height = 64, mirror = false, portrait = true, portraitSide = "left",
    healthText = "both", percent = false, numbers = "short", power = true, powerText = "none",
    buffs = true, buffSize = 22, buffMax = 16, buffTimers = true,
    debuffs = true, debuffSize = 22, debuffMax = 10, debuffTimers = true },
  target = { width = 280, height = 64, mirror = true, portrait = true, portraitSide = "right",
    healthText = "both", percent = false, numbers = "short", power = true, powerText = "none",
    buffs = true, buffSize = 22, buffMax = 12, buffTimers = true,
    debuffs = true, debuffSize = 22, debuffMax = 10, debuffTimers = true },
  tot = { width = 190, height = 46, mirror = false, portrait = false, portraitSide = "left",
    healthText = "none", percent = true, numbers = "short", power = false, powerText = "none",
    buffs = false, buffSize = 18, buffMax = 8, buffTimers = false,
    debuffs = false, debuffSize = 18, debuffMax = 6, debuffTimers = false },
}

function NUF:Cfg(key) return self.db.frames[key] end

-- the first versions kept these for all frames at once: carried over once into each frame
local function migrateFrames(db)
  if db.frames and db.frames.migrated then return end
  db.frames = db.frames or {}
  local f = db.frames
  for key, defaults in pairs(NUF.FRAME_DEFAULTS) do
    f[key] = f[key] or {}
    for k, v in pairs(defaults) do if f[key][k] == nil then f[key][k] = v end end
  end
  for _, key in ipairs({ "player", "target" }) do
    if db.width then f[key].width = db.width end
    if db.height then f[key].height = db.height end
    if db.portrait ~= nil then f[key].portrait = db.portrait end
    if db.powerBar ~= nil then f[key].power = db.powerBar end
    if db.numbers then f[key].numbers = db.numbers end
    if db.auraSize then f[key].buffSize, f[key].debuffSize = db.auraSize, db.auraSize end
    if db.auraTimers ~= nil then f[key].buffTimers, f[key].debuffTimers = db.auraTimers, db.auraTimers end
    if db.showBuffs and db.showBuffs[key] ~= nil then f[key].buffs = db.showBuffs[key] end
    if db.showDebuffs and db.showDebuffs[key] ~= nil then f[key].debuffs = db.showDebuffs[key] end
    if db.powerText and db.powerText[key] then f[key].powerText = db.powerText[key] end
  end
  if db.totWidth then f.tot.width = db.totWidth end
  if db.mirrorTarget ~= nil then f.target.mirror = db.mirrorTarget end
  for key in pairs(NUF.FRAME_DEFAULTS) do
    local old = db.healthText and db.healthText[key]
    if old == "percent" then f[key].healthText, f[key].percent = "none", true
    elseif old then f[key].healthText, f[key].percent = old, false end
  end
  for _, k in ipairs({ "width", "height", "totWidth", "portrait", "powerBar", "numbers", "auraSize", "auraTimers",
    "showBuffs", "showDebuffs", "powerText", "healthText", "mirrorTarget", "timersUnder" }) do
    db[k] = nil
  end
  f.migrated = true
end

-- the order and names the settings show
NUF.COLOR_KEYS = {
  { "health", "Health" }, { "hostile", "Hostile / critical" }, { "neutral", "Neutral" },
  { "incoming", "Incoming heal" }, { "target", "Your target" }, { "surface", "Surface" },
  { "border", "Border" }, { "track", "Empty bar" }, { "mana", "Mana" }, { "rage", "Rage" },
  { "energy", "Energy" }, { "text", "Text" }, { "muted", "Labels" }, { "shadow", "Text shadow" },
}

local DEFAULTS = {
  scale = 1, opacity = 1, radius = 8,
  classColors = true, incomingHeals = true,
  fadeOutOfRange = true, rangeAlpha = 0.45, roleIcons = true, lowHealth = true,
  hideBlizzard = true, ownFonts = true, locked = true,
  grid = 16, snap = true,
  minimapButton = true, minimapAngle = 200,
  castBar = true, playerCastBar = true, totems = true,
  group = { hideBlizzard = true }, -- (party and raid settings: Group.lua)
  textShadow = true, shadowDistance = 1, shadowAlpha = 0.8, textOutline = false,

  colors = {},
  alpha = { surface = 1, border = 1, track = 1 }, -- how solid the background, its border and empty bars are
  pos = {
    player = { "CENTER", "UIParent", "CENTER", -300, -180 },
    target = { "CENTER", "UIParent", "CENTER", 20, -180 },
    tot    = { "TOPLEFT", "NodoUnitFramesTarget", "TOPRIGHT", 14, -12 },
  },
  -- bindings = nil until the first login fills in the class's defaults
}

local function copyDefaults(dst, src)
  for k, v in pairs(src) do
    if type(v) == "table" then
      if type(dst[k]) ~= "table" then dst[k] = {} end
      copyDefaults(dst[k], v)
    elseif dst[k] == nil then
      dst[k] = v
    end
  end
end
NUF.DEFAULTS = DEFAULTS

-- a colour from the settings, or the look's
function NUF:Color(key)
  local c = self.db and self.db.colors[key]
  if c then return c[1], c[2], c[3] end
  c = self.LOOK[key]
  return c[1], c[2], c[3]
end

function NUF:ClassColor(class)
  local c = class and (CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[class] or RAID_CLASS_COLORS and RAID_CLASS_COLORS[class])
  if c then return c.r, c.g, c.b end
end

-- the game hands addons health, power and similar values as hidden ("secret") values: they can be
-- given to bars and text, never compared or calculated with
local issecretvalue = issecretvalue or function() return false end
NUF.issecret = issecretvalue

-- changes to the secure frames (size, position, click attributes) wait until the fight is over
local queue = {}
function NUF:AfterCombat(key, fn)
  if not InCombatLockdown() then fn() return end
  queue[key] = fn
end

-- runs a step of building or updating; an error stops only that step (not the frames after it)
-- and is shown once in the chat, so it can be reported
local reported = {}
function NUF:Try(what, fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then
    err = tostring(err)
    self.lastError = what .. ": " .. err
    if not reported[self.lastError] then
      reported[self.lastError] = true
      self:Print("|cffde5833error|r in %s: %s", what, err)
    end
  end
  return ok
end

function NUF:Print(msg, ...)
  print("|cffb6cb53NodoUnitFrames|r: " .. (select("#", ...) > 0 and msg:format(...) or msg))
end

local events = CreateFrame("Frame")
NUF.events = events
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event, arg1)
  if event == "ADDON_LOADED" and arg1 == ADDON then
    NodoUnitFramesDB = NodoUnitFramesDB or {}
    copyDefaults(NodoUnitFramesDB, DEFAULTS)
    NUF.db = NodoUnitFramesDB
    if NUF.db.grid == 32 then NUF.db.grid = 16 end -- (0.2.0 briefly saved 32)
    migrateFrames(NUF.db)
  elseif event == "PLAYER_LOGIN" then
    NUF:SetupBindings()
    NUF:CreateFrames()
    NUF:AfterCombat("blizzard", function() NUF:HideBlizzardFrames() end)
    NUF:RegisterSettingsPanel()
    NUF:Try("minimap", function() NUF:CreateMinimapButton() end)
  elseif event == "PLAYER_REGEN_ENABLED" then
    for key, fn in pairs(queue) do
      queue[key] = nil
      fn()
    end
  end
end)

-- Blizzard's player and target frames, out of the way (their events off, parented to a hidden frame)
local hidden = CreateFrame("Frame")
hidden:Hide()
function NUF:HideBlizzardFrames()
  if not self.db.hideBlizzard then return end
  for _, name in ipairs({ "PlayerFrame", "TargetFrame", "TargetFrameToT" }) do
    local f = _G[name]
    if f then
      pcall(f.UnregisterAllEvents, f)
      pcall(f.Hide, f)
      pcall(f.SetParent, f, hidden)
    end
  end
end

SLASH_NODOUNITFRAMES1 = "/nuf"
SLASH_NODOUNITFRAMES2 = "/nodounitframes"
SlashCmdList.NODOUNITFRAMES = function(msg)
  msg = (msg or ""):lower():match("^%s*(.-)%s*$")
  if msg == "unlock" or msg == "lock" then
    NUF:SetLocked(msg == "lock")
  elseif msg == "reset" then
    NUF:AfterCombat("reset", function()
      NUF.db.pos = nil
      copyDefaults(NUF.db, DEFAULTS)
      NUF:Layout()
      NUF:Print("positions reset")
    end)
  elseif msg == "test" or msg == "test party" or msg == "test raid" then
    local mode = msg:match("test (%a+)") or "raid"
    if NUF.testMode == mode or (msg == "test" and NUF.testMode) then mode = nil end
    NUF:SetTestMode(mode)
  elseif msg == "clicks" then
    NUF.logClicks = not NUF.logClicks
    NUF:Print("click log %s", NUF.logClicks and "on: click your frames" or "off")
  elseif msg == "debug" then
    NUF:Debug()
    NUF:DebugNumbers()
    NUF:DebugAuras()
  else
    NUF:ToggleOptions()
  end
end

-- which number formatting the game offers (for the thousands separator question)
function NUF:DebugNumbers()
  local f = BreakUpLargeNumbers
  local cside = f and not pcall(string.dump, f)
  self:Print("BreakUpLargeNumbers: %s (%s), separator %q, sample %s",
    f and "yes" or "no", f and (cside and "game function" or "addon-side Lua") or "-",
    tostring(LARGE_NUMBER_SEPERATOR), f and tostring(f(1234567)) or "-")
end

function NUF:DebugAuras()
  self:Print("auras: containers %s, icons set up %d, error: %s", tostring(self.aurasOK), self.auraInit or 0,
    tostring(self.auraInitError or "none"))
  self:Print("cast bar: %s; last error: %s", tostring(self.castDebug or "no cast seen"), tostring(self.lastError or "none"))
end

function NUF:Debug()
  local m = self.maskSlice
  self:Print("version %s, rounded bars: %s, health colour curve: %s, percent: %s, full numbers: %s, heal spell: %s",
    self.version, m == nil and "?" or (m and "yes" or "no (square bars)"),
    self.curveOK == nil and "?" or tostring(self.curveOK), self.percentOK == nil and "?" or tostring(self.percentOK),
    self.fullOK == nil and "?" or tostring(self.fullOK), tostring(self:RangeSpell(true)))
end
