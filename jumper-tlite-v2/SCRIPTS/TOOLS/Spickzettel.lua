-- TNS|Spickzettel|TNE
-- Nachschlagen ohne Internet: Regeln, Sendeleistung, Flugzonen, Kontakte, Videokanaele.
-- Aufbau wie Ordner: Land > Thema > Unterpunkt > Text. Die Inhalte liegen in REGELN/*.txt:
--   =Titel       Punkt der obersten Ebene (== eine Ebene tiefer, === noch eine), hoechstens 20 Zeichen
--   =Titel@datei Punkt, dessen Inhalt in REGELN/datei.txt liegt
--   #Text        Zwischenueberschrift im Text
--   _            Leerzeichen, an dem nicht umgebrochen wird
--   ~ und |      hier darf ein langes Wort umbrechen (mit und ohne Bindestrich)
-- Tasten: Rad = blaettern, ENT = hinein, RTN kurz = eine Ebene zurueck (merkt sich die
-- Stelle), RTN lang = ganz beenden.
-- Im Speicher sind nur das Verzeichnis einer Datei und der offene Text.

local DIR = "/SCRIPTS/TOOLS/REGELN/"
local ROWS, STEP, COLS = 6, 9, 21

local file                 -- offene Datei
local name, level, from, to, link = {}, {}, {}, {}, {} -- Verzeichnis der offenen Datei
local stack = {}           -- Weg zurueck: { Datei, Punkt, Auswahl, oberste Zeile, Titel }
local items = {}           -- Punkte des sichtbaren Menues (Nummern im Verzeichnis)
local node, caption = 0, "Spickzettel"
local sel, first = 1, 1    -- Menue: Auswahl und oberste Zeile
local lines, top           -- offener Text und oberste Zeile
local fail

-- Verzeichnis einer Datei lesen: Titel, Ebene und wo der Text in der Datei steht
local function index(id)
  if file == id then return true end
  local f = io.open(DIR .. id .. ".txt", "r")
  if not f then
    fail = id .. ".txt fehlt"
    return false
  end
  name, level, from, to, link = {}, {}, {}, {}, {}
  file = nil
  collectgarbage()
  local n, pos, rest = 0, 0, ""
  while true do
    local part = io.read(f, 256)
    if not part or part == "" then break end
    rest = rest .. part
    local s = 1
    while true do
      local e = string.find(rest, "\n", s, true)
      if not e then break end
      if string.byte(rest, s) == 61 then
        local marks, title, target = string.match(string.sub(rest, s, e - 1), "^(=+)([^@\r]*)@?(%w*)")
        if n > 0 then to[n] = pos + s - 1 end
        n = n + 1
        name[n], level[n], from[n] = title, #marks, pos + e
        if target ~= "" then link[n] = target end
      end
      s = e + 1
    end
    pos = pos + s - 1
    rest = string.sub(rest, s)
  end
  io.close(f)
  if n > 0 then to[n] = pos end
  file = id
  return true
end

-- Unterpunkte von p sammeln (0 = oberste Ebene)
local function children(p)
  items = {}
  local base = p == 0 and 0 or level[p]
  for i = p + 1, #name do
    if level[i] <= base then break end
    if level[i] == base + 1 then items[#items + 1] = i end
  end
  return #items
end

local function push(text)
  lines[#lines + 1] = string.gsub(text, "_", " ") .. ""
end

local function wrap(par)
  if #par <= COLS and not string.find(par, "[~|]") then return push(par) end
  local cur, mark = "", ""
  for word in string.gmatch(par, "%S+") do
    local gap = cur == "" and "" or " "
    mark = ""
    for piece, m in string.gmatch(word, "([^~|]+)([~|]?)") do
      if #cur + #gap + #piece + (m == "~" and 1 or 0) > COLS then
        push(mark == "~" and cur .. "-" or cur)
        cur = piece
      else
        cur = cur .. gap .. piece
      end
      gap, mark = "", m
    end
  end
  push(cur)
end

local function openText(p)
  local f = io.open(DIR .. file .. ".txt", "r")
  if not f then
    fail = file .. ".txt fehlt"
    return
  end
  io.seek(f, from[p])
  local text = io.read(f, to[p] - from[p]) or ""
  io.close(f)
  lines, top = {}, 1
  for par in string.gmatch(text, "([^\r\n]+)") do wrap(par) end
end

local function enter()
  local p = items[sel]
  if not p then return end
  local old = { file, node, sel, first, caption }
  local title = name[p]
  if link[p] then
    if not index(link[p]) then return end
    children(0)
    node = 0
  elseif children(p) > 0 then
    node = p
  else
    openText(p)
    children(node)
    if not lines then return end
  end
  stack[#stack + 1] = old
  caption = title
  if not lines then sel, first = 1, 1 end
end

local function back()
  local old = stack[#stack] -- EdgeTX hat auf Schwarz-Weiss-Funken keine table-Bibliothek
  stack[#stack] = nil
  lines = nil
  collectgarbage()
  if index(old[1]) then
    node, sel, first, caption = old[2], old[3], old[4], old[5]
    children(node)
  end
end

local function titleBar(text, right)
  lcd.drawFilledRectangle(0, 0, LCD_W, 8)
  lcd.drawText(1, 1, text, SMLSIZE + INVERS)
  lcd.drawText(LCD_W - 1 - 5 * #right, 1, right, SMLSIZE + INVERS)
end

local function run(event)
  local step = event == EVT_VIRTUAL_NEXT and 1 or event == EVT_VIRTUAL_PREV and -1 or 0
  if event ~= 0 and event ~= nil then fail = nil end
  if not file then
    if index("index") then children(0) end
  end

  if event == EVT_VIRTUAL_EXIT then
    if #stack == 0 then return 2 end
    back()
  elseif lines then
    local last = math.max(1, #lines - ROWS + 1)
    if event == EVT_VIRTUAL_ENTER then step = top >= last and -last or ROWS - 1 end -- am Ende zurueck zum Anfang
    top = math.max(1, math.min(last, top + step))
  elseif #items > 0 then
    if step ~= 0 then sel = (sel - 1 + step) % #items + 1 end
    if event == EVT_VIRTUAL_ENTER then enter() end
  end

  lcd.clear()
  if lines then
    local more = #lines > ROWS
    titleBar(caption, more and string.format("%d%%", math.min(100, math.floor((top + ROWS - 1) * 100 / #lines))) or "")
    for i = 0, ROWS - 1 do
      local s = lines[top + i]
      if s and string.sub(s, 1, 1) == "#" then
        lcd.drawText(1, 10 + i * STEP, string.sub(s, 2), INVERS)
      elseif s then
        lcd.drawText(1, 10 + i * STEP, s, 0)
      end
    end
  else
    first = math.max(sel - ROWS + 1, math.min(first, sel))
    titleBar(fail or caption, fail and "" or string.format("%d/%d", sel, #items))
    for i = 0, ROWS - 1 do
      local p = items[first + i]
      if p then
        local y = 10 + i * STEP
        lcd.drawText(1, y, name[p], first + i == sel and INVERS or 0)
        if link[p] or (level[p + 1] or 0) > level[p] then lcd.drawText(121, y, ">", 0) end
      end
    end
  end
  return 0
end

return { run = run }
