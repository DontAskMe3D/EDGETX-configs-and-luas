-- TNS| ELRS Alles legal|TNE
-- Stellt Funke und Drohne auf die erlaubten Funkwerte des gewaehlten Landes und
-- speichert sie in der Drohne. Vor dem ersten Start benutzen, nicht erst danach.

---------------------------------------------------------------- Zum Anpassen
-- Grenzwerte je Land: REGELN/werte.txt
-- ANTENNE: Gewinn der Funkenantenne als Faktor (2 dBi = 1.58). 2.4 GHz zaehlt MIT Antenne.
-- RAND: Abstand der Kanalmitte vom Bandrand in MHz
local ANTENNE, RAND = 1.58, 14
-----------------------------------------------------------------------------

local PARTS = { "/SCRIPTS/TOOLS/ELRSQ/pkern.lua", "/SCRIPTS/TOOLS/ELRSQ/legal.lua" }
local env = setmetatable({ ANTENNE = ANTENNE, RAND = RAND }, { __index = _ENV })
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
