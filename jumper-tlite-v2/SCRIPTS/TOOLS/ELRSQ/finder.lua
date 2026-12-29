-- Teil von ELRS_Finder.lua. Signalsuche nach "ELRS Finder" von Sunil Chahal
-- (MIT-Lizenz, github.com/iamsunilchahal/edgetx-lua-scripts-bw), erweitert um
-- feste Sendeleistung, letzte GPS-Position, Aufschlag-Schaetzung und QR-Code.
local _ENV = ...

KEYS = { ["Max Power"] = "pwr", ["Dynamic"] = "dyn" }   -- mehr wird nicht gebraucht
POSFILE = "/LOGS/letzte_position.txt"

page, sound, started = 1, true, nil
nextPing, tries, asked = 0, 0, 0
-- avg, slow, best: geglaettetes Signal in dBm; beep: letzter Ton
-- orig: Leistung vor der Suche, want: gewuenschte Leistung; je { pwr, dyn }
-- pos: { lat, lon, live, when, v = km/h, h = Richtung, alt = m ueber Start oder nil,
--      t = s ohne neuen Punkt }; base: Sensorwert "Alt" beim Armen, vom Logger gemerkt
-- dirty: noch nicht auf der Karte; est: geschaetzter Aufschlag; seenAt: letzter neuer Punkt
view = 1                      -- GPS-Seite: 1 letzter Punkt, 2 Aufschlag, 3 Strecke, 4 grosse Zahlen
qrAt, savedAt = 0, 0

---------------------------------------------------------------- Dateien
function load1(path)
  local f = io.open(path, "r")
  if not f then return "" end
  local s = io.read(f, 120)
  io.close(f)
  return s or ""
end

function save1(path, s)
  local f = io.open(path, "w")
  if not f then return false end
  io.write(f, s)
  io.close(f)
  return load1(path) == s
end

---------------------------------------------------------------- Leistung
-- ELRS speichert die Leistung dauerhaft. Darum wird der alte Wert auf der Karte
-- gemerkt und beim Beenden (oder beim naechsten Start) zurueckgestellt.
function backupPath()
  local n = 0
  for i = 1, #devName do n = (n * 31 + string.byte(devName, i)) % 9973 end
  return "/SCRIPTS/TOOLS/ELRSQ/pwr" .. n .. ".txt"
end

function isSet(w) return F.pwr.val == w[1] and F.dyn.val == w[2] end

function powerStep(d)
  if not loaded then return end
  if not (F.pwr and F.dyn) then note = "Modul kann das nicht" return end
  if armed then note = "Erst disarmen!" return end
  if not orig then
    local o = { F.pwr.val, F.dyn.val }
    if not save1(backupPath(), o[1] .. "|" .. o[2]) then note = "Karte voll? Bleibt so" return end
    orig = o
  end
  -- erster Druck: nur festsetzen, danach stufenweise
  local cur = want or { F.pwr.val, F.dyn.val }
  local p = cur[2] == 0 and cur[1] + d or cur[1]
  want = { math.max(0, math.min(F.pwr.max, p)), 0 }
  tries, note = 0, ""
end

function onLoaded()
  local a, b = string.match(load1(backupPath()), "^(%d+)|(%d+)$")
  if a and F.pwr and F.dyn then
    orig = { tonumber(a), tonumber(b) }
    want, tries = orig, 0
    note = "Alte Leistung zurueck"
  end
end

function powerWork()
  if not (loaded and want) or Q[1] then return end
  if isSet(want) then
    if want == orig then
      save1(backupPath(), "")
      orig, best = nil, nil
    end
    want = nil
  elseif armed then
    if want == orig then failed = "Erst disarmen!" end
  elseif tries >= 4 then
    if want == orig then failed = "Modul antwortet nicht" else note, want = "Nicht uebernommen!", nil end
  else
    tries = tries + 1
    best = nil
    first(write("pwr", want[1]), write("dyn", want[2]), read(F.pwr.id), read(F.dyn.id))
  end
end

function powerText()
  if not loaded then return "Leistung: lade..." end
  if not (F.pwr and F.dyn) then return "Leistung: ?" end
  local w = want or { F.pwr.val, F.dyn.val }
  return "Leistung: " .. option(F.pwr, w[1]) .. "mW " .. (want and "..." or w[2] == 0 and "fest" or "dyn")
