-- NodoUnitFrames: player, target, target-of-target and focus frames with click casting.
-- Core: saved settings, colours, helpers, the combat queue and the slash command.
local ADDON, NUF = ...
_G.NodoUnitFrames = NUF

NUF.version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")
  or (GetAddOnMetadata and GetAddOnMetadata(ADDON, "Version")) or "?"
NUF.path = "Interface\\AddOns\\" .. ADDON .. "\\"

-- two themes (chosen under Colours): "nodo", apple green on slate, the one NUF starts with ...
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
  combo    = { 0.878, 0.420, 0.235 }, -- #e06b3c combo points
  text     = { 0.933, 0.941, 0.918 }, -- #eef0ea
  muted    = { 0.639, 0.663, 0.608 }, -- #a3a99b
  ink      = { 0.114, 0.125, 0.102 }, -- #1d201a text on light bars
  shadow   = { 0, 0, 0 },
  -- dispellable debuffs' triangle, by type
  dispelMagic   = { 0.20, 0.60, 1.00 },
  dispelCurse   = { 0.60, 0.00, 1.00 },
  dispelDisease = { 0.765, 0.510, 0.000 }, -- #c38200
  dispelPoison  = { 0.00, 0.60, 0.00 },
}
-- ... and "blizzard": brown, gold and black like the game's own windows, in the game's font
local BLIZZARD = {
  health   = { 0.086, 0.541, 0.086 }, -- #168a16
  hostile  = { 0.702, 0.125, 0.059 }, -- #b3200f
  neutral  = { 0.710, 0.541, 0.000 }, -- #b58a00
  incoming = { 0.373, 0.827, 0.373 }, -- #5fd35f
  target   = { 1, 1, 1 },
  surface  = { 0.090, 0.063, 0.039 }, -- #17100a
  track    = { 0.051, 0.035, 0.024 }, -- #0d0906
  border   = { 0.549, 0.420, 0.208 }, -- #8c6b35 bronze
  mana     = { 0.122, 0.310, 0.820 }, -- #1f4fd1
  rage     = { 0.769, 0.118, 0.118 }, -- #c41e1e
  energy   = { 0.851, 0.702, 0.000 }, -- #d9b300
  combo    = { 1.000, 0.690, 0.000 }, -- #ffb000
  text     = { 1, 1, 1 },
  muted    = { 0.761, 0.659, 0.471 }, -- #c2a878
  ink      = { 1, 1, 1 },             -- text on the fill: white with a shadow ...
  inkDark  = { 0.114, 0.078, 0.031 }, -- ... and dark on light class colours
  shadow   = { 0, 0, 0 },
  title    = { 1.000, 0.820, 0.000 }, -- #ffd100 the game's gold
  heading  = { 1.000, 0.820, 0.000 },
  accent   = { 1.000, 0.820, 0.000 },
  thumb    = { 0.804, 0.651, 0.349 }, -- #cda659
  value    = { 1, 1, 1 },
  ring     = { 0.690, 0.541, 0.271 }, -- #b08a45 around portraits
  aggro    = { 1.000, 0.176, 0.102 }, -- #ff2d1a
  cast     = { 0.722, 0.478, 0.000 }, -- #b87a00
  castLocked = { 0.420, 0.388, 0.341 }, -- #6b6357
  dispelMagic = NUF.LOOK.dispelMagic, dispelCurse = NUF.LOOK.dispelCurse,
  dispelDisease = NUF.LOOK.dispelDisease, dispelPoison = NUF.LOOK.dispelPoison,
}
-- colours a theme may leave out: then they are the same as another one (also when that one is set by hand)
local SAME_AS = { title = "text", heading = "muted", accent = "health", thumb = "health", value = "incoming",
  ring = "health", aggro = "hostile", cast = "text", castLocked = "muted", inkDark = "ink" }
NUF.THEMES = {
  { "nodo", "Nodo", "Apple green on slate, flat, with its own fonts", NUF.LOOK },
  { "blizzard", "Blizzard", "Brown, gold and black, in the game's font", BLIZZARD },
}

