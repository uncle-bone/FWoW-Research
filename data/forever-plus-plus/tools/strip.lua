-- Takes the comments out of a copy of the addon, for the download: they're for whoever works on the
-- code, who has the repository, and they're much of the files' size. check.yml's package job runs
-- it, from the repo root:
--
--   lua5.1 tools/strip.lua ForeverPlusPlus package/ForeverPlusPlus
--
-- It reads each .lua file of the first folder and writes it without comments over the same file in
-- the second, a copy made before. Every newline stays, so a line number in a player's error is the
-- line in the repository. Each file is compiled before and after, line numbers included, and one
-- that doesn't come out the same stops the run, so what ships does exactly what was tested.
local Strip = {}

-- The end of a long bracket ("[[ ... ]]", "[==[ ... ]==]") opening at `at`, or nil for none there.
local function longEnd(text, at)
    local level = text:match("^%[(=*)%[", at)
    if not level then
        return nil
    end
    local _, last = text:find("]" .. level .. "]", at + #level + 2, true)
    return last or #text
end

-- The end of a quoted string opening at `at`: its closing quote, past any escaped one.
local function quoteEnd(text, at)
    local quote, i = text:sub(at, at), at + 1
    while i <= #text do
        local char = text:sub(i, i)
        if char == "\\" then
            i = i + 2
        elseif char == quote then
            return i
        else
            i = i + 1
        end
    end
    return #text
end

---A Lua file's text without its comments, every newline kept.
---@param text string
---@return string
function Strip.Text(text)
    local out, from, i = {}, 1, 1
    -- What's kept so far, up to `last`, then on from `after`.
    local function cut(last, after, instead)
        out[#out + 1] = text:sub(from, last)
        out[#out + 1] = instead
        from, i = after, after
    end
    while true do
        i = text:find("[%-%[\"']", i)
        if not i then
            break
        end
        local char = text:sub(i, i)
        if char == "-" then
            if text:sub(i + 1, i + 1) ~= "-" then
                i = i + 1
            else
                local last = longEnd(text, i + 2)
                if last then
                    -- A long comment can stand between two words: what's left keeps them apart.
                    local lines = text:sub(i, last):gsub("[^\n]", "")
                    cut(i - 1, last + 1, lines ~= "" and lines or " ")
                else
                    -- To the end of the line, with the spaces before it.
                    local stop = text:find("\r?\n", i) or #text + 1
                    local first = i
                    while first > from and text:find("^[ \t]", first - 1) do
                        first = first - 1
                    end
                    cut(first - 1, stop, "")
                end
            end
        elseif char == "[" then
            i = (longEnd(text, i) or i) + 1
        else
            i = quoteEnd(text, i) + 1
        end
    end
    out[#out + 1] = text:sub(from)
    return table.concat(out)
end

---Whether two texts compile to the same code, line numbers included.
---@param before string
---@param after string
---@return boolean same
---@return string? why the compiler's message when one doesn't compile
function Strip.Same(before, after)
    local a, whyA = loadstring(before, "=file")
    local b, whyB = loadstring(after, "=file")
    if not (a and b) then
        return false, whyA or whyB
    end
    return string.dump(a) == string.dump(b)
end

local function read(path)
    local file = assert(io.open(path, "rb"))
    local text = file:read("*a")
    file:close()
    return text
end

-- Every .lua file under a folder, as paths from it (cmd's dir on Windows, find elsewhere).
local function luaFiles(folder)
    local windows = package.config:sub(1, 1) == "\\"
    local pipe = assert(io.popen(windows and ('cd /d "' .. folder:gsub("/", "\\") .. '" && forfiles /s /m *.lua /c "cmd /c echo @relpath"')
        or ("cd '" .. folder .. "' && find . -name '*.lua'")))
    local files = {}
    for line in pipe:lines() do
        local path = line:gsub('["\r]', ""):gsub("\\", "/"):match("^%./(.+)$")
        files[#files + 1] = path
    end
    pipe:close()
    return files
end

local function main(from, to)
    if not (from and to) or from == to then
        io.stderr:write("usage: lua5.1 tools/strip.lua <addon folder> <a copy of it>\n")
        return 1
    end
    local files, was, now = luaFiles(from), 0, 0
    if #files == 0 then
        io.stderr:write("strip: no .lua files in " .. from .. "\n")
        return 1
    end
    for _, path in ipairs(files) do
        local before = read(from .. "/" .. path)
        local after = Strip.Text(before)
        local same, why = Strip.Same(before, after)
        if not same then
            io.stderr:write(("strip: %s isn't the same code without its comments%s\n"):format(path, why and ": " .. why or ""))
            return 1
        end
        -- Only over a file the copy has: a wrong second folder stops here.
        assert(read(to .. "/" .. path) == before, path .. " in " .. to .. " isn't a copy of " .. from .. "'s")
        local file = assert(io.open(to .. "/" .. path, "wb"))
        file:write(after)
        file:close()
        was, now = was + #before, now + #after
    end
    print(("strip: %d files, %d KB to %d KB"):format(#files, was / 1024, now / 1024))
    return 0
end

-- Run from the command line, not loaded by its spec.
if arg and arg[0] and arg[0]:gsub("\\", "/"):match("tools/strip%.lua$") then
    os.exit(main(arg[1], arg[2]))
end

return Strip
