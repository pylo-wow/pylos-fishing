-- The English text is the key; what Locales/deDE.lua does not have shows in English.
local _, fm = ...

fm.translations = {} -- fm.translations.deDE = { ["English text"] = "Deutscher Text" }

local language = GetLocale and GetLocale() == "deDE" and "deDE" or "enUS"

function fm.Language() return language end

function fm.L(text)
    local list = fm.translations[language]
    return list and list[text] or text
end

-- a text with %s and %d places
function fm.LF(text, ...)
    return string.format(fm.L(text), ...)
end
