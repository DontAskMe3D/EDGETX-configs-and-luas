-- GPS Logger 1.0 for EdgeTX (RadioMaster) by Marcin Śmidowicz
-- Logs GPS coordinates for each arm-disarm cycle and saves them as a GPX file

-- INSTALLATION AND USAGE
-- 1. Copy gpslog.lua to /SCRIPTS/TELEMETRY.
-- 2. In model setup / display select screen -> script -> gpslog.
-- 3. GPS logging will be automatic during arm - disarm period.
-- 4. If GPS fix is acquired, GPX logs will be saved to /LOGS.

-- Tested on RadioMaster Pocket / GX12, ExpressLRS / Crossfire, and M8 / M10 / M100 GPS.
-- You can freely use and modify this script.

-- Erweitert: merkt sich die letzte Position in /LOGS/letzte_position.txt fuer den
-- Drohnenfinder (bei Funkabriss, beim Disarmen und alle 30 s), dazu Tempo (km/h),
-- Flugrichtung, Hoehe und wie viele Sekunden seit dem letzten neuen Punkt vergingen.
-- Betaflight bis 2025.12 sendet die Hoehe ueber dem Start, 2026.12 die ueber dem Meer.
-- Darum wird die Hoehe beim Armen gemerkt (letzter Wert der Zeile) und abgezogen.

local mid = LCD_W / 2  -- Center alignment for LCD display
local gpsLatLonId
local gpsAltId
local chArmedId
local gpsHdgId
local gpssatId
local armed
local arm_time = 0 -- timestamp when armed
local waypoints_recorded = 0
local latitude, longitude = 0.0, 0.0
local altitude = 0.0
local gpsSATS = 0
local gpsHdg = 0
local gpx_path = ""
local lastLat, lastLon, lastWhen
local dirty, savedAt, wasArmed, wasLive = false, 0, nil, false
local speed, course, height, gap, seenAt = 0, 0, nil, 3, nil
local base, baseUntil

local function num(name)
	local v = getValue(name)
	return type(v) == "number" and v or 0
end

local function keep_position(gps)
	local live = getRSSI() ~= 0
	local fix = live and type(gps) == "table" and (gps.lat ~= 0 or gps.lon ~= 0)
	if armed and wasArmed == false then base, baseUntil = nil, getTime() + 300 end
	if armed and fix and baseUntil and getTime() <= baseUntil then
		base, baseUntil = num("Alt"), nil
	end
	if fix and (gps.lat ~= lastLat or gps.lon ~= lastLon) then
		local t = getDateTime()
		lastLat, lastLon, dirty = gps.lat, gps.lon, true
		speed, course, height = num("GSpd"), num("Hdg"), base and num("Alt") - base
		-- EdgeTX liest Richtungen ueber 327 Grad falsch als negative Zahl
		if course < 0 then course = course + 655.36 end
		gap = seenAt and math.min(10, (getTime() - seenAt) / 100) or 3
		seenAt = getTime()
		lastWhen = string.format("%02d.%02d. %02d:%02d", t.day, t.mon, t.hour, t.min)
	end
	if wasLive and not live and seenAt then	-- Abriss: Zeit seit dem letzten Punkt
		gap = math.max(gap, math.min(10, (getTime() - seenAt) / 100))
		seenAt, dirty = nil, true
	end
	wasLive = live
	if dirty and (not live or wasArmed and not armed or getTime() - savedAt > 3000) then
		local f = io.open("/LOGS/letzte_position.txt", "w")
		if f then
			io.write(f, string.format("%.6f,%.6f,%s,%.1f,%.1f,%s,%.1f,%s",
				lastLat, lastLon, lastWhen, speed, course, height and string.format("%.0f", height) or "", gap,
				base and string.format("%.0f", base) or ""))
			io.close(f)
		end
		dirty, savedAt = false, getTime()
	end
	wasArmed = armed
end

local function getTelemetryId(name)    
	field = getFieldInfo(name)
	if field then
		return field.id
	else
		return-1
	end
end

-- Initialization function
local function init_func()
    gpsLatLonId = getTelemetryId("GPS")
    gpsAltId  = getTelemetryId("Alt")
    chArmedId = getFieldInfo('ch5').id	
	gpssatId = getTelemetryId("Sats")
	--if Stats can't be read, try to read Tmp2 (number of satellites SBUS/FRSKY)
	if (gpssatId == -1) then gpssatId = getTelemetryId("Tmp2") end
	gpsHdgId = getTelemetryId("Hdg")
end

