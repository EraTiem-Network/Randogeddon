-- Randogeddon: put in front of a tracker pack's own scripts/init.lua (renamed scripts/rg_pack_init.lua) in the copy the
-- gateway runs PopTracker on (PopTrackers.kt). It loads the pack as PopTracker would, then the sections the gateway read
-- of the pack (scripts/rg_sections.lua: RG_SECTIONS, each { code, { rule sets of its visibility } }), and prints on
-- stdout, whenever it changed, one line "RG-STATE {json}": per section [AccessibilityLevel, AvailableChestCount,
-- visible 1/0]. Only PopTracker's documented pack API is used. A section's visibility isn't readable from Lua, so its
-- visibility_rules are checked here with PopTracker's own counts (ProviderCountForCode) and the pack's $ functions.

ScriptHost:LoadScript("scripts/rg_pack_init.lua")
ScriptHost:LoadScript("scripts/rg_sections.lua")

local unpack = table.unpack or unpack

-- One code of a rule: "item", "item:3", "$function|arg|arg", "@Location/Section"; "[code]" (sequence break) and
-- "{code}" (inspect) count as holding for visibility, "^" (a function giving an AccessibilityLevel) is dropped
local function holds(code)
  local inner = code:match("^%[(.*)%]$") or code:match("^{(.*)}$")
  if inner then return true end
  code = code:gsub("^%^", "")
  if code:sub(1, 1) == "$" then
    local parts = {}
    for part in code:sub(2):gmatch("[^|]+") do parts[#parts + 1] = part end
    local f = _G[parts[1]]
    if type(f) ~= "function" then return false end
    local ok, result = pcall(f, unpack(parts, 2))
    if not ok then return false end
    if type(result) == "boolean" then return result end
    return (tonumber(result) or 0) > 0
  end
  if code:sub(1, 1) == "@" then
    local section = Tracker:FindObjectForCode(code)
    return section ~= nil and (section.AccessibilityLevel or 0) > 0
  end
  local name, n = code:match("^(.-):(%d+)$")
  if name then return Tracker:ProviderCountForCode(name) >= tonumber(n) end
  return Tracker:ProviderCountForCode(code) > 0
end

-- A rule set holds where any one of its rules does (each: all its codes)
local function anyRule(rules)
  for _, rule in ipairs(rules) do
    local all = true
    for _, code in ipairs(rule) do
      if not holds(code) then all = false break end
    end
    if all then return true end
  end
  return false
end

local function visible(sets)
  for _, rules in ipairs(sets) do
    if not anyRule(rules) then return false end
  end
  return true
end

local function quoted(text)
  return '"' .. text:gsub('[%c"\\]', function(c) return string.format("\\u%04x", c:byte()) end) .. '"'
end

local last = nil
local frames = 0
ScriptHost:AddOnFrameHandler("randogeddon", function()
  frames = frames + 1
  if frames % 2 ~= 0 then return end
  local parts = {}
  for _, entry in ipairs(RG_SECTIONS or {}) do
    local section = Tracker:FindObjectForCode(entry[1])
    if section then
      local ok, seen = pcall(visible, entry[2])
      parts[#parts + 1] = string.format("%s:[%d,%d,%d]", quoted(entry[1]), section.AccessibilityLevel or 0,
        section.AvailableChestCount or 0, (not ok or seen) and 1 or 0)
    end
  end
  local line = "{" .. table.concat(parts, ",") .. "}"
  if line ~= last then
    last = line
    print("RG-STATE " .. line)
  end
end)