-- per frame (the Frames tab): size, layout, texts, power, buffs and debuffs
NUF.FRAME_DEFAULTS = {
  player = { width = 280, height = 64, scale = 1, classColor = false, roleIcon = true,
    mirror = false, portrait = true, portraitSide = "left",
    healthText = "both", percent = false, numbers = "short", power = true, powerText = "none",
    buffs = true, buffSize = 22, buffMax = 16, buffTimers = true,
    debuffs = true, debuffSize = 22, debuffMax = 10, debuffTimers = true },
  target = { width = 280, height = 64, scale = 1, classColor = false, roleIcon = true,
    mirror = true, portrait = true, portraitSide = "right",
    healthText = "both", percent = false, numbers = "short", power = true, powerText = "none",
    buffs = true, buffSize = 22, buffMax = 12, buffTimers = true,
    debuffs = true, debuffSize = 22, debuffMax = 10, debuffTimers = true },
  -- (off until switched on; looks like the target frame, smaller)
  tot = { enabled = false, scale = 0.75, classColor = false, roleIcon = true,
    width = 280, height = 64, mirror = true, portrait = true, portraitSide = "right",
    healthText = "both", percent = false, numbers = "short", power = true, powerText = "none",
    buffs = false, buffSize = 18, buffMax = 8, buffTimers = false,
    debuffs = false, debuffSize = 18, debuffMax = 6, debuffTimers = false },
  focus = { enabled = true, width = 220, height = 54, scale = 1, classColor = false, roleIcon = true,
    mirror = true, portrait = true, portraitSide = "right",
    healthText = "value", percent = true, numbers = "short", power = true, powerText = "none",
    buffs = true, buffSize = 18, buffMax = 10, buffTimers = true,
    debuffs = true, debuffSize = 18, debuffMax = 10, debuffTimers = true },
}

function NUF:Cfg(key) return self.db.frames[key] end

-- every frame's missing settings from the defaults (also a frame that came with a later version);
-- the first versions kept these for all frames at once: carried over once into each frame
local function migrateOld(db)
  db.frames = db.frames or {}
  local f = db.frames
  for key, defaults in pairs(NUF.FRAME_DEFAULTS) do
    f[key] = f[key] or {}
    -- (role icons and class colours had one switch for everything: switched off there, they stay off on these frames)
    if key ~= "tot" then
      if f[key].roleIcon == nil and db.roleIcons == false then f[key].roleIcon = false end
      if f[key].classColor == nil and db.classColors == false then f[key].classColor = false end
    end
    for k, v in pairs(defaults) do if f[key][k] == nil then f[key][k] = v end end
  end
  if f.migrated then return end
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

local TARGET_LOOK = { "width", "height", "mirror", "portrait", "portraitSide", "healthText", "percent", "numbers",
  "power", "powerText" }
