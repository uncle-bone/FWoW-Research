-- Docs: what AGENTS.md says the docs hold, checked against the code, where README.md and the project
-- description list each module, and the click hints' format. A new Lib file with no row, a module
-- under the wrong tab, or a hint written another way, shows here instead of in a review.
local T = ...
local ns, eq = T.ns, T.eq

local agents = T.Read("AGENTS.md") or ""
local architecture = T.Read("docs/architecture.md") or ""

-- Every Lib file has a row in AGENTS.md's Lib tables (or is listed as generated there) and a
-- place in docs/architecture.md.
do
    local _, files = T.Toc()
    local unlisted, undescribed, count = {}, {}, 0
    for _, file in ipairs(files) do
        local name = file:gsub("\\", "/"):match("^Lib/([%w_]+%.lua)$")
        if name then
            count = count + 1
            local quoted = "`" .. name .. "`"
            if not agents:find(quoted, 1, true) then
                unlisted[#unlisted + 1] = name
            end
            if not architecture:find(quoted, 1, true) then
                undescribed[#undescribed + 1] = name
            end
        end
    end
    eq(count > 50, true, "docs: the TOC's Lib files are found (" .. count .. ")")
    eq(table.concat(unlisted, ", "), "", "docs: every Lib file is in AGENTS.md's Lib tables")
    eq(table.concat(undescribed, ", "), "", "docs: every Lib file is in docs/architecture.md")
end

-- README.md's table and docs/description.md list every module under its Settings tab, in the order
-- the tab lists them: Settings/Model.lua's ORDER, with each module's title and group as
-- tests/data/Snapshot.txt records them (the snapshot spec keeps that file true).
do
    local titles, groups = {}, {}
    for line in (T.Read("tests/data/Snapshot.txt") or ""):gmatch("[^\r\n]+") do
        local name, title, group = line:match("^module (%S+) | (.-) | (%S+) | ")
        if name and group ~= "nil" then
            titles[name], groups[name] = title, group
        end
    end
    local model = T.Read("ForeverPlusPlus/Settings/Model.lua") or ""
    local lists = model:match("\nlocal ORDER = {\n(.-)\n}\n") or ""
    local wanted, placed = {}, {}
    for _, group in ipairs({ "interface", "units", "items", "map", "quests", "chat", "character", "system", "tools" }) do
        wanted[#wanted + 1] = "[" .. ns.L["CATEGORY_" .. group:upper()] .. "]"
        for name in (lists:match("%f[%w]" .. group .. " = {(.-)}") or ""):gmatch('"([%w_]+)"') do
            wanted[#wanted + 1] = titles[name] or ("no module " .. name)
            placed[name] = group
        end
    end
    local misplaced = {}
    for name, group in pairs(groups) do
        if placed[name] ~= group then
            misplaced[#misplaced + 1] = name
        end
    end
    table.sort(misplaced)
    eq(table.concat(misplaced, ", "), "", "docs: every module is in its tab's list in Model.ORDER")

    local readme = {}
    local rows = (T.Read("README.md") or ""):gsub("\r", ""):match("\n| Module | What it does |\n(.-)\n\n") or ""
    for row in rows:gmatch("[^\n]+") do
        local heading, title = row:match("^| %*%*(.-)%*%* | |$"), row:match("^| ([^|*]-) | ")
        if heading or title then
            readme[#readme + 1] = heading and "[" .. heading .. "]" or title
        end
    end
    local described = {}
    local text = (T.Read("docs/description.md") or ""):gsub("\r", "")
    for line in (text:match("\n## Modules\n(.-)\n## ") or ""):gmatch("[^\n]+") do
        local heading, title = line:match("^### (.+)$"), line:match("^%- %*%*(.-)%*%*:")
        if heading or title then
            described[#described + 1] = heading and "[" .. heading .. "]" or title
        end
    end
    eq(table.concat(readme, ", "), table.concat(wanted, ", "),
        "docs: README.md lists the modules under the Settings tabs, in their order")
    eq(table.concat(described, ", "), table.concat(wanted, ", "),
        "docs: docs/description.md lists the modules under the Settings tabs, in their order")
end

-- A click hint is written as Blizzard's instruction lines are (AGENTS.md, "Click hints"): in
-- angle brackets, the keys and the click as separate words with no plus or hyphen, no full stop.
do
    -- What's wrong with one line of a hint, or nil.
    local function wrongLine(line)
        local inside = line:match("^<([^<>]*)>$")
        if not inside then
            return "has a line that isn't one hint in brackets"
        end
        if inside:find("%+") then
            return "has a plus"
        end
        if inside:lower():find("%-click") then
            return "hyphenates the click"
        end
        if inside:find("%.$") then
            return "ends with a full stop"
        end
        return nil
    end

    -- What's wrong with a hint, or nil: each of its lines is one click's hint.
    local function wrong(text)
        if not text:match("^<.*>$") then
            return nil -- not a hint
        end
        for line in (text .. "\n"):gmatch("(.-)\n") do
            local why = wrongLine(line)
            if why then
                return why
            end
        end
        return nil
    end

    local bad, hints = {}, 0
    for key, text in pairs(ns.L) do
        if type(text) == "string" and text:match("^<.*>$") then
            hints = hints + 1
            local why = wrong(text)
            if why then
                bad[#bad + 1] = key .. " " .. why
            end
        end
    end
    table.sort(bad)
    eq(hints > 3, true, "hints: the locale's hints are found (" .. hints .. ")")
    eq(table.concat(bad, ", "), "", "hints: every click hint is written as Blizzard's are")

    -- The check itself, on strings with known answers.
    eq(wrong("<Ctrl click to set a map pin>"), nil, "hints: the right form passes")
    eq(wrong("<Ctrl+click to set a map pin>"), "has a plus", "hints: a plus is caught")
    eq(wrong("<Shift right-click to forget>"), "hyphenates the click", "hints: a hyphen is caught")
    eq(wrong("<Click to open.>"), "ends with a full stop", "hints: a full stop is caught")
    eq(wrong("Ctrl+click an icon to set a map pin."), nil, "hints: prose isn't a hint")
    eq(wrong("<Drag to move it>\n<Right click to put it back>"), nil, "hints: one click to a line passes")
    eq(wrong("<Drag to move it> <Right click to put it back>"), "has a line that isn't one hint in brackets",
        "hints: two clicks on a line are caught")
end