end

---------------------------------------------------------------- Signal
function signal()
  if getRSSI() == 0 then return end
  local s
  for _, n in ipairs({ "1RSS", "2RSS" }) do
    local v = getValue(n)
    if type(v) == "number" and v < 0 and (not s or v > s) then s = v end
  end
  return s
end

function seek()
  local raw = signal()
  if not raw then avg = nil return end
  if not avg then avg, slow = raw, raw end
  avg = avg + 0.2 * (raw - avg)
  slow = slow + 0.02 * (raw - slow)
  if not best or avg > best then best = avg end
  strength = math.max(0, math.min(100, (avg + 110) * 100 / 70))   -- -110..-40 dBm
  if sound and now - (beep or 0) >= math.max(10, 120 - strength) then
    playTone(math.floor(600 + strength * 6), 30, 0, 0)
    beep = now
  end
end

---------------------------------------------------------------- GPS
function stamp()
  local t = getDateTime()
  return string.format("%02d.%02d. %02d:%02d", t.day, t.mon, t.hour, t.min)
end

function storePos()
  if dirty and save1(POSFILE, string.format("%.6f,%.6f,%s,%.1f,%.1f,%s,%.1f,%s", pos.lat, pos.lon,
    pos.when, pos.v, pos.h, pos.alt and string.format("%.0f", pos.alt) or "", pos.t,
    base and string.format("%.0f", base) or "")) then dirty = false end
  savedAt = now
end

function filePos()
  local a, b, w, v, h, alt, t, z = string.match(load1(POSFILE),
    "^(%-?[%d.]+),(%-?[%d.]+),([^,]*),?([%d.]*),?([%d.]*),?(%-?[%d.]*),?([%d.]*),?(%-?[%d.]*)")
  return a and { lat = tonumber(a), lon = tonumber(b), when = w, v = tonumber(v),
    h = tonumber(h), alt = z ~= "" and tonumber(alt) or nil, t = tonumber(t), base = tonumber(z) } or {}
end

function num(name)                        -- letzter Wert, auch nach Funkabriss
  local v = getSourceValue(name)
  return type(v) == "number" and v or 0
end

-- Hoehe ueber dem Start. Je nach Betaflight meint "Alt" die Hoehe ueber dem Meer,
-- darum nur mit dem beim Armen gemerkten Wert vom selben Tag.
function height()
  if base == nil then
    local f = filePos()
    base = f.base and string.sub(f.when, 1, 6) == string.sub(stamp(), 1, 6) and f.base or false
  end
  local d = base and num("Alt") - base
  return d and d > -100 and d < 3000 and d or nil
end

function gps()
  local g = getSourceValue("GPS")          -- bleibt nach Funkabriss erhalten
  local live = getRSSI() ~= 0
  if type(g) == "table" and (g.lat ~= 0 or g.lon ~= 0) then
    if not pos or pos.lat ~= g.lat or pos.lon ~= g.lon then
      local new = { lat = g.lat, lon = g.lon, v = num("GSpd"), h = num("Hdg"), alt = height(), t = 3 }
      -- EdgeTX liest Richtungen ueber 327 Grad falsch als negative Zahl
      if new.h < 0 then new.h = new.h + 655.36 end
      if live then
        new.when = stamp()
        if seenAt then new.t = math.min(10, (now - seenAt) / 100) end
        seenAt = now
      else                                 -- Uhrzeit und Luecke hat der Logger gemerkt
        local f = filePos()
        if f.lat and math.abs(f.lat - g.lat) + math.abs(f.lon - g.lon) < 0.0001 then new = f
        else new.when = "vor Abriss" end
      end
      pos, dirty, est = new, live, nil
    end
    if live then est = nil
    elseif seenAt then                     -- Abriss, waehrend der Finder laeuft
      pos.t = math.max(pos.t, math.min(10, (now - seenAt) / 100))
      seenAt, dirty = nil, true
    end
    pos.live = live
  elseif not pos then
    pos = filePos()
  else
    pos.live = false
  end
  if dirty and (not live or now - savedAt > 3000) then storePos() end
end

function estimate()                       -- einmal je letztem Punkt, false = nicht moeglich
  if est ~= nil or not pos.lat or pos.live then return end
  local f = loadScript("/SCRIPTS/TOOLS/ELRSQ/absturz.lua", "b") or loadScript("/SCRIPTS/TOOLS/ELRSQ/absturz.lua")
  local ok, e = pcall(f, pos, GPXFILE)
  est = ok and e or false
  f = nil
  collectgarbage()
