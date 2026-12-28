-- Bindings: the addon's own keys set from Settings, against a stand-in for the game's bindings (a
-- key does one thing, and an action lists its keys in the order they were bound), and the wait for
-- the player's key.
local T = ...
local eq, same = T.eq, T.same

local inCombat = false
T.env.InCombatLockdown = function() return inCombat end
local bound, order, saves, refused = {}, {}, 0, {}
local function drop(key)
    bound[key] = nil
    for i = #order, 1, -1 do
        if order[i] == key then
            table.remove(order, i)
        end
    end
end
T.env.SetBinding = function(key, action)
    if action and refused[key] then
        return false
    end
    drop(key)
    if action then
        bound[key] = action
        order[#order + 1] = key
    end
    return true
end
T.env.GetBindingKey = function(action)
    local keys = {}
    for _, key in ipairs(order) do
        if bound[key] == action then
            keys[#keys + 1] = key
        end
    end
    return keys[1], keys[2]
end
T.env.GetBindingAction = function(key) return bound[key] or "" end
T.env.GetBindingText = function(key) return (key:gsub("SHIFT%-", "Shift-")) end
T.env.GetCurrentBindingSet = function() return 2 end
T.env.SaveBindings = function(set)
    eq(set, 2, "bindings: saved to the set the player uses")
    saves = saves + 1
end
T.env.BINDING_NAME_SHEATHE = "Sheathe Weapon"

-- The frame that waits, and what the client's binding helpers do.
local frame
T.env.UIParent = {}
T.env.CreateFrame = function()
    frame = { scripts = {}, shown = true }
    function frame:SetScript(script, fn) self.scripts[script] = fn end
    function frame:Show() self.shown = true end
    function frame:Hide() self.shown = false end
    for _, name in ipairs({ "SetAllPoints", "SetFrameStrata", "EnableMouse", "EnableMouseWheel", "EnableKeyboard" }) do
        frame[name] = function() end
    end
    return frame
end
local shift, shots = false, 0
T.env.GetConvertedKeyOrButton = function(input) return input == "MiddleButton" and "BUTTON3" or input end
T.env.IsKeyPressIgnoredForBinding = function(key) return key == "LSHIFT" end
T.env.CreateKeyChordStringUsingMetaKeyState = function(key) return shift and "SHIFT-" .. key or key end
T.env.GetBindingFromClick = function(input) return input == "PRINTSCREEN" and "SCREENSHOT" or "" end
T.env.Screenshot = function() shots = shots + 1 end

local handlers = {}
local ns = {}
ns.On = function(event, fn) handlers[event] = fn end
ns.Off = function(event) handlers[event] = nil end
T.load("Lib/Bindings", ns)
local Bindings = ns.Bindings
local RING = "CLICK Ring:LeftButton"

local function keys()
    return { T.env.GetBindingKey(RING) }
end

eq(Bindings.Text(RING), nil, "text: nothing bound")
eq(Bindings.Set(RING, "SHIFT-F"), true, "set: a free key")
eq(Bindings.Text(RING), "Shift-F", "text: as the game writes it")
eq(saves, 1, "set: saved")

T.env.SetBinding("G", RING)
Bindings.Set(RING, "H")
same(keys(), { "H", "G" }, "set: in place of the first key, and the second stays")
eq(bound["SHIFT-F"], nil, "set: the old key is free")
Bindings.Set(RING, "G")
same(keys(), { "G" }, "set: the second key made the first")

T.env.SetBinding("Z", "SHEATHE")
T.env.SetBinding("Y", "UNNAMED")
eq(Bindings.UsedBy("Z", RING), "Sheathe Weapon", "used by: its name in Key Bindings")
eq(Bindings.UsedBy("Y", RING), "UNNAMED", "used by: one with no name")
eq(Bindings.UsedBy("G", RING), nil, "used by: not its own key")
eq(Bindings.UsedBy("X", RING), nil, "used by: a free key")
Bindings.Set(RING, "Z")
eq(bound.Z, RING, "set: takes a key something else had")

T.env.SetBinding("G", RING)
T.env.SetBinding("WHEEL", "SHEATHE")
refused.WHEEL = true
eq(Bindings.Set(RING, "WHEEL"), false, "set: a key the game refuses")
same(keys(), { "Z", "G" }, "set: both keys are back, in order")
refused.WHEEL = nil

eq(Bindings.Clear(RING), true, "clear: the first key")
same(keys(), { "G" }, "clear: the second is the first now")
Bindings.Clear(RING)
eq(Bindings.Clear(RING), false, "clear: nothing left")

-- The second of its two keys.
Bindings.Set(RING, "A", 2)
same(keys(), { "A" }, "second: alone, it's the first, as the game keeps them")
eq(Bindings.Set(RING, "SHIFT-B", 2), true, "second: set after the first")
same(keys(), { "A", "SHIFT-B" }, "second: the first stays")
eq(Bindings.Text(RING, 2), "Shift-B", "second: its text")
eq(Bindings.Text(RING), "A", "second: the first's is the first's")
Bindings.Set(RING, "C", 2)
same(keys(), { "A", "C" }, "second: changed")
eq(bound["SHIFT-B"], nil, "second: the old one is free")
Bindings.Set(RING, "B", 1)
same(keys(), { "B", "C" }, "second: stays as the first changes")
refused.WHEEL = true
eq(Bindings.Set(RING, "WHEEL", 2), false, "second: a key the game refuses")
same(keys(), { "B", "C" }, "second: both are back, in order")
eq(bound.WHEEL, "SHEATHE", "second: and so is what the key did")
refused.WHEEL = nil
eq(Bindings.Clear(RING, 2), true, "second: cleared")
same(keys(), { "B" }, "second: the first stays")
eq(Bindings.Clear(RING, 2), false, "second: nothing left there")
Bindings.Set(RING, "C", 2)
Bindings.Set(RING, "B", 2)
same(keys(), { "B" }, "second: the first key put there leaves only it")
Bindings.Clear(RING)

inCombat = true
saves = 0
eq(Bindings.Set(RING, "K"), false, "combat: nothing is set")
eq(bound.K, nil, "combat: nor bound")
eq(Bindings.Wait(RING, function() end, function() end), false, "combat: no wait starts")
eq(saves, 0, "combat: nothing saved")
inCombat = false

-- The wait.
local got, stops = {}, 0
local function wait(binding)
    return Bindings.Wait(binding or RING, function(key) got[#got + 1] = key end, function() stops = stops + 1 end)
end
eq(wait(), true, "wait: starts")
eq(Bindings.Waiting(), RING, "wait: for that binding")
eq(frame.shown, true, "wait: the frame takes the keys")
frame.scripts.OnKeyDown(frame, "PRINTSCREEN")
eq(shots, 1, "wait: the screenshot key takes a screenshot")
frame.scripts.OnKeyDown(frame, "LSHIFT")
eq(Bindings.Waiting(), RING, "wait: goes on after a modifier alone")
shift = true
frame.scripts.OnKeyDown(frame, "F")
shift = false
same(got, { "SHIFT-F" }, "wait: the key with its modifier")
eq(Bindings.Waiting(), nil, "wait: over")
eq(frame.shown, false, "wait: the frame lets the keys go")
eq(stops, 1, "wait: said it ended")
eq(bound["SHIFT-F"], nil, "wait: binds nothing by itself")

wait()
frame.scripts.OnMouseUp(frame, "MiddleButton")
wait()
frame.scripts.OnMouseWheel(frame, 1)
same(got, { "SHIFT-F", "BUTTON3", "MOUSEWHEELUP" }, "wait: mouse buttons and the wheel")
for _, cancel in ipairs({
    function() frame.scripts.OnKeyDown(frame, "ESCAPE") end,
    function() frame.scripts.OnMouseUp(frame, "LeftButton") end,
    function() frame.scripts.OnMouseUp(frame, "RightButton") end,
    function() handlers.PLAYER_REGEN_DISABLED() end,
    Bindings.Stop,
}) do
    wait()
    local before = stops
    cancel()
    eq(Bindings.Waiting(), nil, "wait: Escape, a click, combat, and Stop end it")
    eq(stops, before + 1, "wait: and say so once")
end
eq(#got, 3, "wait: with no key")
eq(handlers.PLAYER_REGEN_DISABLED, nil, "wait: combat isn't listened for after")
wait()
wait("OTHER")
eq(Bindings.Waiting(), "OTHER", "wait: another binding's takes over")
Bindings.Stop()

-- A box being typed in gives the keyboard up.
local cleared = 0
T.env.GetCurrentKeyBoardFocus = function()
    return { ClearFocus = function() cleared = cleared + 1 end }
end
wait()
eq(cleared, 1, "wait: the search box doesn't take the key")
T.env.GetCurrentKeyBoardFocus = nil
Bindings.Stop()

-- A click on a key button while another waits. Each click on one starts a wait for it, as Settings'
-- buttons do, or with the right button takes its key off.
local over -- the button under the mouse
local clicks = {}
local list = { over = true, IsMouseOver = function(self) return self.over end }
local function keyButton(name, binding, slot, off)
    local button = {
        IsVisible = function() return true end,
        IsEnabled = function() return not off end,
        IsMouseOver = function() return over == name end,
        Click = function(_, mouseButton)
            clicks[#clicks + 1] = name .. ":" .. mouseButton
            if mouseButton == "LeftButton" then
                Bindings.Wait(binding, function() end, function() end, slot)
            end
        end,
    }
    Bindings.AddButton(button, binding, slot, list)
    return button
end
local held = { keyButton("ring1", RING, 1), keyButton("ring2", RING, 2), keyButton("other", "OTHER"),
    keyButton("off", "OFF", 1, true) }
local function click(name, mouseButton)
    over = name
    clicks = {}
    frame.scripts.OnMouseUp(frame, mouseButton or "LeftButton")
    return clicks[1]
end
held[1]:Click("LeftButton")
eq(click("other"), "other:LeftButton", "click: on another key goes on to it")
eq(Bindings.Waiting(), "OTHER", "click: which waits now")
eq(click("ring2"), "ring2:LeftButton", "click: and on to a second key")
same({ Bindings.Waiting() }, { RING, 2 }, "click: waiting for the second")
eq(click("ring1"), "ring1:LeftButton", "click: from the second to the first of the same")
same({ Bindings.Waiting() }, { RING, 1 }, "click: waiting for the first")
eq(click("ring1"), nil, "click: on the one waiting only stops it")
eq(Bindings.Waiting(), nil, "click: so nothing waits")
held[1]:Click("LeftButton")
eq(click("ring1", "RightButton"), "ring1:RightButton", "click: a right click on it goes on to it too")
held[1]:Click("LeftButton")
eq(click("off"), nil, "click: not on one that's greyed out")
eq(Bindings.Waiting(), nil, "click: which stops the wait")
held[1]:Click("LeftButton")
list.over = false
eq(click("other"), nil, "click: nor on one scrolled out of sight")
Bindings.Stop()
