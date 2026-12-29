-- TNS| Finder Probelauf|TNE
-- Der echte Finder mit erfundenen Flugdaten: 15 s Flug, dann reisst der Funk ab.
-- Zum Ausprobieren von QR-Code und App, ohne Drohne. Sendet nichts ans Modul und
-- laesst die echte letzte Position und suche.gpx in Ruhe.

-- Startpunkt des erfundenen Flugs: Tempelhofer Feld, Berlin
local LAT, LON = 52.47350, 13.39500
local KARTE = "HTTPS://DONTASKME3D.GITHUB.IO/"
local FLUG = 1500                          -- Hundertstelsekunden bis zum Abriss

local t0
-- der letzte GPS-Punkt kommt 1 s vor dem Abriss an, wie bei schwachem Funk
local function sek() return math.min(getTime() - (t0 or getTime()), FLUG - 100) / 100 end
local function lebt() return t0 and getTime() - t0 < FLUG end

local env = setmetatable({
  KARTE = KARTE, TEST = true, GPXFILE = "/LOGS/test_suche.gpx",
  crossfireTelemetryPush = function() return false end,
  crossfireTelemetryPop = function() end,
  getRSSI = function() return lebt() and 80 or 0 end,
  getValue = function(n)
    if n == "Sats" then return 14 end
    return lebt() and math.floor(-55 - 3 * sek()) or 0
  end,
  getSourceValue = function(n)
    if n == "GSpd" then return 72 end
    if n == "Hdg" then return 60 end
    if n == "Alt" then return 45 end
    if n ~= "GPS" then return end
    local d = 20 * math.floor(sek() * 5) / 5     -- 20 m/s, fuenf Punkte je Sekunde
    return { lat = LAT + d * 0.5 / 111320, lon = LON + d * 0.866 / 67800 }
  end,
}, { __index = _ENV })

local PARTS = { "/SCRIPTS/TOOLS/ELRSQ/pkern.lua", "/SCRIPTS/TOOLS/ELRSQ/finder.lua" }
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
env.POSFILE = "/LOGS/test_position.txt"
env.base = 0                               -- Hoehe zaehlt ab Start
env.powerStep = function() env.note = "Nur Probelauf" end
env.powerText = function() return "Leistung: Probelauf" end

return { run = function(event)
  t0 = t0 or getTime()
  return env.run(event)
end }
