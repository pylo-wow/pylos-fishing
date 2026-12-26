-- Offline check: every fm.Name that an addon file reads is defined somewhere (function fm.Name or fm.Name = ...).
-- The other tests stub the neighbour files, so a rename in one file that misses another passes there.
local repo = arg[1]
local files = {}
for name in io.popen('dir /b "' .. repo:gsub("/", "\\") .. '\\*.lua"'):lines() do files[#files + 1] = name end
assert(#files > 20, "found the addon files")

local used, defined = {}, {}
for _, name in ipairs(files) do
    local number = 0
    for line in io.open(repo .. "/" .. name):lines() do
        number = number + 1
        line = line:gsub("%-%-.*$", "") -- comments
        for field in line:gmatch("fm%.([%w_]+)") do used[field] = used[field] or (name .. ":" .. number) end
        local method = line:match("function%s+fm%.([%w_]+)")
        if method then defined[method] = true end
        local left = line:match("(fm%.[%w_]+[%w_%.,%s]-)=[^=]")
        if left then
            for field in left:gmatch("fm%.([%w_]+)") do defined[field] = true end
        end
    end
end

local missing = {}
for field, where in pairs(used) do
    if not defined[field] then missing[#missing + 1] = "fm." .. field .. " (first used at " .. where .. ")" end
end
table.sort(missing)
assert(#missing == 0, "used but never defined: " .. table.concat(missing, ", "))
-- the same for the members of the module tables: fm.rod.Held must be set in the file (or files) that owns fm.rod
local owners = { tally = "Tally", boxes = "Boxes", pad = "Gamepad", settings = "Options Settings", mode = "Mode", line = "Line", keys = "Keys", steps = "Steps", tuning = "Tuning", castBar = "Meter", arc = "Arc", barColors = "BarColors", castOptions = "CastOptions", rod = "Rod", skill = "Skill", supply = "Supplies", worth = "Worth", mapButton = "MapButton", news = "News" }
for module, file in pairs(owners) do
    local source = ""
    for part in file:gmatch("%a+") do
        local handle = assert(io.open(repo .. "/" .. part .. ".lua"))
        source = source .. handle:read("*a")
        handle:close()
    end
    for _, name in ipairs(files) do
        for line in io.lines(repo .. "/" .. name) do
            for member in line:gsub("%-%-.*$", ""):gmatch("fm%." .. module .. "%.([%w_]+)") do
                assert(source:find("%f[%w]" .. module .. "%." .. member .. "%s*[=(]"),
                    name .. " uses fm." .. module .. "." .. member .. ", which " .. file .. ".lua does not define")
            end
        end
    end
end
-- a global frame read by name (_G.PylosFishing...) is created under that name in some file
local all = {}
for _, name in ipairs(files) do
    local handle = assert(io.open(repo .. "/" .. name))
    all[#all + 1] = handle:read("*a")
    handle:close()
end
all = table.concat(all, "\n")
for frame in all:gmatch("_G%.(PylosFishing[%w_]+)") do
    assert(all:find('"' .. frame .. '"', 1, true), "no file creates the frame " .. frame)
end
print("contract ok: " .. #files .. " files")
