-- Teil von ELRS_Finder.lua. Schaetzt aus Tempo, Flugrichtung und Hoehe des letzten
-- GPS-Punkts, wo die Drohne aufgeschlagen ist. Aufruf: f(pos) -> { lat, lon, mid, far, dir }
-- mid/far = wahrscheinliche/groesste Entfernung in m. nil = kein Tempo, also keine Schaetzung.
-- Dieselbe Rechnung steht in der Karten-App (app.js, estimate). Hoehe unbekannt: 20 m.
local p, file = ...
if not (p.v and p.h and p.v >= 8) then return end
local v, h, t = p.v / 3.6, math.max(p.alt or 20, 0) + 2, p.t or 3

-- Fall ohne Antrieb mit Luftwiderstand, Endgeschwindigkeit rund 20 m/s
local x, vx, vz, z = 0, v, 0, h
for i = 1, 600 do
  local k = 9.81 * math.sqrt(vx * vx + vz * vz) / 400
  vx, vz = vx - k * vx * 0.1, vz + (9.81 - k * vz) * 0.1
  x, z = x + vx * 0.1, z - vz * 0.1
  if z <= 0 then break end
end
-- t = Sekunden ohne neuen Punkt. Irgendwo darin fiel der Strom aus: im Mittel bei t/2.
local mid = v * t / 2 + x
local far = v * t + v * math.sqrt(2 * h / 9.81)

local a = math.rad(p.h)
local function point(d)
  return p.lat + d * math.cos(a) / 111320,
    p.lon + d * math.sin(a) / (111320 * math.max(0.01, math.cos(math.rad(p.lat))))
end
local names = { "N", "NO", "O", "SO", "S", "SW", "W", "NW" }
local e = { mid = math.floor(mid + 0.5), far = math.floor(far + 0.5),
  dir = string.format("%.0f ", p.h) .. names[math.floor(p.h / 45 + 0.5) % 8 + 1] }
e.lat, e.lon = point(mid)

-- Suchpfad fuer Karten-Apps
local f = io.open(file or "/LOGS/suche.gpx", "w")
if f then
  local lat2, lon2 = point(far)
  local function pt(tag, la, lo, name, desc)
    io.write(f, string.format('<%s lat="%.6f" lon="%.6f">', tag, la, lo),
      name and "<name>" .. name .. "</name>" or "",
      desc and "<desc>" .. desc .. "</desc>" or "", "</" .. tag .. ">\n")
  end
  io.write(f, '<?xml version="1.0" encoding="UTF-8"?>\n<gpx version="1.1" creator="Drohnenfinder" xmlns="http://www.topografix.com/GPX/1/1">\n')
  pt("wpt", p.lat, p.lon, "Letzter GPS-Punkt", string.format("Richtung %.0f Grad, %.0f km/h, Hoehe %s m, %.1f s ohne GPS, %s",
    p.h, p.v, p.alt and string.format("%.0f", p.alt) or "?", t, p.when or ""))
  pt("wpt", e.lat, e.lon, "Vermuteter Aufschlag")
  io.write(f, "<trk><name>Suchpfad</name><trkseg>\n")
  pt("trkpt", p.lat, p.lon)
  pt("trkpt", e.lat, e.lon)
  pt("trkpt", lat2, lon2)
  io.write(f, "</trkseg></trk>\n</gpx>\n")
  io.close(f)
end
return e
