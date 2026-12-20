-- Offline check: the German texts (Locales/deDE.lua) belong to texts in the code, keep their %s and %d places, and
-- every text given to L(...) or LF(...) has a German one. Also the language choice itself (Locale.lua).
local repo = arg[1]
local function read(path) local f = assert(io.open(path, "rb")); local s = f:read("*a"); f:close(); return s end

-- the string literals of a Lua file: { text as written (escapes kept), name of the call it is the first argument of }
local function literals(src)
    local out, i, n = {}, 1, #src
    while i <= n do
        local c = src:sub(i, i)
        if src:sub(i, i + 1) == "--" then
            if src:sub(i + 2, i + 3) == "[[" then i = (src:find("]]", i + 4, true) or n) + 2
            else i = src:find("\n", i, true) or n + 1 end
        elseif c == '"' or c == "'" then
            local j, buf = i + 1, {}
            while j <= n do
                local d = src:sub(j, j)
                if d == "\\" then buf[#buf + 1] = src:sub(j, j + 1); j = j + 2
                elseif d == c then break
                else buf[#buf + 1] = d; j = j + 1 end
            end
            local call = src:sub(1, i - 1):match("([%w_.:]+)%(%s*$")
            out[#out + 1] = { text = table.concat(buf), call = call }
            i = j + 1
        elseif src:sub(i, i + 1) == "[[" then i = (src:find("]]", i + 2, true) or n) + 2
        else i = i + 1 end
    end
    return out
end

local files = {}
for name in io.popen('dir /b "' .. repo:gsub("/", "\\") .. '\\*.lua"'):lines() do files[#files + 1] = name end

local inCode, called = {}, {}
for _, name in ipairs(files) do
    if name ~= "Locale.lua" then
        for _, l in ipairs(literals(read(repo .. "/" .. name))) do
            inCode[l.text] = true
            if l.call == "L" or l.call == "LF" or l.call == "fm.L" or l.call == "fm.LF" then called[l.text] = name end
        end
    end
end

-- the German file: key and text as written
local de = {}
do
    local src = read(repo .. "/Locales/deDE.lua")
    local list = literals(src) -- key, text, key, text, ...
    assert(#list % 2 == 0, "pairs")
    for i = 1, #list, 2 do de[#de + 1] = { key = list[i].text, text = list[i + 1].text } end
end
assert(#de > 300, "found the German texts: " .. #de)

local function places(s) local t = {} for p in s:gmatch("%%[%d%.]*[sdfg]") do t[#t + 1] = p end return table.concat(t, " ") end
local seen, bad = {}, {}
for _, e in ipairs(de) do
    if seen[e.key] then bad[#bad + 1] = "twice: " .. e.key end
    seen[e.key] = true
    if not inCode[e.key] then bad[#bad + 1] = "no such text in the code: " .. e.key end
    if places(e.key) ~= places(e.text) then bad[#bad + 1] = "places differ: " .. e.key end
end
for text, name in pairs(called) do
    if not seen[text] and text:find("%a%a") then bad[#bad + 1] = "no German text (" .. name .. "): " .. text end
end
table.sort(bad)
assert(#bad == 0, "German texts:\n" .. table.concat(bad, "\n"))

-- the language: the client's, or the choice
local fm = {}
GetLocale = function() return "deDE" end
assert(loadfile(repo .. "/Locale.lua"))("PylosFishing", fm)
fm.translations.deDE = { ["Yes"] = "Ja", ["%d caught"] = "%d gefangen" }
assert(fm.Language() == "deDE" and fm.L("Yes") == "Ja" and fm.L("Unknown") == "Unknown", "client language")
fm.db = { language = "en" }; fm.ResetLanguage()
assert(fm.Language() == "enUS" and fm.L("Yes") == "Yes", "English chosen")
fm.db.language = "de"; fm.ResetLanguage()
assert(fm.LF("%d caught", 3) == "3 gefangen", "format")
GetLocale = function() return "frFR" end
fm.db.language = "auto"; fm.ResetLanguage()
assert(fm.Language() == "enUS", "other languages show English")
print("locale ok: " .. #de .. " German texts")

-- the real German file, through the real Locale.lua
local real = {}
GetLocale = function() return "deDE" end
assert(loadfile(repo .. "/Locale.lua"))("PylosFishing", real)
assert(loadfile(repo .. "/Locales/deDE.lua"))("PylosFishing", real)
assert(real.L("Collection") == "Sammlung" and real.LF("%d caught", 4) == "4 gefangen", "German file loaded")
assert(real.L("A text nobody translated") == "A text nobody translated", "untranslated stays English")