end

function makeQr()
  local p = view == 2 and est or pos
  if view == 4 or not p.lat or p.lat == qrLat and p.lon == qrLon and view == qrView then return end
  if pos.live and qrAt > 0 and now - qrAt < 500 then return end
  qrLat, qrLon, qrView, qrAt = p.lat, p.lon, view, now
  -- Fuer die Karten-App: Lat/Lon/Richtung/km pro h/m ueber Start/Zehntel s ohne GPS/Uhrzeit
  local data = view == 3 and string.format("%.5f/%.5f/%.0f/%.0f/%s/%.0f/%s", p.lat, p.lon, p.h,
    math.min(p.v, 999), p.alt and string.format("%.0f", p.alt) or "", math.min((p.t or 3) * 10, 99),
    string.gsub(string.match(pos.when, "%d+:%d+") or "", ":", ""))
  local f = loadScript("/SCRIPTS/TOOLS/ELRSQ/qr.lua", "b") or loadScript("/SCRIPTS/TOOLS/ELRSQ/qr.lua")
  -- Reicht der Speicher nicht, laeuft der Finder weiter und zeigt grosse Zahlen
  local ok, c, r = pcall(f, qrLat, qrLon, KARTE, data)
  code, qrRows = ok and c or nil, ok and r or nil
  f = nil
  collectgarbage()
end

---------------------------------------------------------------- Anzeige
function drawSignal()
  lcd.drawText(1, 1, TEST and "Probelauf" or "Drohnenfinder", INVERS)
  lcd.drawText(94, 1, sound and "Ton an" or "Ton aus", SMLSIZE)
  local hint
  if avg then
    lcd.drawText(1, 11, string.format("%d", math.floor(avg + 0.5)), DBLSIZE)
    lcd.drawText(42, 19, "dBm", 0)
    local t = avg - slow
    lcd.drawText(72, 12, t > 1.5 and "waermer" or t < -1.5 and "kaelter" or "gleich", 0)
    lcd.drawText(72, 21, string.format("Best %d", math.floor(best + 0.5)), SMLSIZE)
    lcd.drawFilledRectangle(2, 31, math.floor(strength * 1.24), 6, 0)
    if avg > -45 then hint = "Nah! Leistung runter" end
  else
    lcd.drawText(1, 15, "Kein Signal", MIDSIZE)
    hint = pos and pos.lat and "Letzte Position: SYS" or "Naeher ran, Akku leer?"
  end
  lcd.drawRectangle(1, 30, 126, 8)
  lcd.drawText(1, 40, powerText(), 0)
  lcd.drawText(1, 49, note ~= "" and note or hint or "", SMLSIZE)
  lcd.drawText(1, 57, "+-:mW ENT:Ton SYS:GPS", SMLSIZE)
end

