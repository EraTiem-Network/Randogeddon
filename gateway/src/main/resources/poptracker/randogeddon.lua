-- Randogeddon: put in front of a tracker pack's own scripts/init.lua (renamed scripts/rg_pack_init.lua) in the copy the
-- gateway runs PopTracker on (PopTrackers.kt). It loads the pack as PopTracker would, then the sections the gateway read
-- of the pack (scripts/rg_sections.lua: RG_SECTIONS, each { code, { rule sets of its visibility } }), and prints on
-- stdout, whenever it changed (and at least every half minute, and again after each connection), one line
-- "RG-STATE {json}": per section [AccessibilityLevel, AvailableChestCount, visible 1/0]. Whenever the pack switches the
-- tab shown (Tracker:UiHint("ActivateTab", title)) it prints "RG-TAB <the title as a JSON string>".
--
-- Only PopTracker's documented pack API is used. A section's visibility isn't readable from Lua, so its
-- visibility_rules are checked here with PopTracker's own counts (ProviderCountForCode) and the pack's $ functions.
-- The tab switches aren't readable either: the one method UiHint of PopTracker's own `Tracker` is wrapped (through its
-- metatable) so that it notes the switches on the way. The global `Tracker` itself must stay PopTracker's own object:
-- with a table in its place (one that passed everything on) PopTracker read every section as not reachable.
-- Nothing of ours may break a pack: each of our parts is guarded, and the pack's own scripts run as they would.

local function quoted(text)
  return '"' .. text:gsub('[%c"\\]', function(c) return string.format("\\u%04x", c:byte()) end) .. '"'
end

-- UiHint wrapped where PopTracker's object finds its methods: in its metatable's __index (a table, or a function as in
-- PopTracker 0.36.0). Where that can't be reached or changed (another PopTracker), the switches just aren't noted.
pcall(function()
  local mt = getmetatable(Tracker)
  if type(mt) ~= "table" then return end
  local index = mt.__index
  local function note(name, value)
    pcall(function()
      if name == "ActivateTab" and type(value) == "string" then print("RG-TAB " .. quoted(value)) end
    end)
  end
  if type(index) == "table" then
    local real = index.UiHint
    if type(real) == "function" then
      index.UiHint = function(self, name, value, ...)
        note(name, value)
        return real(self, name, value, ...)
      end
    end
  elseif type(index) == "function" then
    -- Every other key read as before; UiHint's wrapper made once per function PopTracker gives for it (reading it twice
    -- gives the same one)
    local wrapped = {}
    mt.__index = function(self, key)
      local value = index(self, key)
      if key == "UiHint" and type(value) == "function" then
        local call = wrapped[value]
        if not call then
          call = function(s, name, v, ...)
            note(name, v)
            return value(s, name, v, ...)
          end
          wrapped[value] = call
        end
        return call
      end
      return value
    end
  end
end)

-- The state's next line is printed whatever it is, after a connection (it starts anew from the slot's items then)
local last = nil
pcall(function()
  Archipelago:AddClearHandler("randogeddon", function() last = nil end)
end)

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

-- At most this many frames without a line (at 4 frames a second, half a minute): the gateway sees it still reports
local QUIET_FRAMES = 120

local frames = 0
local quiet = 0
local function report()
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
  if line ~= last or quiet >= QUIET_FRAMES then
    last = line
    quiet = 0
    print("RG-STATE " .. line)
  end
end

ScriptHost:AddOnFrameHandler("randogeddon", function()
  frames = frames + 1
  quiet = quiet + 1
  if frames % 2 ~= 0 then return end
  pcall(report)
end)
