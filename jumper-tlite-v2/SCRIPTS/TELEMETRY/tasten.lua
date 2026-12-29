-- Startet Tools per Trimmtaster. Die Tasten sind Logikschalter im Modell (L2 bis
-- L7, kurz halten), Spezialfunktionen springen dabei auf diese Seite. L8 springt
-- nach dem Beenden zurueck zum Hauptbildschirm.
-- Zeile: Logikschalter ab 0 gezaehlt, Taste, Name, Datei, sperren bei Verbindung
local D = "/SCRIPTS/TOOLS/ELRS_"
local KEYS = {
  { 1, "L hoch",   "Bluetooth",   D .. "Bluetooth.lua", true },
  { 2, "L runter", "WLAN",        D .. "WLAN.lua",      true },
  { 3, "R hoch",   "ELRS intern", D .. "Intern.lua",    true },
  { 4, "R runter", "ELRS extern", D .. "Extern.lua",    true },
  { 5, "R rechts", "Alles legal", D .. "Legal.lua" },
  { 6, "L links",  "Finder",      D .. "Finder.lua" },
}
local BACK = 7

local prev = {}
local cur, tool, nxt, msg, lastExit

local function close()
  cur, tool = nil, nil
  collectgarbage()
end

local function open(k)
  close()
  msg = nil
  if k[5] and getRSSI() > 0 then
    msg = "Erst Drohne aus!"
  else
    while crossfireTelemetryPop() do end       -- alte Antworten wegwerfen
    local ok, t = pcall(function() return loadScript(k[4])() end)
    if ok and t then
      tool = t
    else
      msg = "Startet nicht!"
      collectgarbage()
    end
  end
  cur = k
end

local function help()
  lcd.clear()
  if msg then
    lcd.drawText(1, 1, cur[3], INVERS)
    lcd.drawText(1, 22, msg, 0)
    lcd.drawText(1, 55, "RTN: Ende", SMLSIZE)
    return
  end
  lcd.drawText(1, 1, "Trimmtaster halten", INVERS)
  for i, k in ipairs(KEYS) do
    lcd.drawText(1, 3 + 8 * i, k[2], SMLSIZE)
    lcd.drawText(50, 3 + 8 * i, k[3], SMLSIZE)
  end
end

local function run(event)
  for _, k in ipairs(KEYS) do
    local on = getLogicalSwitchValue(k[1])
    if on and not prev[k[1]] and not (tool and k == cur) then nxt = k end
    prev[k[1]] = on
  end
  local now = getTime()
  if nxt then
    -- laufendes Tool erst sauber beenden: der Finder stellt dabei die Leistung zurueck
    if not tool then
      open(nxt)
      nxt = nil
      return 0
    end
    event = 0
    if not lastExit or now - lastExit > 50 then event, lastExit = EVT_VIRTUAL_EXIT, now end
  end
  if tool then
    local ok, r = pcall(tool.run, event or 0)
    if not ok then
      tool, msg = nil, "Abgebrochen!"
      collectgarbage()
    elseif r == 2 then
      close()
      if not nxt then setStickySwitch(BACK, true) end
    end
    return 0
  end
  if event == EVT_VIRTUAL_EXIT then
    msg, cur = nil, nil
    setStickySwitch(BACK, true)
  end
  help()
  return 0
end

-- Laeuft auch ohne diese Seite: nur merken, dass eine Taste wieder losgelassen ist.
-- Gestartet wird nie im Hintergrund.
local function background()
  for _, k in ipairs(KEYS) do
    if not getLogicalSwitchValue(k[1]) then prev[k[1]] = false end
  end
end

return { run = run, background = background }
