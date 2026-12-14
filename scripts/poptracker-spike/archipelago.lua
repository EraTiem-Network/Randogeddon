-- PopTracker spike (2026-12-03), mode "archipelago": records the files the pack loads, then prints each mapped
-- section's AccessibilityLevel and AvailableChestCount as JSON (RG-STATE lines) about once a second, while PopTracker
-- is connected to a game server by its command line (--ap-host, --ap-slot, --ap-password)
local real = Tracker
local loaded = {}
Tracker = setmetatable({}, {
  __index = function(_, k)
    local v = real[k]
    if type(v) == "function" then
      return function(self, ...)
        if self == Tracker then self = real end
        if k == "AddMaps" or k == "AddLocations" or k == "AddItems" or k == "AddLayouts" then
          table.insert(loaded, k .. "=" .. tostring((...)))
        end
        return v(self, ...)
      end
    end
    return v
  end,
  __newindex = function(_, k, v) real[k] = v end,
})
ScriptHost:LoadScript("scripts/rg_pack_init.lua")
Tracker = real
print("RG-FILES " .. table.concat(loaded, ";"))
local function first(v) while type(v) == "table" do v = v[1] end return v end
local frames, step = 0, 0
local function dump(tag)
  local parts = {}
  for id, v in pairs(LOCATION_MAPPING or (Locations and Locations.MAPPING) or {}) do
    local code = first(v)
    local s = type(code) == "string" and Tracker:FindObjectForCode(code)
    if s then table.insert(parts, string.format('"%s":[%d,%d]', code, s.AccessibilityLevel or -1, s.AvailableChestCount or -1)) end
  end
  print("RG-STATE " .. tag .. " {" .. table.concat(parts, ",") .. "}")
end
ScriptHost:AddOnFrameHandler("rg", function()
  frames = frames + 1
  if frames % 60 ~= 0 then return end
  step = step + 1
  dump("t" .. step)
end)
