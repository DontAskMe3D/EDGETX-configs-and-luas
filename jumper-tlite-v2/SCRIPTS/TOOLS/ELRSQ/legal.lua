-- Teil von ELRS_Legal.lua. Alles ohne "local" am Zeilenanfang liegt in einer
-- gemeinsamen Tabelle mit pkern.lua.
local _ENV = ...

KEYS = {
  ["RF Band"] = "rf", ["Packet Rate"] = "rate", ["Max Power"] = "pwr",
  ["Dynamic"] = "dyn", ["Band/Enable"] = "vb", ["Band"] = "vb",
}
nextPing = 0
-- state: nil = Land waehlen, "run", "done"; L: je Zeile { Text, Ergebnis }
-- G: Grenzwerte des Landes; goal: was die Drohne behalten soll { pow, freq }
L = {}
warn = ""
LANDFILE = "/SCRIPTS/TOOLS/ELRSQ/land.txt"

---------------------------------------------------------------- Land
function readFile(path)
  local f = io.open(path, "r")
  if not f then return "" end
  local s = ""
  while true do
    local part = io.read(f, 256)
    if not part or part == "" then break end
    s = s .. part
  end
  io.close(f)
  return s
end

function setLand(n)
  local i = 0
  for id, name, g24, r868, vtx, lo, hi in string.gmatch(LISTE, "(%l%l);([^;\r\n]+);(%d+);(%d+);(%d+);(%d+);(%d+)") do
    i = i + 1
    if i == n or id == n then
      land = i
      G = { id = id, name = name, eirp = tonumber(g24), g24 = tonumber(g24) / ANTENNE, r868 = tonumber(r868),
        vtx = tonumber(vtx), lo = tonumber(lo), hi = tonumber(hi) }
    end
  end
  lands = i
end

LISTE = readFile("/SCRIPTS/TOOLS/REGELN/werte.txt")
setLand(string.sub(readFile(LANDFILE), 1, 2))
if not G then setLand(1) end

function saveLand()
  if readFile(LANDFILE) == G.id then return end
  local f = io.open(LANDFILE, "w")
  if f then
    io.write(f, G.id)
    io.close(f)
  end
end

function line(i, text, res) L[i] = { text, res } end

---------------------------------------------------------------- Funke
-- Zahl der Leistungsstufe: "100" oder in EU-Firmware "25/100" (900 MHz / 2.4 GHz)
function levels(i)
  local s = option(F.pwr, i)
  return tonumber(string.match(s, "^%s*(%d+)")), tonumber(string.match(s, "(%d+)%s*$"))
end

function radioTarget()
  local rf = F.rf and F.rf.val or findOption(F.rate, "500Hz") and 1 or 0
  if rf ~= 1 and F.rf and string.find(option(F.rf, 0), "915", 1, true) then return nil, "915MHz verboten" end
  local best, bestMw
  for i = 0, F.pwr.max do
    local lo, hi = levels(i)
    if lo and (rf == 1 or lo <= G.r868) and (rf == 0 or hi <= G.g24) then
      local mw = rf == 1 and hi or lo
      if not bestMw or mw > bestMw then best, bestMw = i, mw end
    end
  end
  return best, best and bestMw .. "mW" or "keine Stufe"
end

