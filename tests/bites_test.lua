-- Offline check of Bites.lua: fish of the night, the day and one season; the line, the zone list.
local dir = arg[1]
local H = dofile(dir .. "/tests/harness.lua")
local fm = H.newFm()
local hour, cal = 3, { month = 12, monthDay = 20 }
GetGameTime = function() return hour, 0 end
C_DateAndTime = { GetCurrentCalendarTime = function() return cal end }
CALENDAR_FULLDATE_MONTH_NAMES = { "January", "February", "March", [9] = "September" }
fm.IsHidden = function() return false end
fm.ItemName = function(id) return ({ [13759] = "Raw Nightfin Snapper", [13760] = "Raw Sunscale Salmon", [13755] = "Raw Winter Squid" })[id] end
assert(loadfile(dir .. "/Bites.lua"))("PylosFishing", fm)
local b = fm.bites

local on, when = b.Now(13759); H.eq(on, true, "Nightfin at 3:00"); H.eq(when, "until 12:00", "until noon")
hour = 12; on, when = b.Now(13759); H.eq(on, false, "Nightfin at noon"); H.eq(when, "from 18:00", "from 18:00")
hour = 23; H.eq(b.Now(13759), true, "Nightfin at 23:00 (over midnight)")
hour = 3; on, when = b.Now(13760); H.eq(on, false, "Sunscale at 3:00"); H.eq(when, "from 6:00", "from 6:00")
hour = 6; on, when = b.Now(13760); H.eq(on, true, "Sunscale from 6:00"); H.eq(when, "until 0:00", "until midnight")
on, when = b.Now(13755); H.eq(on, true, "Winter Squid on 20 December"); H.eq(when, "until 20 March", "until 20 March")
on, when = b.Now(13756); H.eq(on, false, "Summer Bass in December"); H.eq(when, "from 20 March", "from 20 March")
cal = { month = 3, monthDay = 20 }; H.eq(b.Now(13756), true, "Summer Bass from 20 March"); H.eq(b.Now(13755), false, "Winter Squid gone then")
H.eq(b.Now(6291), nil, "a fish without a time")
assert(b.Line(13759):find("Bites now"), "line: bites now")
hour = 13; assert(b.Line(13759):find("Not biting now"), "line: not now")
-- the zone block: the timed fish caught in that zone
fm.JournalZoneItems = function(map) return map == 1 and { [13759] = true, [6291] = true, [13760] = true } or {} end
local lines = b.ForZone(1)
H.eq(#lines, 2, "two timed fish caught there")
assert(lines[1]:find("^Raw Nightfin Snapper: ") and lines[2]:find("^Raw Sunscale Salmon: "), "by name")
H.eq(b.ForZone(2), nil, "none in another zone")
print("bites ok")
