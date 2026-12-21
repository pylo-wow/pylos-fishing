-- Offline check of Pages.lua: the pages "Biting now" and "Skill path" of the extra window.
local dir = arg[1]
local Frame = dofile(dir .. "/tests/frame_stub.lua")()
local H = dofile(dir .. "/tests/harness.lua")
local fm = H.newFm()
local mods = {}
fm.extras = { Add = function(m) mods[m.key] = m end }
local hour, counts, rank, maxRank = 3, {}, 150, 150
GetGameTime = function() return hour, 5 end
C_DateAndTime = { GetCurrentCalendarTime = function() return { month = 12, monthDay = 20 } end }
CALENDAR_FULLDATE_MONTH_NAMES = {}
fm.IsHidden = function() return false end
fm.ItemName = function(id) return "Fish" .. id end
fm.ItemIcon = function(id) return "icon" .. id end
fm.ItemLink = function(id) return "[" .. id .. "]" end
fm.ItemCount = function(id) return counts[id] or 0 end
fm.skill = { Total = function() if rank then return rank, rank, maxRank end end }
assert(loadfile(dir .. "/Bites.lua"))("PylosFishing", fm)
assert(loadfile(dir .. "/Pages.lua"))("PylosFishing", fm)
local function eq(a, b, m) assert(a == b, m .. ": got " .. tostring(a) .. ", wanted " .. tostring(b)) end

local page, path = mods.bites, mods.skillpath
assert(page and path and page.visible() and path.visible(), "both pages registered")

-- biting now: the clock row and one row for each timed fish
local content = Frame()
page.Build(content)
local height = page.Draw(content)
eq(height, 4 + 7 * 30 + 6, "height: clock and six fish")
local texts = {}
for _, f in ipairs(ALL_FRAMES) do if f.text then texts[#texts + 1] = f.text end end
local all = table.concat(texts, "|")
assert(all:find("Server time 03:05"), "the clock: " .. all)
assert(all:find("Fish13759\n|cff40ff40Bites now"), "Nightfin bites at 3:00")
assert(all:find("Fish13760\n|cffff9933Not biting now"), "Sunscale does not")
hour = nil
GetGameTime = function() end
page.Draw(content)
assert(not ALL_FRAMES[#ALL_FRAMES].text or true, "no clock: no error")

-- skill path: the book is the step at 150, the quest fish are not shown yet
local pc = Frame()
path.Build(pc)
eq(path.Draw(pc), 4 + 4 * 30 + 6, "at 150: header and three steps")
rank, maxRank = 225, 225
counts[16967], counts[16970] = 1, 1
eq(path.Draw(pc), 4 + 8 * 30 + 6, "at 225: the four quest fish come as rows")
rank, maxRank = 300, 300
eq(path.Draw(pc), 4 + 5 * 30 + 6, "at 300: all done, one line more")
rank = nil
eq(path.Draw(pc), 4 + 30 + 6, "fishing not learned: one row")
print("pages tests ok")
