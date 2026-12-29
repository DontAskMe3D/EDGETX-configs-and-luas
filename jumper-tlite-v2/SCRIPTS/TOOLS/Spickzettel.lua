-- TNS| Spickzettel|TNE
-- Nachschlagen ohne Internet: Regeln, Sendeleistung, Videokanaele, Stick-Befehle.
-- Die Texte liegen als einfache Textdateien in REGELN. Im Speicher ist immer nur einer.
-- Zeilen mit # am Anfang sind Ueberschriften, hoechstens 24 Zeichen je Zeile.

local DIR = "/SCRIPTS/TOOLS/REGELN/"
local STICKS = "/SCRIPTS/TOOLS/sticks.lua"
local MENU = {
  "Vor dem Start", "start", "Deutschland", "de", "Sendeleistung", "funk", "Videokanaele", "kanal",
  "Stick-Befehle", "", "EU-Grundregeln", "eu", "Belgien", "be", "Daenemark", "dk", "Frankreich", "fr",
  "Italien", "it", "Niederlande", "nl", "Oesterreich", "at", "Polen", "pl", "Schweden", "se",
  "Schweiz", "ch", "Spanien", "es", "Tschechien", "cz"
}
local COUNT = #MENU / 2
local ROWS = 7          -- Zeilen unter der Titelleiste

local sel, first = 1, 1 -- Menue: Auswahl und oberste Zeile
local lines, top        -- offener Text und oberste Zeile
local fail

local function open(id)
  local f = io.open(DIR .. id .. ".txt", "r")
  if not f then
    fail = "REGELN/" .. id .. ".txt fehlt"
    return
  end
  local text = ""
  while true do
    local part = io.read(f, 512)
    if not part or part == "" then break end
    text = text .. part
  end
  io.close(f)
  lines, top = {}, 1
  for line in string.gmatch(text, "([^\r\n]*)\r?\n") do lines[#lines + 1] = line end
end

local function title(text, right)
  lcd.drawFilledRectangle(0, 0, LCD_W, 8)
  lcd.drawText(1, 1, text, SMLSIZE + INVERS)
  lcd.drawText(LCD_W - 1 - 5 * #right, 1, right, SMLSIZE + INVERS)
end

local function run(event)
  local step = event == EVT_VIRTUAL_NEXT and 1 or event == EVT_VIRTUAL_PREV and -1 or 0
  local enter, exit = event == EVT_VIRTUAL_ENTER, event == EVT_VIRTUAL_EXIT
  if lines then
    local last = math.max(1, #lines - ROWS + 1)
    if exit then
      lines = nil
      collectgarbage()
    else
      if enter then step = top >= last and -last or ROWS end -- am Ende zurueck zum Anfang
      top = math.max(1, math.min(last, top + step))
    end
  elseif exit then
    return 2
  else
    if step ~= 0 then
      sel = (sel - 1 + step) % COUNT + 1
      fail = nil
    end
    if enter then
      if MENU[sel * 2] == "" then
        local f = io.open(STICKS, "r")
        if f then
          io.close(f)
          return STICKS        -- EdgeTX startet dann dieses Skript
        end
        fail = "sticks.lua fehlt"
      else
        open(MENU[sel * 2])
      end
    end
  end

  lcd.clear()
  if lines then
    title(MENU[sel * 2 - 1], string.format("%d%%", math.min(100, math.floor((top + ROWS - 1) * 100 / #lines))))
    for i = 0, ROWS - 1 do
      local s, y = lines[top + i], 9 + i * 8
      if s and string.sub(s, 1, 1) == "#" then
        lcd.drawText(1, y, string.sub(s, 2), SMLSIZE + INVERS)
      elseif s then
        lcd.drawText(1, y, s, SMLSIZE)
      end
    end
  else
    first = math.max(sel - ROWS + 1, math.min(first, sel))
    title(fail or "Spickzettel", fail and "" or string.format("%d/%d", sel, COUNT))
    for i = 0, ROWS - 1 do
      local n = first + i
      if n <= COUNT then lcd.drawText(1, 9 + i * 8, MENU[n * 2 - 1], SMLSIZE + (n == sel and INVERS or 0)) end
    end
  end
  return 0
end

return { run = run }