local function write_gps_file_header()
	local dt = getDateTime()		
	local timestamp = string.format(
	"%d-%02d-%02dT%02d:%02d:%02d",
	tonumber(dt.year), tonumber(dt.mon ), tonumber(dt.day),
	tonumber(dt.hour), tonumber(dt.min ), tonumber(dt.sec))
		
	io.write(log_file, "<?xml version='1.0' encoding='UTF-8'?>\n")
	io.write(log_file, "<gpx version='1.1' creator='EdgeTX Lua Script' xmlns='http://www.topografix.com/GPX/1/1'>\n")	
	io.write(log_file, string.format("<metadata><time>%s</time></metadata>\n", timestamp))
	io.write(log_file, string.format("<trk><name>Flight Log</name><trkseg>\n", timestamp))
end

local function write_gps_file_footer()
	io.write(log_file, "</trkseg></trk>\n</gpx>")
end

local function bg_func()
	armed = getValue(chArmedId) > 0
	
	if log_file == nil and armed then
		arm_time = getTime()
		
		local dt = getDateTime()		
		local timestamp = string.format(
		"%d-%02d-%02d_%02d_%02d_%02d",
		tonumber(dt.year), tonumber(dt.mon), tonumber(dt.day),
		tonumber(dt.hour), tonumber(dt.min), tonumber(dt.sec))
		
		gpx_path = string.format("/LOGS/gps_log_%s.gpx", timestamp)			
		log_file = io.open(gpx_path, "a")	
		waypoints_recorded = 0

		write_gps_file_header()
	end	
		
	if not armed and log_file ~= nil then
		if waypoints_recorded < 6 then -- no point in storing empty (or very small) logs
			io.close(log_file)
			del(gpx_path)	
		else
			write_gps_file_footer()
			io.close(log_file)
		end
		
		log_file = nil
		gpx_path = ""
		waypoints_recorded = 0	
	end
	
	local gpsLatLon = getValue(gpsLatLonId)
	keep_position(gpsLatLon)
	local altitude_new = getValue(gpsAltId)
	gpsHdg = getValue(gpsHdgId)

	gpsSATS = getValue(gpssatId)
	
	if string.len(gpsSATS) > 2 then		
		-- SBUS Example 1013: -> 1= GPS fix 0=lowest accuracy 13=13 active satellites
		--[	Sats / Tmp2 : GPS lock status, accuracy, home reset trigger, and number of satellites. Number is sent as ABCD detailed below. Typical minimum 
		--[	A : 1 = GPS fix, 2 = GPS home fix, 4 = home reset (numbers are additive)
		--[	B : GPS accuracy based on HDOP (0 = lowest to 9 = highest accuracy)
		--[	C : number of satellites locked (digit C & D are the number of locked satellites)
		--[ D : number of satellites locked (if 14 satellites are locked, C = 1 & D = 4)		
		gpsSATS = string.sub (gpsSATS, 3,6)		
	else
		--CROSSFIRE stores only the active GPS satellite
		gpsSATS = string.sub (gpsSATS, 0,3)		
	end	
	
	if armed
	and gpsLatLon ~= 0
	and (gpsLatLon.lat ~= latitude or gpsLatLon.lon ~= longitude or altitude_new ~= altitude) then	
		latitude = gpsLatLon.lat
		longitude = gpsLatLon.lon
		altitude = altitude_new
	
		local dt = getDateTime()
		local timestamp = string.format(
		"%d-%02d-%02dT%02d:%02d:%02d",
		tonumber(dt.year), tonumber(dt.mon), tonumber(dt.day),
		tonumber(dt.hour), tonumber(dt.min), tonumber(dt.sec))
					
		io.write(log_file, string.format(
		"<trkpt lat='%f' lon='%f'><ele>%f</ele><sat>%f</sat><magvar>%f</magvar><time>%s</time><extensions><speed>%.1f</speed></extensions></trkpt>\n", 
		latitude, longitude, altitude, gpsSATS, gpsHdg, timestamp, num("GSpd") / 3.6))
		
		waypoints_recorded = waypoints_recorded + 1
	end	
end

local function run_func()
    lcd.clear()
	
	lcd.drawText(5, 0, "GPS logger", MIDSIZE)
	lcd.drawText(5, 40, "GPS: " .. tostring(latitude) .. ", " .. tostring(longitude), 0)
	lcd.drawText(5, 50, string.format("altitude %f", altitude), 0)
	
    if armed then
        local elapsed_time = (getTime() - arm_time) / 100  -- seconds
		lcd.drawText(5, 20, string.format("REC (waypoints: %d)", waypoints_recorded), 0)
		lcd.drawText(5, 30, string.format("Time: %d sec", elapsed_time), 0)
    else
        lcd.drawText(5, 20, "IDLE", 0)
    end	
    
    return 0
end

return {run=run_func, init=init_func, background=bg_func}