function drawGps()
  lcd.drawText(1, 1, TEST and "TST" or "GPS", INVERS)
  if not pos.lat then
    lcd.drawText(1, 20, "Keine Position", 0)
    lcd.drawText(1, 31, "bekannt", 0)
  else
    local p = view == 2 and est or pos
    lcd.drawText(24, 1, view == 3 and "Strecke" or p == est and "Absturz?" or pos.live and "live" or "letzte", 0)
    lcd.resetBacklightTimeout()
    if view == 4 or not qrRows then              -- gut lesbar fuer die Texterkennung am Handy
      lcd.drawText(1, 13, string.format("%.5f,", p.lat), MIDSIZE)
      lcd.drawText(1, 28, string.format("%.5f", p.lon), MIDSIZE)
      lcd.drawText(1, 42, pos.when, SMLSIZE)
      if pos.v then
        lcd.drawText(65, 42, string.format("%.0fkm/h ", pos.v) .. (pos.alt and string.format("%.0fm", pos.alt) or "?m"), SMLSIZE)
      end
      if est then
        lcd.drawText(1, 49, string.format("%s: %dm, max %dm", est.dir, est.mid, est.far), SMLSIZE)
      end
      lcd.drawText(1, 57, qrRows and "SYS:Signal ENT:QR" or "SYS:Signal (kein QR)", SMLSIZE)
      return
    end
    lcd.drawText(1, 12, string.format("%.5f", p.lat), 0)
    lcd.drawText(1, 21, string.format("%.5f", p.lon), 0)
    lcd.drawText(1, 30, view == 3 and "Karte online" or code, SMLSIZE)
    if view > 1 then
      lcd.drawText(1, 37, est.dir, SMLSIZE)
      lcd.drawText(1, 44, string.format("%dm max%d", est.mid, est.far), SMLSIZE)
    else
      lcd.drawText(1, 37, pos.when, SMLSIZE)
      if pos.live then lcd.drawText(1, 44, "Sat " .. tostring(getValue("Sats")), SMLSIZE) end
    end
    lcd.drawText(1, 50, view == 1 and est and "ENT:Absturz?" or view == 2 and KARTE ~= ""
      and "ENT:Strecke" or "ENT:Zahlen", SMLSIZE)
    local x0, y0 = 74, 7
    if view == 3 then x0, y0 = 69, 3 end
    for r = 0, #qrRows do                  -- zusammenhaengende Punkte in einem Zug
      local bits, c = qrRows[r], 0
      while bits > 0 do
        local n = 0
        while bits & 1 == 1 do bits, n = bits >> 1, n + 1 end
        if n > 0 then lcd.drawFilledRectangle(x0 + 2 * c, y0 + 2 * r, 2 * n, 2, 0) end
        c = c + n
        while bits > 0 and bits & 1 == 0 do bits, c = bits >> 1, c + 1 end
      end
    end
  end
  lcd.drawText(1, 57, "SYS:Signal", SMLSIZE)
end

function drawLeaving()
  lcd.drawText(1, 1, "Drohnenfinder", INVERS)
  if failed then
    lcd.drawText(1, 14, "Leistung NICHT", 0)
    lcd.drawText(1, 24, "zurueckgestellt!", 0)
    lcd.drawText(1, 38, failed, 0)
    lcd.drawText(1, 57, "ENT:nochmal RTN:Ende", SMLSIZE)
  else
    lcd.drawText(1, 24, "Stelle Leistung", 0)
    lcd.drawText(1, 34, "zurueck...", 0)
  end
end

---------------------------------------------------------------- Ablauf
function module()
  receive()
  if loaded and not asked1 then asked1 = true note = "" onLoaded() end
  if not devName then
    if now >= nextPing and push(0x28, { 0x00, ME }) then nextPing = now + 100 end
  elseif now >= nextStatus and push(0x2D, { TX, ME, 0, 0 }) then
    nextStatus = now + 40
  elseif Q[1] then
    local step = shift()
    if not step() then first(step) end
    -- Laden abgebrochen: von vorn
    if not loaded and not Q[1] then devName, nextPing = nil, now + 200 end
  else
    powerWork()
  end
end

function run(event)
  if event == nil then return 2 end
  now = getTime()
  started = started or now
  if now - started < 30 then event = 0 end -- ENT vom Starten verschlucken
  module()
  gps()
  lcd.clear()
  if leaving then
    if not want or failed and event == EVT_VIRTUAL_EXIT then return 2 end
    if failed and event == EVT_VIRTUAL_ENTER then
      abort("")
      failed, tries, leaving = nil, 0, now
    elseif now - leaving > 1500 then
      failed = failed or "Modul antwortet nicht"
    end
    drawLeaving()
    return 0
  end
  if failed then note, failed, want = failed, nil, nil end
  if event == EVT_VIRTUAL_EXIT then
    storePos()
    if not orig then return 2 end
    leaving, want, tries = now, orig, 0
    return 0
  elseif event == EVT_VIRTUAL_NEXT_PAGE or event == EVT_VIRTUAL_MENU then
    page = 3 - page
  elseif page == 1 then
    if event == EVT_VIRTUAL_INC then powerStep(1)
    elseif event == EVT_VIRTUAL_DEC then powerStep(-1)
    elseif event == EVT_VIRTUAL_ENTER then sound = not sound end
  elseif event == EVT_VIRTUAL_ENTER then
    view = view % 4 + 1
    if view == 2 and not est or view == 3 and KARTE == "" then view = 4 end
  end
  seek()
  if (view == 2 or view == 3) and not est then view = 1 end
  if page == 1 then drawSignal() else estimate() makeQr() drawGps() end
  return 0
end
