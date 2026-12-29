-- Startet einen ELRS-Befehl (WLAN / BLE-Joystick) auf dem gerade aktiven Sendemodul.
-- Aufruf: loadScript(...)(Befehlsname im ELRS-Menue, Titel, Hinweiszeile)
local WANTED, TITLE, HINT = ...

local TX, ME = 0xEE, 0xEA           -- CRSF-Adressen: Sendemodul, Funke
local CLICK, CONFIRM, CANCEL, QUERY = 1, 4, 5, 6

-- ping -> scan -> start -> run (<-> ask) -> stop -> done
local state = "ping"
local devName = ""
local count, id, tries = 0, 0, 0
local nextTx = 0
local msg = ""

local function push(cmd, data, wait)
  if crossfireTelemetryPush(cmd, data) then
    nextTx = getTime() + wait
    return true
  end
end

local function readStr(d, i)
  local s = ""
  while d[i] and d[i] ~= 0 do
    s = s .. string.char(d[i])
    i = i + 1
  end
  return s, i + 1
end

local function finish(text)
  state, msg = "done", text
end

local function onStatus(step)
  if state == "scan" then           -- Befehl gefunden
    state = (step == 2) and "run" or "start"
    nextTx = 0
  elseif state == "start" or state == "run" or state == "ask" then
    if step == 2 then
      state = "run"
    elseif step == 3 then
      state = "ask"
    elseif state == "run" then      -- Modul meldet: laeuft nicht mehr
      finish("Beendet")
    end
  elseif state == "stop" and step == 0 then
    finish("Aus, Modul startet neu")
  end
end

local function receive()
  local cmd, d = crossfireTelemetryPop()
  while cmd do
    if cmd == 0x29 and d[2] == TX and state == "ping" then
      local i
      devName, i = readStr(d, 3)
      count = d[i + 12] or 0
      if count > 0 then
        id, tries, nextTx, state = count, 0, 0, "scan"
      end
    elseif cmd == 0x2B and d[2] == TX and d[3] == id then
      local name, i = readStr(d, 7)
      if d[6] and d[6] % 128 == 13 and name == WANTED then
        onStatus(d[i] or 0)
      elseif state == "scan" then   -- anderer Menuepunkt: weitersuchen
        id, tries, nextTx = id - 1, 0, 0
        if id < 1 then finish("Modul kann das nicht") end
      end
    end
    cmd, d = crossfireTelemetryPop()
  end
end

local function send()
  if getTime() < nextTx then return end
  if state == "ping" then
    push(0x28, { 0x00, ME }, 100)
  elseif state == "scan" then
    if tries >= 10 then             -- Modul weg: von vorn
      state = "ping"
    elseif push(0x2C, { TX, ME, id, 0 }, 50) then
      tries = tries + 1
    end
  elseif state == "start" then
    push(0x2D, { TX, ME, id, CLICK }, 100)
  elseif state == "run" or state == "ask" then
    push(0x2D, { TX, ME, id, QUERY }, 100)
  elseif state == "stop" then
    if tries >= 20 then             -- "Aus" nur melden, wenn das Modul es bestaetigt
      finish("Keine Antwort!")
    elseif push(0x2D, { TX, ME, id, CANCEL }, 50) then
      tries = tries + 1
    end
  end
end

local function draw()
  lcd.clear()
  lcd.drawText(1, 1, TITLE, INVERS)
  lcd.drawText(1, 12, devName, 0)
  local a, b, c = "", "", "RTN: Ende"
  if state == "ping" then
    if crossfireTelemetryPush() == nil then
      a, b = "Kein ELRS-Modul an!", "Erst Intern/Extern"
    else
      a = "Suche Modul..."
    end
  elseif state == "scan" or state == "start" then
    a = "Starte..."
  elseif state == "run" then
    a, b, c = "LAEUFT", HINT, "ENT: Aus  RTN: bleibt an"
  elseif state == "ask" then
    a, b, c = "Empfaenger verbunden!", "Trotzdem starten?", "ENT: Ja   RTN: Nein"
  elseif state == "stop" then
    a = "Schalte aus..."
  else
    a = msg
  end
  lcd.drawText(1, 24, a, 0)
  lcd.drawText(1, 36, b, #b > 21 and SMLSIZE or 0)
  lcd.drawText(1, 55, c, SMLSIZE)
end

local function run(event)
  if event == nil then return 2 end
  if event == EVT_VIRTUAL_EXIT then
    if state == "ask" then push(0x2D, { TX, ME, id, CANCEL }, 0) end
    return 2                        -- laufendes WLAN/BLE bleibt an
  elseif event == EVT_VIRTUAL_ENTER then
    if state == "ask" then
      if push(0x2D, { TX, ME, id, CONFIRM }, 100) then state = "run" end
    elseif state == "run" then
      state, tries, nextTx = "stop", 0, 0
    end
  end
  receive()
  send()
  draw()
  return 0
end

return { run = run }