local function migrateFrames(db)
  migrateOld(db)
  -- the target of target had a small look of its own: once to the look your target frame has (and it
  -- stays where it was: saved offsets count in the frame's own scale)
  local f, p = db.frames, db.pos and db.pos.tot
  if f.totLook then return end
  for _, k in ipairs(TARGET_LOOK) do f.tot[k] = f.target[k] end
  if p then p[4], p[5] = p[4] / f.tot.scale, p[5] / f.tot.scale end
  f.totLook = true
end

-- the order and names the settings show
NUF.COLOR_KEYS = {
  { "health", "Health" }, { "hostile", "Hostile / critical" }, { "neutral", "Neutral" },
  { "incoming", "Incoming heal" }, { "target", "Your target" }, { "surface", "Surface" },
  { "border", "Border" }, { "track", "Empty bar" }, { "mana", "Mana" }, { "rage", "Rage" },
  { "energy", "Energy" }, { "combo", "Combo points" }, { "text", "Text" }, { "muted", "Labels" }, { "shadow", "Text shadow" },
}

local DEFAULTS = {
  scale = 1, opacity = 1, radius = 8,
  classColors = true, incomingHeals = true,
  fadeOutOfRange = true, rangeAlpha = 0.45, roleIcons = true, lowHealth = true,
  hideBlizzard = true, ownFonts = true, locked = true,
  grid = 16, snap = true,
  minimapButton = true, minimapAngle = 200, comboPoints = true,
  castBar = true, playerCastBar = true, focusCastBar = true, totems = true, pillars = true,
  group = { hideBlizzard = true }, -- (party and raid settings: Group.lua)
  textShadow = true, shadowDistance = 1, shadowAlpha = 0.8, textOutline = false,

  theme = "nodo",
  colors = {}, themeColors = {}, -- your own colours: the first theme's, and the other themes' by name
  dispel = { show = true, onlyOwn = false, size = 10, sized = true }, -- the triangle on group cells (Dispel.lua)
  alpha = { surface = 1, border = 1, track = 1 }, -- how solid the background, its border and empty bars are
  pos = {
    player = { "CENTER", "UIParent", "CENTER", -300, -180 },
    target = { "CENTER", "UIParent", "CENTER", 20, -180 },
    tot    = { "TOPLEFT", "NodoUnitFramesTarget", "TOPRIGHT", 14, -12 },
    focus  = { "BOTTOMLEFT", "NodoUnitFramesTarget", "TOPRIGHT", 14, 44 }, -- (room for its aura rows above the target of target)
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

----------------------------------------------------------------------------------------------------
-- profiles: the settings are kept per profile (account wide, so every character can use them);
-- each character remembers which one it uses, and keeps its own click casting (that's per class).
--   NodoUnitFramesDB = { profiles = { [name] = settings }, chars = { ["Name - Realm"] = { profile, binds } } }

-- (kept per computer / window: not exported, not copied between profiles)
local LOCAL_ONLY_KEYS = { optionsPos = true, optionsHeight = true, minimapAngle = true }

local function deepCopy(v)
  if type(v) ~= "table" then return v end
  local t = {}
  for k, x in pairs(v) do t[k] = deepCopy(x) end
  return t
end
NUF.DeepCopy = deepCopy

function NUF:LoadProfile()
  local root = NodoUnitFramesDB or {}
  NodoUnitFramesDB = root
  local me = (UnitName("player") or "?") .. " - " .. (GetRealmName and GetRealmName() or "?")
  if type(root.profiles) ~= "table" then
    -- the versions before profiles kept the settings right here: they become "Default", the click
    -- casting goes to the character logging in now
    local old = {}
    for k, v in pairs(root) do old[k] = v end
    for k in pairs(old) do root[k] = nil end
    root.profiles = { Default = old }
    root.chars = { [me] = { profile = "Default", binds = old.binds, bindings = old.bindings } }
    old.binds, old.bindings = nil, nil
  end
  root.chars = root.chars or {}
  root.chars[me] = root.chars[me] or { profile = "Default" }
  local c = root.chars[me]
  if not root.profiles[c.profile] then c.profile = "Default" end
  root.profiles[c.profile] = root.profiles[c.profile] or {}
  self.root, self.charDB, self.charKey = root, c, me
  self.db = root.profiles[c.profile]
end

function NUF:ProfileName() return self.charDB.profile end

function NUF:ProfileNames()
  local list = {}
  for name in pairs(self.root.profiles) do list[#list + 1] = name end
  table.sort(list, function(a, b) return a:lower() < b:lower() end)
  return list
end

-- which characters use a profile
function NUF:ProfileUsers(name)
  local list = {}
  for who, c in pairs(self.root.chars) do
    if c.profile == name then list[#list + 1] = (who:match("^(.-) %- ") or who) end
  end
  table.sort(list)
  return list
end

local function cleanName(name)
  name = tostring(name or ""):gsub("^%s+", ""):gsub("%s+$", "")
  return name ~= "" and name:sub(1, 40) or nil
end

-- switching means a reload (the frames are set up from the settings when the game loads them)
function NUF:UseProfile(name)
  if not self.root.profiles[name] then return end
  if InCombatLockdown() then self:Print("not in combat") return end
  self.charDB.profile = name
  ReloadUI()
end

-- a copy of the current settings under a new name (and this character goes on with the copy)
function NUF:SaveProfileAs(name)
  name = cleanName(name)
  if not name then return false, "give it a name" end
  if self.root.profiles[name] then return false, "that name is taken" end
  -- the copy is the same as what's on screen: this character just carries on with it, no reload
  self.root.profiles[name] = deepCopy(self.db)
  self.charDB.profile = name
  self.db = self.root.profiles[name]
  if self.RefreshOptions then self:RefreshOptions() end
  return true
end

-- the settings of another profile (e.g. the one another character uses) taken over into the
-- current one, like importing its text; this character's window and minimap button stay put.
-- Applied by a reload.
function NUF:CopyProfileFrom(name)
  local src = self.root.profiles[name]
  if not src or src == self.db then return false, "nothing to copy" end
  if InCombatLockdown() then return false, "not in combat" end
  local keep = {}
  for k in pairs(LOCAL_ONLY_KEYS) do keep[k] = self.db[k] end
  for k in pairs(self.db) do self.db[k] = nil end
  for k, v in pairs(deepCopy(src)) do self.db[k] = v end
  for k, v in pairs(keep) do self.db[k] = v end
  ReloadUI()
  return true
end

function NUF:DeleteProfile(name)
  if name == self:ProfileName() then return false, "it's in use by this character" end
  self.root.profiles[name] = nil
  for _, c in pairs(self.root.chars) do
    if c.profile == name then c.profile = "Default" end
  end
  return true
end

-- export / import: one line of text to share (guild chat, Discord, ...). The settings are written
-- in a small text format of our own (read back without running anything), then base64.
-- Window and minimap button places stay out; click casting is per class and not in profiles.
local LOCAL_ONLY = LOCAL_ONLY_KEYS

local function write(v, out)
  local t = type(v)
  if t == "table" then
    out[#out + 1] = "{"
    for k, x in pairs(v) do
      local kt, xt = type(k), type(x)
      if (kt == "string" or kt == "number") and (xt == "table" or xt == "string" or xt == "number" or xt == "boolean") then
        write(k, out)
        write(x, out)
      end
    end
    out[#out + 1] = "}"
  elseif t == "string" then
    out[#out + 1] = "s" .. #v .. ":" .. v
  elseif t == "number" then
    out[#out + 1] = "n" .. string.format("%.10g", v) .. ";"
  elseif t == "boolean" then
    out[#out + 1] = v and "T" or "F"
  end
end

local function read(text, pos, depth)
  if depth > 12 then error("too deep") end
  local c = text:sub(pos, pos)
  if c == "{" then
    local t = {}
    pos = pos + 1
    while text:sub(pos, pos) ~= "}" do
      if pos > #text then error("cut off") end
      local k, x
      k, pos = read(text, pos, depth + 1)
      x, pos = read(text, pos, depth + 1)
      if type(k) == "table" then error("bad key") end
      t[k] = x
    end
    return t, pos + 1
  elseif c == "s" then
    local len, rest = text:match("^(%d+):()", pos + 1)
    if not len then error("bad text") end
    len = tonumber(len)
    return text:sub(rest, rest + len - 1), rest + len
  elseif c == "n" then
    local num, rest = text:match("^([%-%d%.eE+]+);()", pos + 1)
    if not num or not tonumber(num) then error("bad number") end
    return tonumber(num), rest
  elseif c == "T" or c == "F" then
    return c == "T", pos + 1
  end
  error("unknown data")
end

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64VAL = {}
for i = 1, 64 do B64VAL[B64:sub(i, i)] = i - 1 end

local function encode(data)
  local out = {}
  for i = 1, #data, 3 do
    local a, b, c = data:byte(i, i + 2)
    local n = a * 65536 + (b or 0) * 256 + (c or 0)
    local q1, q2 = math.floor(n / 262144), math.floor(n / 4096) % 64
    local q3, q4 = math.floor(n / 64) % 64, n % 64
    out[#out + 1] = B64:sub(q1 + 1, q1 + 1) .. B64:sub(q2 + 1, q2 + 1)
      .. (b and B64:sub(q3 + 1, q3 + 1) or "=") .. (c and B64:sub(q4 + 1, q4 + 1) or "=")
  end
  return table.concat(out)
end

local function decode(text)
  text = text:gsub("[^%w%+/=]", "")
  local out = {}
  for i = 1, #text, 4 do
    local chunk = text:sub(i, i + 3)
    local n, pad = 0, 0
    for j = 1, 4 do
      local ch = chunk:sub(j, j)
      if ch == "=" or ch == "" then pad = pad + 1 n = n * 64
      else
        local v = B64VAL[ch]
        if not v then error("not base64") end
        n = n * 64 + v
      end
    end
    local a, b, c = math.floor(n / 65536), math.floor(n / 256) % 256, n % 256
    out[#out + 1] = string.char(a) .. (pad < 2 and string.char(b) or "") .. (pad < 1 and string.char(c) or "")
  end
  return table.concat(out)
end
NUF.Base64Encode, NUF.Base64Decode = encode, decode

local PREFIX = "NUF1:"

-- everything a fresh profile has: only what differs from it is exported (shorter text)
local function fullDefaults()
  local d = deepCopy(DEFAULTS)
  d.frames = { migrated = true, totLook = true }
  for key, f in pairs(NUF.FRAME_DEFAULTS) do d.frames[key] = deepCopy(f) end
  if NUF.GROUP_DEFAULTS then
    for mode, g in pairs(NUF.GROUP_DEFAULTS) do d.group[mode] = deepCopy(g) end
  end
  return d
end

local function diff(v, d)
  if type(v) == "table" then
    local t, any = {}, false
    for k, x in pairs(v) do
      local sub = diff(x, type(d) == "table" and d[k] or nil)
      if sub ~= nil then t[k] = sub any = true end
    end
    return any and t or nil
  end
  if v ~= d then return v end
end

-- a profile filled up with the defaults (frames and grids included)
local function fillDefaults(profile)
  local d = fullDefaults()
  copyDefaults(profile, d)
end

function NUF:ExportProfile()
  local t = {}
  for k, v in pairs(self.db) do
    if not LOCAL_ONLY[k] then t[k] = v end
  end
  t = diff(t, fullDefaults()) or {}
  local out = {}
  write(t, out)
  return PREFIX .. encode(table.concat(out))
end

-- only what the addon knows, with the right kinds of values, is taken over
local KNOWN_TABLES = { frames = true, group = true, groupPos = true, pos = true, colors = true, alpha = true }
local function sanitize(src, defaults, top)
  local t = {}
  for k, v in pairs(src) do
    local d = defaults and defaults[k]
    if top and d == nil and not KNOWN_TABLES[k] then
      -- not a setting of ours: left out
    elseif type(v) == "table" then
      if d == nil or type(d) == "table" then t[k] = sanitize(v, type(d) == "table" and d or nil) end
    elseif d == nil or type(d) == type(v) then
      t[k] = v
    end
  end
  return t
end

function NUF:ImportProfile(name, text)
  name = cleanName(name)
  if not name then return false, "give it a name" end
  if self.root.profiles[name] then return false, "that name is taken" end
  text = tostring(text or ""):gsub("%s", "")
  if text:sub(1, #PREFIX) ~= PREFIX then return false, "that's not a NodoUnitFrames profile" end
  local ok, data = pcall(function()
    local raw = decode(text:sub(#PREFIX + 1))
    local t, pos = read(raw, 1, 0)
    if type(t) ~= "table" or pos ~= #raw + 1 then error("bad data") end
    return t
  end)
  if not ok then return false, "the text is damaged or incomplete" end
  local profile = sanitize(data, DEFAULTS, true)
  fillDefaults(profile)
  self.root.profiles[name] = profile
  return true
end

-- the theme holds from login to the next reload (switching reloads, like switching the profile)
function NUF:LoadTheme()
  self.blizzard = self.db.theme == "blizzard"
  if self.blizzard then self.LOOK = BLIZZARD end
end

function NUF:UseTheme(name)
  if name == self.db.theme then return end
  if InCombatLockdown() then self:Print("not in combat") return end
  self.db.theme = name
  self.root.reopen = true -- (the settings come back after the reload, on the same page)
  ReloadUI()
end

-- your own colours, kept per theme
function NUF:CustomColors()
  if not self.blizzard then return self.db.colors end
  local t = self.db.themeColors
  t.blizzard = t.blizzard or {}
  return t.blizzard
end

-- the corners: set in the settings, small and fixed in the Blizzard theme
function NUF:Radius() return self.blizzard and 4 or self.db.radius end

-- a colour from the settings, or the theme's
function NUF:Color(key)
  local c = self.db and self:CustomColors()[key]
  if c then return c[1], c[2], c[3] end
  c = self.LOOK[key]
  if not c then return self:Color(SAME_AS[key]) end
  return c[1], c[2], c[3]
end

function NUF:ClassColor(class)
  if not class or self.issecret(class) then return end
  local c = class and (CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[class] or RAID_CLASS_COLORS and RAID_CLASS_COLORS[class])
  if c then return c.r, c.g, c.b end
end

-- the game hands addons health, power and similar values as hidden ("secret") values: they can be
-- given to bars and text, never compared or calculated with
local issecretvalue = issecretvalue or function() return false end
NUF.issecret = issecretvalue

-- yes/no answers about a unit can come hidden too (in dungeons, in a fight): a hidden one counts as
-- "no" (dead, ghost, leader, player, attackable, ...), for "connected" as "yes"; a hidden text (a
-- role) as none
function NUF.yes(v) return not issecretvalue(v) and v and true or false end
function NUF.plain(v) if issecretvalue(v) then return nil end return v end
function NUF.connected(unit)
  local v = UnitIsConnected(unit)
  if issecretvalue(v) then return true end
  return v
end

-- changes to the secure frames (size, position, click attributes) wait until the fight is over
local queue = {}
function NUF:AfterCombat(key, fn)
  if not InCombatLockdown() then fn() return end
  queue[key] = fn
end

-- runs a step of building or updating; an error stops only that step (not the frames after it)
-- and is shown once in the chat, so it can be reported
local reported = {}
-- error log: every error of the addon (caught by Try, or anywhere else in our files) is kept in the
-- saved variables (NodoUnitFramesDB.errors, newest last, the same one counted up), so it can be read
-- after a /reload or logout without screenshots
local LOG_MAX = 60
function NUF:LogError(what, err, stack)
  local root = NodoUnitFramesDB
  if type(root) ~= "table" then return end
  root.errors = root.errors or {}
  local log = root.errors
  err = tostring(err)
  for _, e in ipairs(log) do
    if e.what == what and e.err == err then
      e.count = (e.count or 1) + 1
      e.last = date("%Y-%m-%d %H:%M:%S")
      return
    end
  end
  log[#log + 1] = { what = what, err = err, stack = stack, count = 1, first = date("%Y-%m-%d %H:%M:%S"),
    last = date("%Y-%m-%d %H:%M:%S"), version = C_AddOns and C_AddOns.GetAddOnMetadata
      and C_AddOns.GetAddOnMetadata("NodoUnitFrames", "Version") or nil }
  while #log > LOG_MAX do table.remove(log, 1) end
end

-- errors that don't pass Try (the game's own error window shows them as before)
if geterrorhandler and seterrorhandler then
  local previous = geterrorhandler()
  seterrorhandler(function(msg, ...)
    if type(msg) == "string" and msg:find("NodoUnitFrames", 1, true) then
      pcall(NUF.LogError, NUF, "uncaught", msg, debugstack and debugstack(2, 12, 0) or nil)
    end
    return previous(msg, ...)
  end)
end

function NUF:Try(what, fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then
    err = tostring(err)
    pcall(self.LogError, self, what, err)
    self.lastError = what .. ": " .. err
    if not reported[self.lastError] then
      reported[self.lastError] = true
      self:Print("|cffde5833error|r in %s: %s", what, err)
    end
  end
  return ok
end

-- /nuf auras: your buffs, and how the game files each of them (who cast it, whether it counts as
-- yours, whether you can cancel it). Also kept in the saved variables (NodoUnitFramesDB.auraProbe).
function NUF:ProbeAuras()
  local function show(v)
    if v == nil then return "nil" end
    if issecretvalue(v) then return "hidden" end
    return tostring(v)
  end
  local function passes(id, filter)
    if not (C_UnitAuras and C_UnitAuras.IsAuraFilteredOutByInstanceID) then return "?" end
    local ok, out = pcall(C_UnitAuras.IsAuraFilteredOutByInstanceID, "player", id, filter)
    if not ok then return "err" end
    if issecretvalue(out) then return "hidden" end
    return out and "no" or "yes"
  end
  local lines = {}
  for i = 1, 40 do
    -- (in a fight the game may refuse auras to addons altogether: then no buff lines, the totem
    -- lines below still come)
    local ok, a = pcall(function()
      return C_UnitAuras and C_UnitAuras.GetAuraDataByIndex and C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL")
    end)
    if not ok then lines[#lines + 1] = "buffs: refused (fight)" break end
    if not a then break end
    local id = a.auraInstanceID
    lines[#lines + 1] = ("%s · from %s · mine %s · counts as PLAYER %s · CANCELABLE %s"):format(show(a.name),
      show(a.sourceUnit), show(a.isFromPlayerOrPlayerPet), passes(id, "HELPFUL|PLAYER"), passes(id, "HELPFUL|CANCELABLE"))
  end
  -- the totem slots too: what the game hands over, and what our frames can do with hidden yes/no
  local probeFrame, probeTex = CreateFrame("Button"), UIParent:CreateTexture()
  lines[#lines + 1] = ("alpha from hidden yes/no: button %s, texture %s, cooldown numbers %s"):format(
    tostring(probeFrame.SetAlphaFromBoolean ~= nil), tostring(probeTex.SetAlphaFromBoolean ~= nil),
    tostring(GetCVarBool and GetCVarBool("countdownForCooldowns")))
  for i = 1, 4 do
    if GetTotemInfo then
      local have, name, start, duration = GetTotemInfo(i)
      lines[#lines + 1] = ("totem %d: there %s · %s · start %s · duration %s · left %s"):format(i, show(have), show(name),
        show(start), show(duration), show(GetTotemTimeLeft and GetTotemTimeLeft(i)))
    end
  end
  NodoUnitFramesDB.auraProbe = { when = date("%Y-%m-%d %H:%M:%S"), lines = lines }
  self:Print("%d buffs (also saved for Claude at the next /reload):", #lines)
  for _, l in ipairs(lines) do print("  " .. l) end
end

local collected -- the lines of /nuf debug while it runs: they go into the copy window, not the chat
function NUF:Print(msg, ...)
  local line = select("#", ...) > 0 and msg:format(...) or msg
  if collected then
    collected[#collected + 1] = issecretvalue(line) and "(hidden line)" or line
    return
  end
  print("|cffb6cb53NodoUnitFrames|r: " .. line)
end

-- a window with text to copy. In a fight it doesn't take the keyboard (your keys go on working):
-- click into the text first
local copy
function NUF:ShowCopy(content)
  if not copy then
    copy = CreateFrame("Frame", "NodoUnitFramesCopy", UIParent)
    copy:SetSize(640, 420)
    copy:SetPoint("CENTER")
    copy:SetFrameStrata("FULLSCREEN_DIALOG")
    copy:EnableMouse(true)
    copy.box = self:CreateBox(copy)
    tinsert(UISpecialFrames, "NodoUnitFramesCopy")
    copy.title = copy:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    copy.title:SetPoint("TOPLEFT", 14, -12)
    CreateFrame("Button", nil, copy, "UIPanelCloseButton"):SetPoint("TOPRIGHT", -2, -2)
    local scroll = CreateFrame("ScrollFrame", "NodoUnitFramesCopyScroll", copy, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, -36)
    scroll:SetPoint("BOTTOMRIGHT", -34, 14)
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetFontObject("ChatFontNormal")
    edit:SetWidth(585)
    edit:SetAutoFocus(false)
    edit:SetScript("OnEscapePressed", function() copy:Hide() end)
    edit:SetScript("OnEditFocusGained", function(box) box:HighlightText() end)
    -- the text is only for copying: typing puts it back
    edit:SetScript("OnTextChanged", function(box, byUser)
      if byUser then box:SetText(copy.content) box:HighlightText() end
    end)
    scroll:SetScrollChild(edit)
    scroll:EnableMouse(true)
    scroll:SetScript("OnMouseDown", function() edit:SetFocus() end)
    copy.edit = edit
  end
  local sr, sg, sb = self:Color("surface")
  local br, bg, bb = self:Color("border")
  self:StyleBox(copy.box, math.min(self:Radius(), 10), sr, sg, sb, br, bg, bb, 0.97)
  local fight = InCombatLockdown()
  copy.title:SetText(fight and "/nuf debug: click the text, then Ctrl+C (Mac: Cmd+C). Esc closes"
    or "/nuf debug: Ctrl+C copies (Mac: Cmd+C), Esc closes")
  copy.content = content
  copy.edit:SetText(content)
  copy:Show()
  if fight then copy.edit:ClearFocus() else copy.edit:SetFocus() copy.edit:HighlightText() end
end

-- /nuf debug: everything into the copy window; a part that fails is a line there, the rest still comes
function NUF:ShowDebug()
  collected = {}
  for _, part in ipairs({ "Debug", "DebugNumbers", "PrintEnergy", "DebugAuras" }) do
    local ok, err = pcall(self[part], self)
    if not ok then collected[#collected + 1] = part .. " failed: " .. tostring(err) end
  end
  local lines = collected
  collected = nil
  -- (without colour codes, they would be copied along)
  local content = table.concat(lines, "\n"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  if not self:Try("copy window", self.ShowCopy, self, content) then
    for _, line in ipairs(lines) do self:Print("%s", line) end
  end
end

local events = CreateFrame("Frame")
NUF.events = events
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event, arg1)
  if event == "ADDON_LOADED" and arg1 == ADDON then
    NUF:LoadProfile()
    -- (the triangle's first default, 12, was saved with the settings: once to today's; a 12 chosen later stays)
    local dispel = NUF.db.dispel
    if dispel and not dispel.sized and dispel.size == 12 then dispel.size = nil end
    copyDefaults(NUF.db, DEFAULTS)
    NUF:LoadTheme()
    if NUF.db.grid == 32 then NUF.db.grid = 16 end -- (0.2.0 briefly saved 32)
    migrateFrames(NUF.db)
  elseif event == "PLAYER_LOGIN" then
    NUF:SetupBindings()
    NUF:CreateFrames()
    NUF:AfterCombat("blizzard", function() NUF:HideBlizzardFrames() end)
    NUF:RegisterSettingsPanel()
    NUF:Try("minimap", function() NUF:CreateMinimapButton() end)
    if NUF.root.reopen then
      NUF.root.reopen = nil
      NUF:Try("reopen", function() NUF:ToggleOptions("Colours") end)
    end
  elseif event == "PLAYER_REGEN_ENABLED" then
    for key, fn in pairs(queue) do
      queue[key] = nil
      fn()
    end
  end
end)

-- Blizzard's player, target and focus frames, out of the way (their events off, parented to a hidden frame)
local hidden = CreateFrame("Frame")
hidden:Hide()
function NUF:HideBlizzardFrames()
  if not self.db.hideBlizzard then return end
  for _, name in ipairs({ "PlayerFrame", "TargetFrame", "TargetFrameToT", "FocusFrame" }) do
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
      NUF:ResetSpellBarPlace()
      NUF:Print("positions reset")
    end)
  elseif msg == "test" or msg == "test party" or msg == "test raid" then
    local mode = msg:match("test (%a+)") or "raid"
    if NUF.testMode == mode or (msg == "test" and NUF.testMode) then mode = nil end
    NUF:SetTestMode(mode)
  elseif msg == "auras" then
    NUF:ProbeAuras()
  elseif msg == "errors" then
    local log = NodoUnitFramesDB.errors or {}
    NUF:Print("%d errors kept (written to the saved variables at /reload or logout); /nuf errors clear empties the list", #log)
  elseif msg == "errors clear" then
    NodoUnitFramesDB.errors = {}
    NUF:Print("error log emptied")
  elseif msg == "clicks" then
    NUF.logClicks = not NUF.logClicks
    NUF:Print("click log %s", NUF.logClicks and "on: click your frames" or "off")
  elseif msg == "debug" then
    NUF:ShowDebug()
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
  self:PrintDispel()
  self:PrintMarkers()
  self:PrintSpellBar()
  self:Print("cast bar: %s; last error: %s", tostring(self.castDebug or "no cast seen"), tostring(self.lastError or "none"))
  self:Print("last cast: %s", tostring(self.castInfoDebug or "none seen"))
  -- names beyond Latin: what font they got
  for _, cell in ipairs(self.groupButtons or {}) do
    local t = cell.nameFill:GetText()
    if cell:IsVisible() and type(t) == "string" and not issecretvalue(t) and t:find("[\206-\255]") then
      local file, size = cell.nameFill:GetFont()
      local line = ("foreign name: CreateFontFamily %s, name text %s, font %s %s, object %s"):format(
        tostring(CreateFontFamily ~= nil), tostring(cell.nameFill.nufName), tostring(file),
        tostring(size), tostring(cell.nameFill:GetFontObject() and cell.nameFill:GetFontObject():GetName()))
      self:Print(line)
      NodoUnitFramesDB.fontProbe = line
      break
    end
  end
  -- group cells: colour of the fill, the text colours set on it, and how the two text halves are cut;
  -- your target's cell first (with its heals-over-time row and the buffs the game sees on it)
  local n = 0
  local list = {}
  for _, cell in ipairs(self.groupButtons or {}) do
    if cell:IsVisible() and cell.unit and UnitExists("target") and NUF.yes(UnitIsUnit(cell.unit, "target")) then
      list[1] = cell
    end
  end
  -- (no target in the grid: the first cell that's showing someone)
  if not list[1] then
    for _, cell in ipairs(self.groupButtons or {}) do
      if cell:IsVisible() and cell.unit then list[1] = cell break end
    end
  end
  NodoUnitFramesDB.cellProbe = {}
  for idx, cell in ipairs(list) do
    if idx == 1 and cell.unit and cell:IsVisible() then
      self:Print("probe cell: %s (%s)", tostring(UnitName(cell.unit)), tostring(cell.unit))
      local h = cell.hots
      local shownKids = 0
      if h then for _, k in ipairs({ h:GetChildren() }) do if NUF.yes(k:IsShown()) then shownKids = shownKids + 1 end end end
      local d = cell.debuffs
      self:Print("debuff row: made %s; last refused aura row: %s", tostring(d and true or d), tostring(self.auraBoxError))
      NodoUnitFramesDB.cellProbe[#NodoUnitFramesDB.cellProbe + 1] = ("debuff row made %s; refused: %s"):format(
        tostring(d and true or d), tostring(self.auraBoxError))
      local line = ("hots row of %s: made %s, shown %s, size %s, icons shown %d, unit %s"):format(tostring(cell.unit),
        tostring(h and true or h), tostring(h and h:IsShown()), h and ("%.0fx%.0f"):format(h:GetWidth(), h:GetHeight()) or "-",
        shownKids, tostring(h and h.GetUnit and h:GetUnit()))
      self:Print(line)
      NodoUnitFramesDB.cellProbe[#NodoUnitFramesDB.cellProbe + 1] = line
      for i = 1, 20 do
        local a = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex and C_UnitAuras.GetAuraDataByIndex(cell.unit, i, "HELPFUL")
        if not a then break end
        local passes = "?"
        if C_UnitAuras.IsAuraFilteredOutByInstanceID then
          local ok, out = pcall(C_UnitAuras.IsAuraFilteredOutByInstanceID, cell.unit, a.auraInstanceID, "HELPFUL|PLAYER")
          passes = not ok and "err" or issecretvalue(out) and "hidden" or (out and "no" or "yes")
        end
        local nm = issecretvalue(a.name) and "hidden" or tostring(a.name)
        local line2 = ("  buff %s · mine (HELPFUL|PLAYER) %s"):format(nm, passes)
        self:Print(line2)
        NodoUnitFramesDB.cellProbe[#NodoUnitFramesDB.cellProbe + 1] = line2
      end
    end
  end
  for _, cell in ipairs(self.groupButtons or {}) do
    if n < 2 and cell:IsVisible() and cell.unit then
      n = n + 1
      local fill = cell.health:GetStatusBarTexture()
      local r, g, b = fill:GetVertexColor()
      local fr, fg, fb = cell.nameFill:GetTextColor()
      local kr, kg, kb = cell.nameTrack:GetTextColor()
      local ok, widths = pcall(string.format, "fill part %.0f, empty part %.0f", cell.onFill:GetWidth(),
        cell.onTrack:GetWidth())
      local line = ("cell %s: class %s, fill %.2f %.2f %.2f, text on fill %.2f %.2f %.2f, text on empty %.2f %.2f %.2f, %s"):format(
        tostring(cell.unit), tostring(cell.classFile), r, g, b, fr, fg, fb, kr, kg, kb, ok and widths or "widths hidden")
      self:Print(line)
      NodoUnitFramesDB.cellProbe[#NodoUnitFramesDB.cellProbe + 1] = line
    end
  end
end

function NUF:Debug()
  local m = self.maskSlice
  self:Print("version %s, rounded bars: %s, health colour curve: %s, percent: %s, full numbers: %s, range spell for friends: %s, for enemies: %s (+%d closer)",
    self.version, m == nil and "?" or (m and "yes" or "no (square bars)"),
    self.curveOK == nil and "?" or tostring(self.curveOK), self.percentOK == nil and "?" or tostring(self.percentOK),
    self.fullOK == nil and "?" or tostring(self.fullOK), tostring(self:RangeSpell(true)),
    tostring(self:RangeSpell(false)), #self:CloseSpells())
end
