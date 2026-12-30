-- Teil von ELRS_Presets.lua: Betaflight-Presets aus github.com/DontAskMe3D/betaflight-presets
-- Wird erst geladen, wenn das Menue "Betaflight" offen ist.
--
-- Ablauf je Preset: Block aus der Drohne lesen, nur die genannten Werte aendern,
-- schreiben, zur Kontrolle zurueck lesen. Gespeichert wird erst, wenn alles stimmt.
-- Schalter, Motoren, Kompass und Failsafe stellt dieses Skript mit Absicht nie um.
local _ENV = ...

-- Bloecke: { lesen, schreiben, Mindestlaenge }
local BLOCK = { rc = { 111, 204, 23 }, pid = { 94, 95, 56 }, gps = { 135, 225, 24 } }
-- Stellen, die es erst in neueren Versionen gibt: dort ist Weglassen erlaubt
local OPTIONAL = { rc = 24, gps = 25 }

---------------------------------------------------------------- Die Presets
-- Rates: Typ (0 = Betaflight, 3 = Actual), RC Rate Roll/Nick/Gier, Rate, Expo
local function rates(typ, r, p, y, rate, expo)
  return { "rc", { [1] = r, [13] = p, [12] = y, [3] = rate, [4] = rate, [5] = rate,
    [2] = expo, [14] = expo, [11] = expo, [23] = typ } }
