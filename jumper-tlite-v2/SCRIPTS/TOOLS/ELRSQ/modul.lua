-- Schaltet im aktuellen Modell EIN Modul auf Crossfire und das andere aus.
-- Aufruf: loadScript(...)(0 = intern, 1 = extern)
local TARGET = ...
local OTHER = 1 - TARGET
local TITLE = (TARGET == 0) and "ELRS Intern" or "ELRS Extern"

local OFF, CRSF = 0, 5              -- EdgeTX-Modultypen NONE / CROSSFIRE

-- EdgeTX hat keine Lua-Funktion fuer die Baudrate des externen Moduls.
-- "protocol" schreibt (Wert - 1) aber in dasselbe Byte, in dem bei Crossfire
-- die Baudrate liegt. T-Lite: 0=400k 1=921k 2=1.87M 3=3.75M  ->  2 + 1 = 3.
-- Manche Funken zaehlen anders, deshalb nur auf der T-Lite.
local BAUD_1M87 = 3

-- ask -> off -> on -> wait -> ok / fail
local state, t0, nextPing, attempt = "start", 0, 0, 1
local devName = ""
local first, chans

local function drain()
  while crossfireTelemetryPop() do end
end

local function begin()
  -- Kanalbereich vom bisher aktiven Modul uebernehmen
  local src = model.getModule(TARGET)
  if src.Type ~= CRSF then src = model.getModule(OTHER) end
  if src.Type == CRSF then
    first, chans = src.firstChannel, src.channelsCount
  end
  model.setModule(OTHER, { Type = OFF })
  model.setModule(TARGET, { Type = OFF })
  state, t0 = "off", getTime()
end

local function switchOn()
  local cfg = { Type = CRSF }
  if TARGET == 1 then
    cfg.protocol = BAUD_1M87
    cfg.subProtocol = 0
  end
  model.setModule(TARGET, cfg)
  -- extra Aufruf: "Type" loescht alle anderen Werte
  if first then
    model.setModule(TARGET, { firstChannel = first, channelsCount = chans })
  end
  state, t0, nextPing = "wait", getTime(), 0
end

local function receive()
  local cmd, d = crossfireTelemetryPop()
  while cmd do
    if cmd == 0x29 and d[2] == 0xEE then
      local i = 3
      devName = ""
      while d[i] and d[i] ~= 0 do
        devName = devName .. string.char(d[i])
        i = i + 1
      end
      state = "ok"
    end
    cmd, d = crossfireTelemetryPop()
  end
end

local function step()
  local now = getTime()
  if state == "start" then
    local _, radio = getVersion()
    if string.sub(radio or "", 1, 5) ~= "tlite" then
      state = "radio"
    elseif getRSSI() > 0 then
      state = "ask"
    else
      begin()
    end
  elseif state == "off" then
    drain()
    if now - t0 > 50 then switchOn() end
  elseif state == "wait" then
    receive()
    if state == "wait" then
      if now - t0 > 1000 then
        if attempt < 2 then
          attempt = attempt + 1
          begin()
        else
          state = "fail"
        end
      elseif now >= nextPing and crossfireTelemetryPush(0x28, { 0x00, 0xEA }) then
        nextPing = now + 50
      end
    end
  end
end

local function draw()
  lcd.clear()
  lcd.drawText(1, 1, TITLE, INVERS)
  local a, b, c = "Schalte um...", "", "RTN: Ende"
  if state == "ask" then
    a, b, c = "Empfaenger verbunden!", "Trotzdem umschalten?", "ENT: Ja   RTN: Nein"
  elseif state == "wait" then
    a = "Warte auf Modul..."
  elseif state == "ok" then
    a, b = "AN: " .. devName, (TARGET == 0) and "Extern ist aus" or "1.87M, Intern ist aus"
  elseif state == "fail" then
    a = "Keine Antwort!"
    b = (TARGET == 0) and "SYS>Hardware: Baud?" or "Modul eingesteckt?"
  elseif state == "radio" then
    a, b = "Nur fuer T-Lite", "Nichts geaendert"
  end
  lcd.drawText(1, 18, a, 0)
  lcd.drawText(1, 32, b, 0)
  lcd.drawText(1, 55, c, SMLSIZE)
end

local function run(event)
  if event == nil then return 2 end
  if event == EVT_VIRTUAL_EXIT and state ~= "off" then return 2 end
  if event == EVT_VIRTUAL_ENTER and state == "ask" then begin() end
  step()
  draw()
  return 0
end

return { run = run }
