-- tools/strip.lua, which takes the comments out of the download: every file of the addon is the same
-- code without them, line numbers included, and what only looks like a comment stays.
local T = ...
local eq = T.eq
local Strip = assert(loadfile("tools/strip.lua"))()
local text = Strip.Text

eq(text("local a = 1 -- one\nlocal b = 2\n"), "local a = 1\nlocal b = 2\n", "strip: a comment after code, and its space")
eq(text("-- top\n    -- more\nlocal a\n"), "\n\nlocal a\n", "strip: whole lines leave their newline")
eq(text("a = 1 --[[ x\ny ]] b = 2"), "a = 1 \n b = 2", "strip: a long comment leaves its newlines")
eq(text("local--[[x]]a = 1"), "local a = 1", "strip: and keeps two words apart")
eq(text("a = 1 --[==[ ]] ]==] b = 2"), "a = 1   b = 2", "strip: a leveled long comment")
eq(text("a = 1 --[= not long\nb = 2"), "a = 1\nb = 2", "strip: one that isn't long after all")
eq(text('a = "-- no" .. \'--[[ no\' -- yes'), 'a = "-- no" .. \'--[[ no\'', "strip: not in a string")
eq(text('a = "\\"-- no" -- yes'), 'a = "\\"-- no"', "strip: nor after an escaped quote")
eq(text('a = "\\\\" -- "yes"'), 'a = "\\\\"', "strip: a string ending in a backslash")
eq(text("a = [[ -- no\n]] -- yes"), "a = [[ -- no\n]]", "strip: nor in a long string")
eq(text("a = b[c[1]] - -1 -- yes"), "a = b[c[1]] - -1", "strip: brackets and minuses that open nothing")
eq(text("a = 1 -- last"), "a = 1", "strip: no newline at the end")
eq(text("a = 1 -- x\r\nb = 2"), "a = 1\r\nb = 2", "strip: Windows line endings stay")
eq(Strip.Same("a = 1\nb = 2", "a = 1 b = 2"), false, "strip: a line lost isn't the same")
eq(Strip.Same("a = 1", "a = "), false, "strip: nor what doesn't compile")

local changed, comments, before, after = {}, 0, 0, 0
for _, path in ipairs(T.LuaFiles()) do
    local whole = T.Read(path)
    local stripped = text(whole)
    if not Strip.Same(whole, stripped) then
        changed[#changed + 1] = path
    end
    before, after = before + #whole, after + #stripped
    comments = comments + (stripped:match("\n%s*%-%- %a") and 1 or 0)
end
eq(table.concat(changed, ", "), "", "strip: every file is the same code without its comments")
eq(comments, 0, "strip: and has none left")
eq(after < before, true, "strip: and the addon is smaller")
