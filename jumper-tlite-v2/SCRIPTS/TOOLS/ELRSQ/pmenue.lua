-- Teil von ELRS_Presets.lua (wird von dort geladen). Alles ohne "local" am
-- Zeilenanfang liegt in einer gemeinsamen Tabelle beider Teile.
local _ENV = ...

---------------------------------------------------------------- Preset
function band()               -- 0 = 900, 1 = 2.4, 2 = X-Band
  if F.rf then return F.rf.val end
  return findOption(F.rate, "500Hz") and 1 or 0
end

function vtxPreset(p, done)
  if not connected then return done("VTX: ohne Empf.") end
  local function set(level, label)
    vtxSet({ pow = level }, function(err)
      done("VTX" .. (err and ": " .. err or " " .. label))
    end)
  end
  local function look(i)            -- erst alle Stufen kennen, dann waehlen
    if not V then return done("VTX: FC stumm") end
    if i <= V.levels then
      if V.pl[i] then return look(i + 1) end
      return first(readPower(i, function(ok)
        if ok then look(i + 1) else done("VTX: FC stumm") end
      end))
    end
    -- "max" = staerkste Stufe nach Namen, nicht die letzte: bei HDZero ist das "0" (aus)
    -- sonst: passende Stufe oder die kleinste darueber
    local best, bestMw
    for k = 1, V.levels do
      local n, w = string.match(V.pl[k], "^(%d+)(W?)")
      local mw = n and tonumber(n) * (w == "W" and 1000 or 1)
      if p.vtx == "max" then
        if string.match(V.pl[k], "^[Mm][Aa][Xx]") then mw = 99999 end
        if mw and mw > (bestMw or 0) then best, bestMw = k, mw end
      elseif mw and mw >= p.vtx and (not bestMw or mw < bestMw) then
        best, bestMw = k, mw
      end
    end
    if not best then return done("VTX: keine Stufe") end
    set(best, bestMw == 99999 and "max" or bestMw .. "mW")
  end
  first(vtxRead(function(ok)
    if not ok then return done("VTX: FC stumm") end
    if V.levels == 0 then return done("VTX bleibt (DJI?)") end
    look(1)
  end))
end

