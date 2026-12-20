-- Randogeddon: put in front of a tracker pack's own scripts/init.lua (renamed scripts/rg_pack_init.lua) in the copy the
-- gateway runs PopTracker on (PopTrackers.kt). It loads the pack as PopTracker would, then the sections the gateway read
-- of the pack (scripts/rg_sections.lua: RG_SECTIONS, each { code, { rule sets of its visibility } }), and prints on
-- stdout, whenever it changed (and at least every half minute, and again after each connection), one line
-- "RG-STATE {json}": per section [AccessibilityLevel, AvailableChestCount, visible 1/0]. Whenever the pack switches the
-- tab shown (Tracker:UiHint("ActivateTab", title)) it prints "RG-TAB <the title as a JSON string>".
--
-- It also reports the items the pack's item grids name (scripts/rg_items.lua, written by the gateway as well: RG_ITEMS,
-- their codes; a copy without it has no items part): each code is looked up once (Tracker:FindObjectForCode) and the
-- item found is kept (a kept item reads its state as it is now). About once a second all of them are read, and whenever
-- that changed (and at least every half minute, and again after each connection) one line is printed:
-- "RG-ITEMS {json}": per code found [Type, Active 1/0, CurrentStage, AcquiredCount, Icon, BadgeText, BadgeTextColor].
-- PopTracker aborts a callback that runs too long ("Execution aborted. Limit reached."; a lookup that finds nothing
-- walks every item the pack's Lua made, and about 1 000 of them use up a callback's whole budget, the pack's own code
-- it calls included), so the lookups and the reading are cut into small pieces, a few each frame. Only the properties
-- named in readItem are read: reading one an item doesn't have prints the item's name on PopTracker's output.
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

-- The state's next line is printed whatever it is, after a connection (it starts anew from the slot's items then); the
-- items' too, and the codes not found yet are looked up once more a little later (a pack may make items from the slot's
-- data when it connects)
local last = nil
local itemsLast = nil
local itemsConnected = false
pcall(function()
  Archipelago:AddClearHandler("randogeddon", function()
    last = nil
    itemsLast = nil
    itemsConnected = true
  end)
end)

ScriptHost:LoadScript("scripts/rg_pack_init.lua")
ScriptHost:LoadScript("scripts/rg_sections.lua")
pcall(function() ScriptHost:LoadScript("scripts/rg_items.lua") end)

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

-- The items' states

