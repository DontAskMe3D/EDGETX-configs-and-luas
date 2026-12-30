-- Teil von ELRS_Presets.lua (wird von dort geladen). Alles ohne "local" am
-- Zeilenanfang liegt in einer gemeinsamen Tabelle beider Teile.
local _ENV = ...

TX, ME, FC = 0xEE, 0xEA, 0xC8

-- Name im ELRS-Menue -> Schluessel (3.x nennt das VTX-Band "Band")
KEYS = {
  ["RF Band"] = "rf", ["Packet Rate"] = "rate", ["Telem Ratio"] = "tlm",
  ["Antenna Mode"] = "ant", ["Switch Mode"] = "sw", ["Max Power"] = "pwr",
  ["Dynamic"] = "dyn", ["Band/Enable"] = "vb", ["Band"] = "vb",
  ["Channel"] = "vc", ["Pwr Lvl"] = "vp", ["Send VTx"] = "send",
}
ROWS = {
  { "rf", "Funkband" }, { "rate", "Rate" }, { "tlm", "Telemetrie" },
  { "ant", "Antenne" }, { "sw", "Schalter" }, { "pwr", "Leistung" },
  { "dyn", "Dynamisch" },
}

F = {}                        -- gelesene Einstellungen
Q = {}                        -- Warteschlange; Schritt liefert true = fertig
now = 0
-- devName, count: Modulname, Zahl der Menuepunkte
connected, armed, flags, linkSeen = false, false, nil, 0
nextStatus = 0
-- rd, msp: laufende Lese-/Betaflight-Anfrage
mspSeq = 0
note = "Suche Modul..."
sel, top = 1, 1
-- edit, editKey, newBand: laufende Handeingabe
-- V, vText, lostAt: VTX-Daten der Drohne, Statustext
-- P: Profile der Drohne (rate/tune ab 0, rates/tunes = Anzahl, rn/tn = Namen)
bgStep, nextBg = nil, 0
halt = false                  -- Eingaben gesperrt bis zur Quittung
loaded = false

function push(cmd, data)
  return crossfireTelemetryPush(cmd, data) == true
end

-- EdgeTX hat auf Schwarz-Weiss-Funken keine table-Bibliothek
function first(...)           -- Schritte vorn einreihen
  local new = { ... }
  local n = #new
  for i = #Q, 1, -1 do Q[i + n] = Q[i] end
  for i = 1, n do Q[i] = new[i] end
end

function shift()              -- vordersten Schritt entnehmen
  local step, n = Q[1], #Q
  for i = 1, n do Q[i] = Q[i + 1] end
  return step
end

function abort(text)
  Q, rd, msp, note = {}, nil, nil, text
end

---------------------------------------------------------------- Optionslisten
function option(field, idx)
  local s, i = field.opts, 0
  for o in string.gmatch(s .. ";", "([^;]*);") do
    if i == idx then return o end
    i = i + 1
  end
  return ""
end

function short(s)             -- "500Hz(-105dBm)" -> "500Hz"
  local p = string.find(s, "(", 1, true)
  return p and string.sub(s, 1, p - 1) or s
end

function findOption(field, name)
  for i = 0, field.max do
    if short(option(field, i)) == name then return i end
  end
end

-- Leistung: "100" oder in EU-Firmware "25/100" (900 MHz / 2.4 GHz)
function powerIndex(mw)
  local best, bestMw
  for i = 0, F.pwr.max do
    local v = tonumber(string.match(option(F.pwr, i), "(%d+)%s*$"))
    if v and v <= mw and (not bestMw or v > bestMw) then best, bestMw = i, v end
  end
  return best or 0
end

---------------------------------------------------------------- Schritte
function wait(ticks)
  local t
  return function()
    t = t or now + ticks
    return now >= t
  end
end

function call(fn)
  return function() fn() return true end
end

function read(id)
  local mine
  return function()
    if not mine then
      mine = { id = id, chunk = 0, bytes = {}, tries = 0, t = 0 }
      rd = mine
    end
    if mine.done then rd = nil return true end
    if now >= mine.t then
      if mine.tries >= 15 then abort("Modul antwortet nicht") return true end
      if push(0x2C, { TX, ME, id, mine.chunk }) then
        mine.tries, mine.t = mine.tries + 1, now + 50
      end
    end
  end
end

function reread(...)
  for _, k in ipairs({ ... }) do
    if F[k] then first(read(F[k].id)) end
  end
end

function write(key, val)
  return function()
    local f = F[key]
    if not f then return true end
    if push(0x2D, { TX, ME, f.id, val }) then
      first(wait(30))
      return true
    end
  end