function radio(done)
  if not (F.pwr and F.rate) then line(1, "Funke: unbekannt", "?") return done() end
  local i, text = radioTarget()
  if not i then line(1, "Funke: " .. text, "NEIN") return done() end
  local n = 0
  local function round()
    -- ELRS-VTX aus: sonst schickt das Modul der Drohne spaeter alte Werte
    if F.pwr.val == i and (not F.dyn or F.dyn.val == 0) and (not F.vb or F.vb.val == 0) then
      line(1, "Funke: " .. text, "ok")
      return done()
    end
    n = n + 1
    if n > 3 then line(1, "Funke: abgelehnt", "NEIN") return done() end
    local s = { write("pwr", i), read(F.pwr.id) }
    if F.dyn then s[#s + 1] = write("dyn", 0) s[#s + 1] = read(F.dyn.id) end
    if F.vb and F.vb.val > 0 then s[#s + 1] = write("vb", 0) s[#s + 1] = read(F.vb.id) end
    s[#s + 1] = call(round)
    for k = #s, 1, -1 do first(s[k]) end
  end
  round()
end

---------------------------------------------------------------- Drohne
function vtxLevel()
  local best, bestMw
  for k = 1, V.levels do
    local n, w = string.match(V.pl[k], "^(%d+)(W?)")
    local mw = n and tonumber(n) * (w == "W" and 1000 or 1)
    if mw and mw > 0 and mw <= G.vtx and mw > (bestMw or 0) then best, bestMw = k, mw end
  end
  return best, bestMw
end

function legalFreq(f) return f >= G.lo + RAND and f <= G.hi - RAND end

-- naechster erlaubter Kanal: erst im eigenen Band, dann in den anderen
function findChannel(cb)
  local list = {}
  if V.band > 0 and V.band <= V.bands then list[1] = V.band end
  for b = 1, V.bands do if b ~= V.band then list[#list + 1] = b end end
  local function look(n)
    local b = list[n]
    if not b then return cb(nil) end
    first(readBand(b, function(ok)
      if not ok then return cb(false) end
      local best
      for c, f in ipairs(V.fq[b]) do
        if legalFreq(f) and (not best or math.abs(f - V.freq) < math.abs(V.fq[b][best] - V.freq)) then best = c end
      end
      if best then return cb(b, best) end
      V.fq[b] = nil
      look(n + 1)
    end))
  end
  look(1)
end

function drone(done)
  local function fail(text, res)
    line(2, "Drohne: " .. text, res or "?")
    done()
  end
  if not connected then return fail("nicht an") end
  local function apply(want, mw, name)
    want.save = true                 -- soll auch nach dem Akkuwechsel noch gelten
    vtxSet(want, function(err)
      if err then return fail(err, "NEIN") end
      goal = { pow = V.pow, freq = V.freq }
      warn = "Test: Akku ab und an"
      line(2, "Drohne: " .. mw .. "mW", "ok")
      if name then
        line(3, "Kanal: " .. name, "NEU")
        warn = "Brille auf " .. name .. "!"
      else
        local ok = legalFreq(V.freq)
        line(3, "Kanal: " .. V.freq .. "MHz", ok and "ok" or "NEIN")
        if not ok then warn = "Kanal von Hand aendern" end
      end
      done()
    end)
  end
  local function look(i)
    if i <= V.levels then
      return first(readPower(i, function(ok)
        if ok then look(i + 1) else fail("stumm") end
      end))
    end
    local pow, mw = vtxLevel()
    if not pow then return fail("keine " .. G.vtx .. "mW", "NEIN") end
    if legalFreq(V.freq) then return apply({ pow = pow }, mw) end
    findChannel(function(b, c)
      if b == false then return fail("stumm") end
      if not b then
        return apply({ pow = pow }, mw)
      end
      apply({ pow = pow, band = b, ch = c }, mw, V.bl[b] .. c .. " " .. V.fq[b][c])
    end)
  end
  first(vtxRead(function(ok)
    if not ok then return fail("stumm") end
    if V.levels == 0 then
      warn = "DJI: FCC-Modus aus!"       -- DJI regelt selbst, in Europa hoechstens 25 mW
      return fail("digital?")
    end
    look(1)
  end))
end

---------------------------------------------------------------- Ablauf
function begin()
  L, V, warn, state, goal, gone = {}, nil, "", "run", nil, nil
  radio(function() drone(function() state = "done" end) end)
end

-- Drohne war weg und ist wieder da: nur nachsehen, nichts aendern
function recheck()
  state, warn = "run", "Pruefe Neustart..."
  first(vtxRead(function(ok)
    state = "done"
    if not ok then warn = "Neustart: FC stumm"
    elseif V.pow == goal.pow and V.freq == goal.freq then warn = "Neustart: bleibt so"
    else warn = "Neustart: VERSTELLT!" end
  end))
end

function draw()
  lcd.clear()
  lcd.drawText(1, 1, "Alles legal", INVERS)
  if not G then
    lcd.drawText(1, 24, "REGELN/werte.txt fehlt", SMLSIZE)
    return
  end
  if not state then
    lcd.drawText(1, 13, "Land: " .. G.name, 0)
    lcd.drawText(1, 24, string.format("2,4GHz %dmW 868MHz %dmW", G.eirp, G.r868), SMLSIZE)
    lcd.drawText(1, 32, string.format("Video %dmW %d-%d", G.vtx, G.lo, G.hi), SMLSIZE)
    lcd.drawText(1, 44, armed and "Erst disarmen!" or loaded and flags and (connected and "Drohne verbunden" or "Drohne nicht an")
      or loaded and "Warte auf Modul" or note, 0)
    lcd.drawText(1, 57, "+-:Land ENT:Los RTN:Ende", SMLSIZE)
    return
  end
  lcd.drawText(71, 1, string.sub(G.name, 1, 11), SMLSIZE)
  for i = 1, 3 do
    if L[i] then
      lcd.drawText(1, 2 + 11 * i, L[i][1], 0)
      lcd.drawText(127 - 6 * #L[i][2], 2 + 11 * i, L[i][2], L[i][2] == "ok" and 0 or INVERS)
    end
  end
  if state == "run" then
    lcd.drawText(1, 46, warn ~= "" and warn or "Stelle ein...", 0)
  elseif state then
    lcd.drawText(1, 46, warn, 0)
  end
  lcd.drawText(1, 57, state == "done" and "ENT: nochmal  RTN: Ende" or "RTN: Ende", SMLSIZE)
end

function run(event)
  if event == nil then return 2 end
  now = getTime()
  receive()
  -- mitten im Einstellen nicht aussteigen
  if event == EVT_VIRTUAL_EXIT and state ~= "run" or not G and event == EVT_VIRTUAL_ENTER then return 2 end
  if event == EVT_VIRTUAL_ENTER and state ~= "run" and not armed then go = true end
  if armed then go = nil end
  if G and not state and not go then
    local fwd = event == EVT_VIRTUAL_INC or event == EVT_VIRTUAL_NEXT
    if fwd or event == EVT_VIRTUAL_DEC or event == EVT_VIRTUAL_PREV then
      setLand((land - 1 + (fwd and 1 or -1)) % lands + 1)
      saveLand()
    end
  end
  if goal and state == "done" then
    if lostAt and now - lostAt > 300 then gone = true end
    if gone and linkSeen >= 3 and loaded then
      gone = nil
      recheck()
    end
  end
  if not devName then
    if now >= nextPing and push(0x28, { 0x00, ME }) then nextPing = now + 100 end
  elseif now >= nextStatus and push(0x2D, { TX, ME, 0, 0 }) then
    nextStatus = now + 40
  elseif armed and state == "run" then
    Q, rd, msp, state, warn = {}, nil, nil, "done", "Erst disarmen!"
  elseif Q[1] then
    local step = shift()
    if not step() then first(step) end
    -- Modul weg: abort() hat die Warteschlange geleert
    if not Q[1] and state == "run" then state, warn = "done", note end
    if not Q[1] and not loaded then devName, nextPing = nil, now + 200 end
  elseif G and loaded and flags and go and state ~= "run" then
    go = nil
    begin()
  end
  draw()
  return 0
end