end
local function gas(mid, expo, hover)
  local s = {}
  for i = 0, 2 do
    s[#s + 1] = { "prof", i }
    s[#s + 1] = { "rc", { [7] = mid, [8] = expo, [24] = hover } }
  end
  s[#s + 1] = { "prof", 0 }
  return s
end
local RACING, CINEMA = rates(0, 112, 90, 80, 70, 0), rates(0, 100, 100, 100, 59, 1) -- CINEMA: Alex Vanover

-- Name, bis zu 4 Zeilen Beschreibung (je 21 Zeichen), Schritte
GROUPS = {
  { "Rates laden", {
    { "Drei Profile", { "1 RACING 747 Grad/s", "2 FREESTYL 1000", "3 CINEMA 488", "Danach ist 1 aktiv." }, {
      { "prof", 0 }, { "name", "RACING" }, RACING,
      { "prof", 1 }, { "name", "FREESTYL" }, rates(3, 18, 18, 18, 100, 70),
      { "prof", 2 }, { "name", "CINEMA" }, CINEMA,
      { "prof", 0 } } },
    { "Racing-Rates", { "MinChan Kim, bis 747", "Grad/s. Ins gerade", "aktive Profil." }, { RACING } },
    { "Cinema, Profil 3", { "Alex Vanover, bis 488", "Grad/s. Danach ist", "Profil 1 aktiv." },
      { { "prof", 2 }, CINEMA, { "prof", 0 } } },
    { "Mobula8", { "Actual 190/490, Expo", "39. Ins gerade aktive", "Profil." }, { rates(3, 19, 19, 19, 49, 39) } },
  } },
  { "Gaskurve", {
    { "Race 25/65", { "Fein um 25 % Gas, in", "Profil 1 bis 3. Nur", "starke 5 Zoll!" }, gas(25, 65, 25) },
    { "Wie ab Werk", { "50/0 in Profil 1 bis", "3." }, gas(50, 0, 50) },
  } },
  { "Extras", {
    { "Akku-Ausgleich", { "Gleiches Gefuehl bis", "Akku leer. Spannung", "im OSD beobachten!" }, { { "pid", { [56] = 100 } } } },
    { "Dynamic Idle", { "Mind. 3500 U/min.", "Nur 5 Zoll, braucht", "bidir. DShot (wird", "geprueft)." }, { { "bidir" }, { "pid", { [50] = 35 } } } },
    { "GPS-Rueckkehr", { "30 m hoch, 8 Satell.,", "Armen erst mit Fix.", "Schalter+Failsafe", "bleiben wie sie sind." },
      { { "gps", { [3] = 30, [4] = 0, [16] = 8, [21] = 0, [25] = 10, [26] = 0 } } } },
    { "Launch Control", { "Nur Werte: 30 Grad,", "Start ab 20 % Gas.", "Braucht BF 2026.12", "und einen Schalter." },
      { { "cli", "launch_angle_limit", "30" }, { "cli", "launch_trigger_throttle_percent", "20" },
        { "cli", "launch_trigger_allow_reset", "ON" } } },
    { "Turtle-Stopp", { "Motoren aus, sobald", "sie richtig liegt.", "Braucht BF 2026.12" },
      { { "cli", "crashflip_rate", "30" }, { "cli", "crashflip_auto_rearm", "OFF" } } },
  } },
}

---------------------------------------------------------------- Schritte
-- Jeder Schritt meldet done(nil) oder done(Fehlertext)
local DO = {}

function DO.prof(s, done)
  local tries = 0
  local function round()
    first(profRead(function(ok)
      if not ok then return done("FC stumm") end
      if P.rate == s[2] then return done() end
      tries = tries + 1
      if tries > 3 then return done("Profil bleibt") end
      if armed then return done("ARMED!") end
      first(ask(0x7C, 210, { 128 + s[2] }, function() end), wait(20), call(round))
    end))
  end
  round()
end

local function block(s, done)
  local b, want, tries = BLOCK[s[1]], s[2], 0
  local function round()
    first(ask(0x7A, b[1], {}, function(r)
      if not r then return done("FC stumm") end
      if #r < b[3] then return done("Firmware zu alt") end
      local same = true
      for i, v in pairs(want) do
        if i > #r then
          if i < (OPTIONAL[s[1]] or 99) then return done("Firmware zu alt") end
        elseif r[i] ~= v then
          r[i], same = v, false
        end
      end
      if same then return done() end
      tries = tries + 1
      if tries > 3 then return done("abgelehnt") end
      if armed then return done("ARMED!") end
      first(ask(0x7C, b[2], r, function() end), wait(20), call(round))
    end))
  end
  round()
end
DO.rc, DO.pid, DO.gps = block, block, block

function DO.name(s, done)       -- Name des aktiven Rate-Profils (MSP2_SET_TEXT)
  local tries = 0
  local function round()
    first(nameRead(4, "rn", function()
      if P and P.rn == s[2] then return done() end
      tries = tries + 1
      if tries > 3 then return done("Name bleibt") end
      if armed then return done("ARMED!") end
      local a = { 4, #s[2] }
      for i = 1, #s[2] do a[i + 2] = string.byte(s[2], i) end
      first(ask(0x7C, 0x3007, a, function() end), wait(20), call(round))
    end))
  end
  round()
end

function DO.bidir(s, done)      -- MSP_MOTOR_CONFIG: Drehzahlmeldung an?
  first(ask(0x7A, 131, {}, function(r)
    done(not r and "FC stumm" or r[9] ~= 1 and "kein bidir. DShot" or nil)
  end))
end

function DO.cli(s, done)        -- MSP2_CLI_SETTING, gibt es ab API 1.49
  first(ask(0x7A, 1, {}, function(v)
    if not v then return done("FC stumm") end
    if v[2] == 1 and (v[3] or 0) < 49 then return done("erst ab BF 2026.12") end
    if armed then return done("ARMED!") end
    local text, a = s[2] .. " = " .. s[3], {}
    for i = 1, #text do a[i] = string.byte(text, i) end
    first(ask(0x7C, 0x3010, a, function(r)
      local t = ""
      for i = 1, #(r or {}) do t = t .. string.char(r[i]) end
      done(t ~= text and (r and "abgelehnt" or "FC stumm") or nil)
    end))
  end))
end

-- Fuehrt ein Preset aus. finish(nil) = alles bestaetigt und gespeichert
function bfLoad(p, finish)
  local steps, i = p[3], 0
  local function nextStep(err)
    if err then return finish(err) end
    i = i + 1
    note = string.format("Lade %d/%d...", math.min(i, #steps), #steps)
    if steps[i] then return DO[steps[i][1]](steps[i], nextStep) end
    if armed then return finish("ARMED!") end
    first(ask(0x7C, 250, {}, function(r)
      finish(not (r and #r == 0) and "ungespeichert" or nil)
    end))
  end
  nextStep()
end