-- Lookups a frame at most (one that finds nothing walks every item the pack's Lua made)
local LOOKUPS_PER_FRAME = 25
-- Items read a frame at most
local READS_PER_FRAME = 120
-- A full read starts this many frames after the last one started at the earliest (at 4 frames a second, a second)
local READ_FRAMES = 4
-- The codes not found are looked up once more this many frames after a connection (at 4 a second, five seconds)
local RETRY_FRAMES = 20

local codes = {}     -- the codes asked for, each once, in the list's order
local heads = {}     -- by a code's index: the start of its entry in the line ("code":[)
local found = {}     -- by a code's index: its item as found (kept, it stays live); false: not found
local states = {}    -- by a code's index: its item's values last read and its entry built of them (reused)
local order = {}     -- the indices of the codes found, in the list's order
local orderStale = false
local lookups = {}   -- the indices to look up in the lookup pass that runs
local lookAt = 1     -- the next one of them
local retryAt = nil  -- the frame the codes not found are looked up again at
local readAt = nil   -- the next of [order] to read in the read pass that runs; nil: none runs
local readStarted = -READ_FRAMES
local changed = false
local itemsQuiet = 0
local parts = {}
local partCount = 0

pcall(function()
  if type(RG_ITEMS) ~= "table" then return end
  local seen = {}
  for _, code in ipairs(RG_ITEMS) do
    -- "@Location/Section" names a section, not an item
    if type(code) == "string" and code ~= "" and code:sub(1, 1) ~= "@" and not seen[code] then
      seen[code] = true
      codes[#codes + 1] = code
      heads[#codes] = quoted(code) .. ":["
      found[#codes] = false
      lookups[#codes] = #codes
    end
  end
end)

local toInteger = math.tointeger or function(n) return n end

-- A number as a whole one (0 where it is none)
local function int(n)
  if type(n) ~= "number" or n ~= n then return 0 end
  return toInteger(math.floor(n)) or 0
end

local function text(value)
  if type(value) == "string" then return value end
  return ""
end

local function get(object, key)
  return object[key]
end

-- One property of PopTracker's object; nil where reading it failed
local function read(object, key)
  local ok, value = pcall(get, object, key)
  if ok then return value end
  return nil
end

local function find(code)
  return Tracker:FindObjectForCode(code)
end

-- The next lookups of the lookup pass that runs
local function lookStep()
  local n = 0
  while lookAt <= #lookups and n < LOOKUPS_PER_FRAME do
    local i = lookups[lookAt]
    lookAt = lookAt + 1
    n = n + 1
    local ok, item = pcall(find, codes[i])
    if ok and type(item) == "userdata" then
      local kind = read(item, "Type")
      if type(kind) == "string" then
        found[i] = item
        states[i] = { kind }
        orderStale = true
      end
    end
  end
end

-- An item's values now (its Type read when it was found); its entry built anew where one of them changed. A Lua-made
-- item ("custom") has no Active, CurrentStage or AcquiredCount; its IconMods are written into its Icon as PopTracker
-- writes a JSON item's (FILE:mod,mod).
local function readItem(i)
  local item = found[i]
  local state = states[i]
  local kind = state[1]
  local active, stage, count, icon = 0, 0, 0, nil
  if kind == "custom" then
    icon = text(read(item, "Icon"))
    local mods = text(read(item, "IconMods"))
    if mods ~= "" and icon ~= "" then icon = icon .. (icon:find(":", 1, true) and "," or ":") .. mods end
  else
    active = read(item, "Active") and 1 or 0
    stage = int(read(item, "CurrentStage"))
    count = int(read(item, "AcquiredCount"))
    icon = text(read(item, "Icon"))
  end
  local badge = text(read(item, "BadgeText"))
  local color = text(read(item, "BadgeTextColor"))
  if state[8] == nil or state[2] ~= active or state[3] ~= stage or state[4] ~= count or state[5] ~= icon
    or state[6] ~= badge or state[7] ~= color then
    state[2], state[3], state[4], state[5], state[6], state[7] = active, stage, count, icon, badge, color
    state[8] = heads[i] .. quoted(kind) .. "," .. active .. "," .. stage .. "," .. count .. "," .. quoted(icon) .. ","
      .. quoted(badge) .. "," .. quoted(color) .. "]"
    changed = true
  end
end

-- The line of the read pass that ended, printed where it is another than the last one or the quiet time is over
local function printItems()
  if not changed and itemsLast ~= nil and itemsQuiet < QUIET_FRAMES then return end
  for k = 1, #order do parts[k] = states[order[k]][8] end
  for k = #order + 1, partCount do parts[k] = nil end
  partCount = #order
  local line = "{" .. table.concat(parts, ",", 1, partCount) .. "}"
  if line ~= itemsLast or itemsQuiet >= QUIET_FRAMES then
    itemsLast = line
    itemsQuiet = 0
    print("RG-ITEMS " .. line)
  end
end

-- The next items of the read pass that runs, or a new pass where it is time
local function readStep()
  if readAt == nil then
    if frames - readStarted < READ_FRAMES then return end
    if orderStale then
      orderStale = false
      for k = #order, 1, -1 do order[k] = nil end
      for i = 1, #codes do
        if found[i] then order[#order + 1] = i end
      end
    end
    readAt = 1
    readStarted = frames
  end
  -- Moved on first: a piece that fails isn't tried again and again
  local from, stop = readAt, math.min(#order, readAt + READS_PER_FRAME - 1)
  readAt = stop + 1
  for k = from, stop do readItem(order[k]) end
  if readAt > #order then
    readAt = nil
    printItems()
    changed = false
  end
end

-- The items' work of a frame: a lookup pass's next lookups where one runs, else a read pass's next items
local function itemsStep()
  if #codes == 0 then return end
  itemsQuiet = itemsQuiet + 1
  if itemsConnected then
    itemsConnected = false
    retryAt = frames + RETRY_FRAMES
  end
  if lookAt > #lookups and retryAt ~= nil and frames >= retryAt then
    retryAt = nil
    for k = #lookups, 1, -1 do lookups[k] = nil end
    for i = 1, #codes do
      if not found[i] then lookups[#lookups + 1] = i end
    end
    lookAt = 1
  end
  if lookAt <= #lookups then
    lookStep()
  else
    readStep()
  end
end

ScriptHost:AddOnFrameHandler("randogeddon", function()
  frames = frames + 1
  quiet = quiet + 1
  if frames % 2 == 0 then pcall(report) end
  pcall(itemsStep)
end)
