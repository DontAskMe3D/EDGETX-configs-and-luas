-- TNS|Finder Drohne|TNE
-- Verlorene Drohne suchen: Signalstaerke mit Toenen, feste Sendeleistung,
-- letzte GPS-Position und vermuteter Aufschlagpunkt mit QR-Code fuers Handy.

-- Kartenseite fuer die Suchstrecke, nur Grossbuchstaben und Ziffern, hoechstens
-- 30 Zeichen. "" = Ansicht "Strecke" weglassen.
local KARTE = "HTTPS://DONTASKME3D.GITHUB.IO/"

-- Erst alle Teile einzeln uebersetzen, dann die sparsame Fassung benutzen
local PARTS = { "/SCRIPTS/TOOLS/ELRSQ/pkern.lua", "/SCRIPTS/TOOLS/ELRSQ/finder.lua" }
local env = setmetatable({ KARTE = KARTE }, { __index = _ENV })
for _, p in ipairs({ PARTS[1], PARTS[2], "/SCRIPTS/TOOLS/ELRSQ/qr.lua", "/SCRIPTS/TOOLS/ELRSQ/absturz.lua" }) do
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
