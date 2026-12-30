-- TNS|ELRS Presets|TNE
-- Presets oben, alle Einstellungen offen darunter. Ein Preset setzt nur Werte,
-- danach laesst sich jede Zeile von Hand aendern.
-- Rate, Leistung, Antenne: im ELRS-Modul. VTX: direkt in Betaflight (MSP).

---------------------------------------------------------------- Zum Anpassen
-- mw    = Sendeleistung der Funke
-- vtx   = Leistung am Videosender in mW, oder "max"
-- g24   = Raten auf 2.4 GHz, wenn Sender UND Empfaenger Gemini koennen
-- r24   = Raten auf 2.4 GHz sonst          r900 = Raten auf 900 MHz
-- xband = Rate auf X-Band (nur mit Gemini-X-Empfaenger)
-- Die erste Rate, die Modul und Empfaenger koennen, gewinnt.
local PRESETS = {
  { name = "Race",       mw = 25,  vtx = 25,    g24 = { "F1000", "K1000" },
    r24 = { "D500", "DK500" }, r900 = { "250Hz", "200Hz" } },
  { name = "Freestyle",  mw = 100, vtx = "max",
    r24 = { "500Hz" },         r900 = { "200Hz", "100Hz" } },
  { name = "Long Range", mw = 100, vtx = "max", xband = "150Hz",
    r24 = { "50Hz" },          r900 = { "100Hz" } },
}
-- Namen der Rate-Profile 1 bis 3 (Preset "Grins - Rates-Auswahl"). Nur fuer die
-- Vorschau beim Blaettern; angezeigt wird danach immer der Name aus der Drohne.
local RATES = { "RACING", "FREESTYL", "CINEMA" }
-----------------------------------------------------------------------------

-- Die T-Lite hat wenig Speicher. Beim ersten Start uebersetzt sie darum beide Teile
-- einzeln; benutzt wird danach die sparsame, fertig uebersetzte Fassung (.luac).
local PARTS = { "/SCRIPTS/TOOLS/ELRSQ/pkern.lua", "/SCRIPTS/TOOLS/ELRSQ/pmenue.lua" }
local env = setmetatable({ PRESETS = PRESETS, RATES = RATES }, { __index = _ENV })
for _, p in ipairs(PARTS) do
  loadScript(p)
  collectgarbage()
end
for _, p in ipairs(PARTS) do
  -- Nicht den env-Parameter von loadScript benutzen: der ist in EdgeTX kaputt
  local f = loadScript(p, "b")
  if not f then f = assert(loadScript(p)) end
  f(env)
  collectgarbage()
end
return { run = env.run }
