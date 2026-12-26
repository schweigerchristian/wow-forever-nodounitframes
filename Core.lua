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
-- the order and names the settings show
NUF.COLOR_KEYS = {
  { "health", "Health" }, { "hostile", "Hostile / critical" }, { "neutral", "Neutral" },
  { "incoming", "Incoming heal" }, { "target", "Your target" }, { "surface", "Surface" },
  { "border", "Border" }, { "track", "Empty bar" }, { "mana", "Mana" }, { "rage", "Rage" },
  { "energy", "Energy" }, { "text", "Text" }, { "muted", "Labels" }, { "shadow", "Text shadow" },
}

local DEFAULTS = {
  scale = 1, width = 280, height = 64, totWidth = 190, opacity = 1, radius = 8,
  portrait = false, powerBar = true, classColors = true, incomingHeals = true,
  fadeOutOfRange = true, rangeAlpha = 0.45, roleIcons = true, lowHealth = true,
  hideBlizzard = true, ownFonts = true, locked = true,
  mirrorTarget = true, grid = 16, snap = true,
  auraSize = 22, castBar = true, auraTimers = false, menuMode = "game",
  showBuffs = { player = true, target = true }, showDebuffs = { player = true, target = true },
  textShadow = true, shadowDistance = 1, shadowAlpha = 0.8, textOutline = false,
  healthText = { player = "both", target = "percent", tot = "percent" },
  powerText = { player = "none", target = "none" }, numbers = "short",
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
  elseif event == "PLAYER_LOGIN" then
    NUF:SetupBindings()
    NUF:CreateFrames()
    NUF:AfterCombat("blizzard", function() NUF:HideBlizzardFrames() end)
    NUF:RegisterSettingsPanel()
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
  elseif msg == "menu game" or msg == "menu quick" then
    NUF.db.menuMode = msg:match("menu (%a+)")
    NUF:ApplyAllBindings()
    NUF:Print("Menu with a key: %s", NUF.db.menuMode == "game" and "the game's menu" or "quick menu")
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
end

function NUF:Debug()
  local m = self.maskSlice
  self:Print("version %s, rounded bars: %s, health colour curve: %s, percent: %s, full numbers: %s, heal spell: %s",
    self.version, m == nil and "?" or (m and "yes" or "no (square bars)"),
    self.curveOK == nil and "?" or tostring(self.curveOK), self.percentOK == nil and "?" or tostring(self.percentOK),
    self.fullOK == nil and "?" or tostring(self.fullOK), tostring(self:RangeSpell(true)))
end