end

-- Wartet auf eine stabile Verbindung, cb(true/false)
function link(timeout, cb)
  local t
  return function()
    if not t then t = now linkSeen = 0 end
    if now - t < 300 then linkSeen = 0 return end
    if linkSeen >= 3 then cb(true) return true end
    if now - t > timeout then cb(false) return true end
  end
end

---------------------------------------------------------------- Betaflight (MSP)
-- Schickt eine Anfrage, cb(Antwort) oder cb(nil). Betaflight meldet Ablehnung
-- ueber Funk nicht als Fehler, sondern als 1 Byte Antwort: Laenge pruefen!
-- Befehle ueber 255 gibt es nur im neueren Format MSPv2.
function ask(typ, cmd, args, cb)
  local mine = { cmd = cmd, arg = typ == 0x7A and args[1], tries = 0, t = 0, isRead = typ == 0x7A }
  local at                    -- naechstes Byte einer langen Nachricht, nil = alles gesendet
  return function()
    msp = mine
    if mine.reply or typ == 0x7C and armed or not at and now >= mine.t and mine.tries >= 7 then
      msp = nil
      cb(mine.reply)
      return true
    end
    if at or now >= mine.t then
      local h, crc = { #args, cmd }, bit32.bxor(#args, cmd)
      if cmd > 255 then h = { 0, cmd % 256, bit32.rshift(cmd, 8), #args, 0 } end
      local n = #h + #args + (cmd < 256 and 1 or 0)
      for i = 1, #args do crc = bit32.bxor(crc, args[i]) end
      -- hoechstens 40 Byte je Funknachricht, das erste Stueck traegt die Startmarke 0x10
      at = at or 1
      local d = { FC, ME, (cmd > 255 and 0x40 or 0x20) + (at == 1 and 0x10 or 0) + mspSeq }
      for i = at, math.min(n, at + 39) do d[#d + 1] = h[i] or args[i - #h] or crc end
      if push(typ, d) then
        mspSeq, at = (mspSeq + 1) % 16, at + 40
        if at > n then
          at, mine.tries = nil, mine.tries + 1
          mine.t = now + (cmd == 250 and 300 or 150 + 3 * n)
        end
      end
    end
  end
end

function u16(r, i) return (r[i] or 0) + 256 * (r[i + 1] or 0) end

function vtxRead(cb)          -- MSP_VTX_CONFIG
  return ask(0x7A, 88, {}, function(c)
    if not c then return cb(false) end
    V = V or { pl = {}, bl = {}, fq = {} }
    V.band, V.ch, V.pow, V.pit = c[2] or 0, c[3] or 0, c[4] or 0, c[5] or 0
    V.freq = u16(c, 6)
    V.bands, V.chans, V.levels = c[13] or 0, c[14] or 0, c[15] or 0
    -- kein Sender (255) oder einer, der nie nach Werten fragt (5 = MSP, nicht bereit):
    -- so ist es bei DJI. Eine alte Tabelle in Betaflight gilt dann nicht.
    if c[1] == 255 or c[1] == 5 and c[8] == 0 then V.levels = 0 end
    cb(true)
  end)
end

function readPower(i, cb)     -- MSP_VTXTABLE_POWERLEVEL
  return ask(0x7A, 138, { i }, function(r)
    if not (r and V) then return cb(false) end
    local s = ""
    for k = 5, 4 + (r[4] or 0) do
      if (r[k] or 0) > 32 then s = s .. string.char(r[k]) end
    end
    V.pl[i] = s
    cb(true)
  end)
end

function readBand(i, cb)      -- MSP_VTXTABLE_BAND
  return ask(0x7A, 137, { i }, function(r)
    if not (r and V) then return cb(false) end
    local n, fq = 3 + (r[2] or 0), {}
    V.bl[i] = (r[n] or 0) > 32 and string.char(r[n]) or tostring(i)
    for k = 1, r[n + 2] or 0 do fq[k] = u16(r, n + 1 + 2 * k) end
    V.fq[i] = fq
    cb(true)
  end)
end

-- Aendert nur die genannten Werte, liest zur Kontrolle zurueck und speichert.
-- done(nil) = bestaetigt, sonst done(Fehlertext). save: auch ohne Aenderung speichern
function vtxSet(want, done)
  local tries, wrote = 0, false
  local function round()
    first(vtxRead(function(ok)
      if not ok then return done("FC stumm") end
      local b, c = want.band or V.band, want.ch or V.ch
      local p, pit = want.pow or V.pow, want.pit or V.pit
      if b == V.band and c == V.ch and p == V.pow and pit == V.pit then
        if not want.save and not wrote or want.pit then return done() end
        return first(ask(0x7C, 250, {}, function(r) -- MSP_EEPROM_WRITE
          done(not (r and #r == 0) and "ungespeichert" or nil)
        end))
      end
      tries = tries + 1
      if tries > 3 then return done("abgelehnt") end
      -- Band 0 = freie Frequenz, die dann unveraendert mitgeschickt wird
      local f = b == 0 and V.freq or (b - 1) * 8 + c - 1
      if b == 0 and f < 64 then return done("Kanal unklar") end
      wrote = true
      first(ask(0x7C, 89, { f % 256, bit32.rshift(f, 8), p, pit }, function() end),
        wait(want.pit and 100 or 20), call(round))
    end))
  end
  round()
end

-- Rate- und Tune-Profil (MSP_STATUS_EX)
function profRead(cb)
  return ask(0x7A, 150, {}, function(c)
    if not (c and c[15]) then return cb(false) end
    P = P or {}
    if P.rate ~= c[15] then P.rn = nil end
    if P.tune ~= c[11] then P.tn = nil end
    P.tune, P.tunes, P.rate = c[11], c[14], c[15]
    P.rates = c[25 + (c[16] or 0)] or 4    -- Anzahl erst ab Betaflight 2025.12
    cb(true)
  end)
end

-- Name des aktiven Profils (MSP2_GET_TEXT): typ 4 = Rates, 3 = Tune
function nameRead(typ, key, cb)
  return ask(0x7A, 0x3006, { typ }, function(r)
    local s = ""
    for i = 3, 2 + (r and r[2] or 0) do
      if (r[i] or 0) > 32 then s = s .. string.char(r[i]) end
    end
    if P then P[key] = s end               -- "" = kein Name oder zu alte Firmware
    cb(true)
  end)
end

-- Wechselt das Profil, liest zur Kontrolle zurueck und speichert
function profSet(key, v, done)
  local tries = 0
  local function round()
    first(profRead(function(ok)
      if not ok then return done("FC stumm") end
      if P[key] == v then
        if tries == 0 then return done() end
        return first(ask(0x7C, 250, {}, function(r)
          done(not (r and #r == 0) and "ungespeichert" or nil)
        end))
      end
      tries = tries + 1
      if tries > 3 then return done("abgelehnt") end
      first(ask(0x7C, 210, { key == "rate" and 128 + v or v }, function() end), wait(20), call(round))
    end))
  end
  round()
end

-- Laedt nebenbei, was die VTX-Zeilen brauchen. Eingaben haben immer Vorrang.
function background()
  if not connected or linkSeen < 3 or now < nextBg then return end
  local function cb(ok)
    vText = not ok and "Betaflight stumm" or nil
    if not ok then nextBg = now + 1000 end
  end
  local step
  if not V then
    step = vtxRead(cb)
  elseif not P then
    step = profRead(function(ok) P = ok and P or {} end)
  elseif P.rate and not P.rn then
    step = nameRead(4, "rn", cb)
  elseif P.rate and not P.tn then
    step = nameRead(3, "tn", cb)
  elseif V.levels > 0 then
    if V.band > 0 and not V.bl[V.band] then step = readBand(V.band, cb) end
    for i = 1, V.levels do
      if not step and not V.pl[i] then step = readPower(i, cb) end
    end
    for i = 1, V.bands do
      if not step and not V.bl[i] then step = readBand(i, cb) end
    end
  end
  if step then bgStep, Q[1] = step, step end
end

-- Die Goggles erreicht nur das ELRS-Backpack. ELRS schickt den Kanal dabei auch an
-- die Drohne und spaeter an JEDE neu verbundene. Darum: danach wieder abschalten
-- und den Kanal der Drohne kontrollieren.
function goggles()
  local b, c, pow = V.band, V.ch, V.pow
  local i = V.bl[b] and findOption(F.vb, V.bl[b])
  if not i or i == 0 or c < 1 or c > 8 then note = "Band kennt ELRS nicht" return end
  local was = F.vb.val > 0 and i or 0
  local power = F.vp and F.vp.val
  note = "Sende an Goggles..."
  local function off(n)
    first(write("vb", was), read(F.vb.id), call(function()
      if F.vb.val ~= was then
        if n < 3 then return off(n + 1) end
        note = "ELRS-VTX noch an!"
        return
      end
      vtxSet({ band = b, ch = c, pow = pow }, function(err)
        note = err and "Drohne: " .. err or "An Goggles gesendet"
      end)
    end))
  end
  first(write("vp", 0), write("vc", c), write("vb", i), write("send", 1), wait(350),
    write("vp", power), call(function() off(1) end))
end

---------------------------------------------------------------- Empfang
function parse(id, b)
  local name, i = "", 3
  while b[i] and b[i] ~= 0 do name = name .. string.char(b[i]) i = i + 1 end
  local key, typ = KEYS[name], (b[2] or 0) % 128
  i = i + 1
  if not key or typ ~= 9 and typ ~= 0 and typ ~= 13 then return end
  local f = { id = id, typ = typ, hidden = (b[2] or 0) >= 128 }
  if typ == 9 then
    local s, part = "", ""
    while b[i] and b[i] ~= 0 do
      local c = b[i]
      part = part .. (c == 192 and "+" or c == 193 and "-" or string.char(c))
      if #part >= 32 then s, part = s .. part, "" end
      i = i + 1
    end
    f.opts, f.val, f.min = s .. part, b[i + 1] or 0, 0
    local _, n = string.gsub(f.opts, ";", "")
    f.max = n
  elseif typ == 0 then
    f.val, f.min, f.max = b[i] or 0, b[i + 1] or 0, b[i + 2] or 0
  end
  F[key] = f
end

function onField(d)
  if not rd or rd.done or d[2] ~= TX or d[3] ~= rd.id then return end
  local remain = d[4]
  if rd.chunk > 0 and remain ~= rd.expect then return end
  for i = 5, #d do rd.bytes[#rd.bytes + 1] = d[i] end
  if rd.chunk == 0 and remain > 0 then
    -- uninteressante Punkte nicht zu Ende laden
    local name, i = "", 3
    while rd.bytes[i] and rd.bytes[i] ~= 0 do name = name .. string.char(rd.bytes[i]) i = i + 1 end
    if not KEYS[name] then rd.done = true return end
  end
  if remain > 0 then
    rd.chunk, rd.expect, rd.t, rd.tries = rd.chunk + 1, remain - 1, 0, 0
  else
    parse(rd.id, rd.bytes)
    rd.done = true
  end
end

-- Antwort von Betaflight; lange kommen in mehreren Stuecken mit fortlaufender Nummer
function onMsp(d)
  local from, seq = 4, d[3] % 16
  if bit32.btest(d[3], 0x10) then
    local v2 = bit32.btest(d[3], 0x40)
    msp.got = msp.cmd == (d[5] or 0) + (v2 and 256 * (d[6] or 0) or 0) and {} or nil
    msp.len = v2 and d[7] or d[4]
    from = v2 and 9 or 6
  elseif seq ~= msp.seq then
    msp.got = nil
  end
  local r = msp.got
  if not r then return end
  msp.seq = (seq + 1) % 16
  for i = from, #d do
    if #r < msp.len then r[#r + 1] = d[i] end
  end
  if #r < msp.len then return end
  -- Lesen: mehr als 1 Byte (sonst abgelehnt) und zur gefragten Stufe passend
  if not msp.isRead or #r > 1 and (not msp.arg or r[1] == msp.arg) then msp.reply = r end
end

function receive()
  local cmd, d = crossfireTelemetryPop()
  while cmd do
    if cmd == 0x2B then
      onField(d)
    elseif cmd == 0x2E and d[2] == TX then
      flags = d[6] or 0
      connected = bit32.btest(flags, 1)
      armed = bit32.btest(flags, 8)
      linkSeen = connected and linkSeen + 1 or 0
      -- laenger getrennt: koennte eine andere Drohne sein, alles neu lesen
      lostAt = not connected and (lostAt or now) or nil
      if lostAt and now - lostAt > 300 then V, P, vText, nextBg = nil, nil, nil, 0 end
      if flags >= 32 then push(0x2D, { TX, ME, 0x2E, 0 }) end
    elseif cmd == 0x29 and d[2] == TX and not devName then
      local i, s = 3, ""
      while d[i] and d[i] ~= 0 do s = s .. string.char(d[i]) i = i + 1 end
      devName, count = s, d[i + 13] or 0
      note = "Lade..."
      for id = 1, count do Q[#Q + 1] = read(id) end
      Q[#Q + 1] = call(function() loaded, note = true, "ENT: waehlen" end)
    elseif cmd == 0x7B and msp and d[1] == ME and d[2] == FC then
      onMsp(d)
    end
    cmd, d = crossfireTelemetryPop()
  end
end
