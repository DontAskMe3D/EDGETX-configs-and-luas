-- Teil von ELRS_Finder.lua. Plus Code und QR-Code (Version 2, Fehlerkorrektur M).
-- Aufruf: code, zeilen = f(lat, lon); zeilen[0..24] = Bitmuster, Bit 0 = links
-- Mit f(lat, lon, seite, daten) steht seite#daten im QR-Code (Version 3, Stufe L, 0..28)
local lat, lon, page, info = ...

-- Plus Code mit 11 Stellen (ca. 3 x 3 m). Erst runden, dann verschieben:
-- die Funke rechnet nur mit 32-Bit-Kommazahlen.
local ABC = "23456789CFGHJMPQRVWX"
local function digit(n) return string.sub(ABC, n + 1, n + 1) end
local y = math.floor(lat * 40000) + 3600000
local x = math.floor(lon * 32000) + 5760000
local last = digit(y % 5 * 4 + x % 4)
y, x = y // 5, x // 4
local code = ""
for i = 1, 5 do
  code = digit(y % 20) .. digit(x % 20) .. code
  y, x = y // 20, x // 20
  if i == 1 then code = "+" .. code end
end
code = code .. last

-- Nur Grossbuchstaben: so reicht die kleinste Darstellung
local AN = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ $%*+-./:"
local data, acc, nb = {}, 0, 0
local function put(v, n)
  acc, nb = acc << n | v, nb + n
  while nb >= 8 do
    nb = nb - 8
    data[#data + 1] = acc >> nb
    acc = acc & (1 << nb) - 1
  end
end
local function letters(text)
  local function val(i) return string.find(AN, string.sub(text, i, i), 1, true) - 1 end
  put(2, 4)
  put(#text, 9)
  for i = 1, #text - 1, 2 do put(val(i) * 45 + val(i + 1), 11) end
  if #text % 2 == 1 then put(val(#text), 6) end
end
-- Zahl der Daten- und Pruefbytes, letzte Zeile, Mitte des kleinen Quadrats, Format
local ND, NE, N, AL, FMT = 28, 16, 24, 18, 0x5412
if info then
  ND, NE, N, AL, FMT = 55, 15, 28, 22, 0x77C4
  letters(page)
  put(4, 4) put(1, 8) put(35, 8)           -- "#" gibt es nur als Byte
  letters(info)
else
  letters("HTTPS://PLUS.CODES/" .. code)
end
local free = ND * 8 - #data * 8 - nb
if free < 0 then error("zu lang") end
put(0, math.min(4, free))
if nb > 0 then put(0, 8 - nb) end
local pad = 236
while #data < ND do data[#data + 1] = pad pad = 253 - pad end

-- Reed-Solomon
local function mul(a, b)
  local r = 0
  while b > 0 do
    if b & 1 == 1 then r = r ~ a end
    a = a << 1
    if a > 255 then a = a ~ 0x11D end
    b = b >> 1
  end
  return r
end
local gen, root = { 1 }, 1
for i = 1, NE do
  gen[i + 1] = 0
  for k = i + 1, 2, -1 do gen[k] = gen[k] ~ mul(gen[k - 1], root) end
  root = mul(root, 2)
end
local ec = {}
for i = 1, NE + 1 do ec[i] = 0 end
for i = 1, ND do
  local f = data[i] ~ ec[1]
  for k = 1, NE do ec[k] = ec[k + 1] ~ mul(gen[k + 1], f) end
end
for i = 1, NE do data[ND + i] = ec[i] end

-- Feste Muster
local rows = {}
for r = 0, N do rows[r] = 0 end
local function set(r, c) rows[r] = rows[r] | 1 << c end
local function dist(r, c, r0, c0) return math.max(math.abs(r - r0), math.abs(c - c0)) end
local function fixed(r, c)
  return r == 6 or c == 6 or r < 9 and (c < 9 or c > N - 8) or r > N - 8 and c < 9
    or dist(r, c, AL, AL) < 3
end
for r = 0, N do
  for c = 0, N do
    local d = math.min(dist(r, c, 3, 3), dist(r, c, 3, N - 3), dist(r, c, N - 3, 3))
    if d < 4 then
      if d ~= 2 then set(r, c) end
    elseif dist(r, c, AL, AL) < 3 then
      if dist(r, c, AL, AL) ~= 1 then set(r, c) end
    elseif d > 4 and (r == 6 or c == 6) and (r + c) % 2 == 0 then
      set(r, c)
    end
  end
end
-- Formatangabe (Stufe M oder L, Maske 0)
for i = 0, 14 do
  if FMT >> i & 1 == 1 then
    if i < 6 then set(i, 8) elseif i < 8 then set(i + 1, 8)
    elseif i == 8 then set(8, 7) else set(8, 14 - i) end
    if i < 8 then set(8, N - i) else set(N - 14 + i, 8) end
  end
end
set(N - 7, 8)

-- Daten im Zickzack, Maske 0
local bit, up = 0, true
for right = N, 2, -2 do
  local c0 = right <= 6 and right - 1 or right
  for v = 0, N do
    local r = up and N - v or v
    for c = c0, c0 - 1, -1 do
      if not fixed(r, c) then
        local b = data[bit // 8 + 1]
        b = b and b >> 7 - bit % 8 & 1 or 0
        if (b == 1) ~= ((r + c) % 2 == 0) then set(r, c) end
        bit = bit + 1
      end
    end
  end
  up = not up
end
return code, rows
