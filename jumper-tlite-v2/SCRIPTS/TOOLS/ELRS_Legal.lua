-- TNS| ELRS Alles legal|TNE
-- Stellt Funke und Drohne auf die Grenzwerte fuer Deutschland/EU (Stand 12/2026).

---------------------------------------------------------------- Zum Anpassen
-- Leistung der Funke in mW. 2.4 GHz: erlaubt sind 100 mW MIT Antennengewinn, mit
-- der ueblichen 2-dBi-Antenne also rund 60 mW. 868 MHz: 25 mW.
-- Videosender: Leistung in mW, Kanalmitte in MHz (14 MHz Platz bis zum Bandrand)
local GRENZEN = { g24 = 50, r900 = 25, vtx = 25, von = 5739, bis = 5861 }
-----------------------------------------------------------------------------

local PARTS = { "/SCRIPTS/TOOLS/ELRSQ/pkern.lua", "/SCRIPTS/TOOLS/ELRSQ/legal.lua" }
local env = setmetatable({ GRENZEN = GRENZEN }, { __index = _ENV })
for _, p in ipairs(PARTS) do
  loadScript(p)
  collectgarbage()
end
for _, p in ipairs(PARTS) do
  local f = loadScript(p, "b")
  if not f then f = assert(loadScript(p)) end
  f(env)
  collectgarbage()
end
return { run = env.run }