function candidates(p, dual)
  local c, cur = {}, band()
  local function add(b, names)
    for _, n in ipairs(names or {}) do c[#c + 1] = { b, n } end
  end
  if p.xband and dual and F.rf and F.rf.max >= 2 then add(2, { p.xband }) end
  if cur == 0 then
    -- 900 MHz bleibt 900 MHz; nur Gemini-Empfaenger duerfen auf 2.4 GHz wechseln
    if dual and F.rf then add(1, p.g24) end
    add(0, p.r900)
  else
    if dual then add(1, p.g24) end
    add(1, p.r24)
    if cur == 2 and p.xband then add(0, p.r900) end
  end
  return c
end

-- cb(status, changed): status "ok", "fehlt" (Rate gibt es im Band nicht), "nein"
function goRate(b, name, idx, cb)
  local changed, had = false, connected
  local function setRate()
    local i = idx or findOption(F.rate, name)
    if not i then return cb("fehlt", changed) end
    if F.rate.val == i then return cb("ok", changed) end
    first(write("rate", i), read(F.rate.id), call(function()
      cb(F.rate.val == i and "ok" or "nein", true)
    end))
  end
  if not F.rf or F.rf.val == b then return setRate() end
  changed = true
  first(write("rf", b), wait(30), read(F.rf.id), read(F.rate.id), call(function()
    -- Das Modul nimmt zuerst die schnellste Rate im neuen Band. Der Empfaenger
    -- muss dort ankommen, bevor die naechste Rate folgt.
    if had and F.rate.val ~= (idx or findOption(F.rate, name)) then
      first(link(900, setRate))
    else
      setRate()
    end
  end))
end

function ratePreset(p, dual, done)
  local list = candidates(p, dual)
  local wasLinked = connected
  local oldBand, oldRate = band(), F.rate.val
  local moved = false               -- weicht das Modul gerade von der alten Rate ab?
  local try
  local function back(n)
    goRate(oldBand, nil, oldRate, function()
      moved = false
      if not wasLinked then return try(n) end
      first(link(1200, function(up)
        if up then try(n) else abort("Empfaenger neu starten!") end
      end))
    end)
  end
  try = function(n)
    local c = list[n]
    if not c then
      if moved then return back(n) end
      return done(nil)
    end
    if moved and band() ~= c[1] and band() ~= oldBand then return back(n) end
    note = p.name .. ": teste " .. c[2]
    goRate(c[1], c[2], nil, function(status, changed)
      moved = moved or changed
      if status == "fehlt" then return try(n + 1) end
      if status == "ok" and not (moved and wasLinked) then return done(c[2]) end
      if not wasLinked then return back(n + 1) end
      first(link(900, function(up)
        if up and status == "ok" then done(c[2]) else back(n + 1) end
      end))
    end)
  end
  try(1)
end

function startPreset(p)
  if armed then note = "Erst disarmen!" return end
  if not (F.rate and F.pwr) then note = "Modul ohne Rate/Leistung" return end
  note = p.name .. "..."
  local wasLinked = connected
  Q = {
    write("dyn", 0),
    write("pwr", powerIndex(p.mw)),
  }
  -- Gemini anfordern. Kann der Empfaenger es nicht, stellt das Modul von selbst
  -- auf "Switch" zurueck; daran ist der Empfaengertyp erkennbar.
  if F.ant then
    Q[#Q + 1] = write("ant", 0)
    if wasLinked and (p.g24 or p.xband) and band() ~= 2 then
      Q[#Q + 1] = call(function() note = "Pruefe Empfaenger..." end)
      Q[#Q + 1] = wait(400)
    end
    Q[#Q + 1] = read(F.ant.id)
  end
  Q[#Q + 1] = call(function()
    local dual = F.ant and (band() == 2 or wasLinked and connected and F.ant.val == 0)
    -- Ohne Empfaenger auf X-Band: nur Long Range darf Gemini voraussetzen
    if not wasLinked and not p.xband then dual = false end
    ratePreset(p, dual, function(rate)
      local gem = dual and " Gem" or ""
      vtxPreset(p, function(v)
        first(call(function() reread("rf", "rate", "ant", "sw", "pwr", "dyn") end),
          call(function()
            local r = rate and (rate .. (F.ant and F.ant.val == 0 and gem or "")) or "Rate bleibt"
            note = F.vb and F.vb.val > 0 and "Achtung: ELRS-VTX an!" or r .. ", " .. v
          end))
      end)
    end)
  end)
end

---------------------------------------------------------------- Menue
-- menu.id: "top", "bf", "group" (g), "info" (p), "funk", "video"; menu.title = Kopfzeile
-- stack: Weg zurueck, mit Auswahl und oberster Zeile
menu, stack = { id = "top" }, {}
BFPART = "/SCRIPTS/TOOLS/ELRSQ/pbf.lua"

function open(m)
  if m.id == "bf" and not GROUPS then part(BFPART) end
  stack[#stack + 1] = { menu, sel, top }
  menu, sel, top, note = m, 1, 1, m.id == "info" and "ENT: laden  RTN: zurueck" or ""
end

function back()
  local old = stack[#stack]
  stack[#stack] = nil
  menu, sel, top = old[1], old[2], old[3]
  note = "ENT: waehlen"
  if menu.id == "top" then      -- Betaflight-Teil wieder aus dem Speicher werfen
    GROUPS, bfLoad = nil, nil
    collectgarbage()
  end
end

function rows()
  local r, id = {}, menu.id
  local function add(x) r[#r + 1] = x end
  local function sub(m) add({ open = m, label = m.title }) end
  if id == "top" then
    for _, p in ipairs(PRESETS) do add({ preset = p, label = p.name }) end
    sub({ id = "bf", title = "Betaflight" })
    sub({ id = "funk", title = "Funkmodul" })
    sub({ id = "video", title = "Video" })
  elseif id == "bf" then
    add({ key = "qr", label = "Rates" })
    add({ key = "qt", label = "Tune" })
    for _, g in ipairs(GROUPS) do sub({ id = "group", g = g, title = g[1] }) end
  elseif id == "group" then
    for _, p in ipairs(menu.g[2]) do sub({ id = "info", p = p, title = p[1] }) end
  elseif id == "funk" then
    for _, x in ipairs(ROWS) do
      if F[x[1]] and not F[x[1]].hidden then add({ key = x[1], label = x[2] }) end
    end
  elseif id == "video" then
    if V and V.levels > 0 then
      add({ key = "qb", label = "VTX Band" })
      add({ key = "qc", label = "VTX Kanal" })
      add({ key = "qp", label = "VTX Leist." })
      add({ key = "qs", label = "VTX Pit" })
      if F.vb and F.vc and F.send then add({ cmd = "gog", label = "[An Goggles]" }) end
    else
      add({ cmd = "load", label = "VTX: " .. (V and "nicht steuerbar"
        or not connected and "keine Drohne" or vText or "lade...") })
    end
    if F.vb and F.vb.val > 0 then add({ cmd = "off", label = "[ELRS-VTX aus]" }) end
  end
  return r
end

function ready(key)               -- ist der Wert schon aus der Drohne gelesen?
  if key == "qr" or key == "qt" then return P and P.rate and true end
  if string.sub(key, 1, 1) == "q" then return V and V.levels > 0 end
  return F[key] and true
end

function value(key)
  if key == "qb" then return V.band elseif key == "qc" then return V.ch
  elseif key == "qp" then return V.pow elseif key == "qs" then return V.pit
  elseif key == "qr" then return P.rate + 1 elseif key == "qt" then return P.tune + 1 end
  return F[key].val
end

function valueText(key, val)
  if key == "qb" then return val == 0 and "frei" or V.bl[val] or tostring(val) end
  if key == "qc" then
    local b = newBand or V.band
    local mhz = b == 0 and V.freq or V.fq[b] and V.fq[b][val]
    return (b == 0 and "" or val .. " ") .. (mhz or "")
  end
  if key == "qp" then return V.pl[val] or "Stufe " .. val end
  if key == "qs" then return val > 0 and "An" or "Aus" end
  if key == "qr" then
    -- Betaflight nennt nur den Namen des aktiven Profils, der Rest ist abgeleitet
    local n = val == P.rate + 1 and P.rn or P.rn == RATES[P.rate + 1] and RATES[val] or ""
    return val .. " " .. n
  end
  if key == "qt" then return val .. " " .. (val == P.tune + 1 and P.tn or "") end
  local f = F[key]
  if f.typ == 9 then return short(option(f, val)) end
  return f.typ == 0 and tostring(val) or ""
end

function draw(list)
  lcd.clear()
  lcd.drawText(1, 0, menu.title or devName or "Presets", INVERS)
  if armed then
    lcd.drawText(98, 0, "ARMED", 0)
  elseif connected then
    lcd.drawText(98, 0, "LINK", 0)
  end
  if menu.id == "info" then
    for i, t in ipairs(menu.p[2]) do lcd.drawText(1, 1 + i * 10, t, 0) end
  elseif loaded then
    for n = 0, 4 do
      local r = list[top + n]
      if r then
        local y, on = 10 + n * 9, (top + n == sel) and INVERS or 0
        lcd.drawText(1, y, r.label, edit and 0 or on)
        if r.open then lcd.drawText(121, y, ">", 0) end
        if r.key then
          local e = edit and top + n == sel
          local v = e and edit or r.key == "qb" and newBand or ready(r.key) and value(r.key)
          lcd.drawText(66, y, v and valueText(r.key, v) or "-", e and INVERS + BLINK or 0)
        end
      end
    end
  end
  local text = note
  if not devName and crossfireTelemetryPush() == nil then text = "Kein ELRS-Modul an!" end
  lcd.drawText(1, 57, text, SMLSIZE)
end

---------------------------------------------------------------- Bedienung
function stopEdit() edit, editKey, newBand = nil, nil, nil end

function change(r, step)
  local v, k = edit, r.key
  if string.sub(k, 1, 1) == "q" then
    local min = k == "qs" and 0 or 1
    local max = k == "qb" and V.bands or k == "qc" and V.chans or k == "qp" and V.levels
      or k == "qr" and P.rates or k == "qt" and P.tunes or 1
    local fq = k == "qc" and V.fq[newBand or V.band]
    repeat
      v = v + step
      if v < min or v > max then return end
    until not fq or fq[v] ~= 0      -- in der Tabelle gesperrte Kanaele auslassen
  else
    local f = F[k]
    repeat
      v = v + step
      if v < f.min or v > f.max then return end
    until f.typ == 0 or option(f, v) ~= ""
  end
  edit = v
end

function save(r)
  local k, v, b = r.key, edit, newBand
  if k == "qb" and v > 0 then       -- Band und Kanal zusammen senden, nicht einzeln
    local fq, c = V.fq[v], V.ch > 0 and V.ch or 1
    if fq and fq[c] == 0 then       -- Kanal gesperrt: ersten erlaubten nehmen
      c = nil
      for i = 1, V.chans do
        if not c and (fq[i] or 0) > 0 then c = i end
      end
      if not c then note = "Band ist gesperrt" return end
    end
    newBand, edit, editKey, sel = v, c, "qc", sel + 1
    note = "Kanal waehlen + ENT"
    return
  end
  stopEdit()
  if v == value(k) and (not b or b == V.band) then note = "Unveraendert" return end
  if armed then note = "Erst disarmen!" return end
  note = "Speichere..."
  if k == "qr" or k == "qt" then
    local key, typ, nk = "rate", 4, "rn"
    if k == "qt" then key, typ, nk = "tune", 3, "tn" end
    return profSet(key, v - 1, function(err)
      if err then note = "Drohne: " .. err return end
      first(nameRead(typ, nk, function() note = "Aktiv: " .. valueText(k, v) end))
    end)
  end
  if string.sub(k, 1, 1) == "q" then
    return vtxSet({ band = b, ch = k == "qc" and v or nil, pow = k == "qp" and v or nil,
      pit = k == "qs" and v or nil }, function(err)
      note = err and "Drohne: " .. err or F.vb and F.vb.val > 0 and "Achtung: ELRS-VTX an!"
        or "Drohne bestaetigt"
    end)
  end
  first(write(k, v), wait(30), call(function() reread("rf", "rate", "ant", "sw", k) end),
    call(function() note = F[k].val == v and "Gespeichert" or "Nicht uebernommen!" end))
end

function command(cmd)
  if cmd == "load" then
    V, P, vText, nextBg = nil, nil, nil, 0
  elseif armed then
    note = "Erst disarmen!"
  elseif cmd == "gog" then
    goggles()
  else
    first(write("vb", 0), read(F.vb.id), call(function()
      note = F.vb.val == 0 and "ELRS-VTX aus" or "Nicht uebernommen!"
    end))
  end
end

-- Betaflight-Preset laden; menu.p[2] zeigt danach das Ergebnis
function loadInfo()
  if armed then note = "Erst disarmen!" return end
  if not connected then note = "Keine Drohne verbunden" return end
  local m = menu
  bfLoad(m.p, function(err)
    P = nil                       -- Namen und Profil neu lesen
    if not err then note = "Geladen + gespeichert" return end
    note = "Fehler: " .. err
    m.p = { m.p[1], { "Nicht gespeichert.", "Akku ab und wieder", "an stellt den alten", "Stand her." }, m.p[3] }
  end)
end

function handle(event, list)
  if menu.id == "info" then
    if event == EVT_VIRTUAL_ENTER then loadInfo() elseif event == EVT_VIRTUAL_EXIT then back() end
    return
  end
  local r = list[sel]
  local fwd = event == EVT_VIRTUAL_NEXT or event == EVT_VIRTUAL_NEXT_REPT
  local bwd = event == EVT_VIRTUAL_PREV or event == EVT_VIRTUAL_PREV_REPT
  if edit then
    if fwd then change(r, 1) elseif bwd then change(r, -1)
    elseif event == EVT_VIRTUAL_ENTER then save(r)
    elseif event == EVT_VIRTUAL_EXIT then stopEdit() note = "Abgebrochen" end
  elseif event == EVT_VIRTUAL_EXIT and stack[1] then
    return back()
  elseif #list == 0 then
    return
  elseif fwd then
    sel = sel < #list and sel + 1 or 1
  elseif bwd then
    sel = sel > 1 and sel - 1 or #list
  elseif event == EVT_VIRTUAL_ENTER and r then
    if r.open then
      return open(r.open)
    elseif r.preset then
      startPreset(r.preset)
    elseif r.cmd then
      command(r.cmd)
    elseif not ready(r.key) then
      note = connected and "Noch nicht gelesen" or "Keine Drohne verbunden"
    elseif r.key == "qc" and V.band == 0 then
      note = "Erst Band waehlen"
    else
      edit, editKey = value(r.key), r.key
    end
  end
  if sel < top then top = sel elseif sel > top + 4 then top = sel - 4 end
end

nextPing = 0
function run(event)
  if event == nil then return 2 end
  now = getTime()
  receive()
  local busy = Q[1] and Q[1] ~= bgStep
  -- Waehrend ein Preset laeuft nicht aussteigen: sonst bliebe eine Testrate stehen
  if event == EVT_VIRTUAL_EXIT and not edit and not halt and (not loaded or not busy and not stack[1]) then return 2 end
  local list = rows()
  -- Drohne weg: VTX-Zeilen verschwinden. Cursor bleibt unten, und eine laufende
  -- Eingabe muss quittiert werden, sonst traefe das naechste ENT ein Preset.
  if sel > #list then
    sel = math.max(1, #list)
    top = math.max(1, sel - 4)
  end
  if edit and (list[sel].key ~= editKey or not ready(editKey)) then
    stopEdit()
    halt, note = true, "Drohne weg! ENT"
  end
  if halt then
    if event == EVT_VIRTUAL_ENTER or event == EVT_VIRTUAL_EXIT then halt, note = false, "" end
    event = 0
  end
  if loaded and not busy then handle(event, list) end
  if not devName then
    if now >= nextPing and push(0x28, { 0x00, ME }) then nextPing = now + 100 end
  elseif now >= nextStatus and push(0x2D, { TX, ME, 0, 0 }) then
    nextStatus = now + 40
  elseif Q[1] then
    -- vorher entnehmen: der Schritt darf selbst neue vorn einreihen
    local step = shift()
    if not step() then first(step) end
  elseif loaded then
    background()
  end
  draw(rows())
  return 0
end
