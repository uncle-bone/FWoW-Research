-- Core: a module whose parts change several of Blizzard's frames (`module.frames`, a part's
-- `toggle.frames`). Each part has one setting for all of its frames, and any frame can have its own
-- instead: what's made at login, what each reads, turning a part on and off for one frame, and what a
-- reset, a preset, and a profile give.
local T = ...
local eq, same = T.eq, T.same

local c = T.Core()
local core = c.ns
core.Print = function() end
core.Presets.Register("dev", { title = "Dev" })

local bars = core.NewModule("Bars", "test", { enabled = true })
bars.frames = { { "player", "Player" }, { "target", "Target" }, { "pet", "Pet" } }

local heard = {}
local function part(toggle, defaults, options)
    local made = bars:NewPart(toggle, defaults)
    made:AddOptions(options)
    function made:OnEnable() heard[#heard + 1] = self.key .. " on" end
    function made:OnDisable() heard[#heard + 1] = self.key .. " off" end
    function made:OnOptionChanged(key) heard[#heard + 1] = self.key .. " " .. key end
    return made
end
local function took()
    local list = heard
    heard = {}
    return list
end

local tall = part({ key = "tall", name = "Tall", frames = { player = true, target = true } }, { tall = false,
    size = 100, wide = false, width = 5, corner = "a", once = 1 }, {
    { key = "size", name = "Size", min = 50, max = 200, step = 10, added = "2.0.0" },
    { key = "wide", name = "Wide", slider = "width", shown = function(db) return db.size > 60 end },
    { key = "width", name = "Width", min = 1, max = 9, step = 1, requires = "wide" },
    { key = "corner", name = "Corner", choices = { { "a", "A" }, { "b", "B" } }, frames = { target = true },
        conflicts = { { key = "wide", text = "No.", when = function(db) return db.wide end } } },
    { key = "once", name = "Once", min = 1, max = 2, step = 1, frames = false },
})
tall.presets = { dev = { options = { size = 150, size_target = 80 } } }
local color = part({ key = "color", name = "Color", frames = { player = true, target = true, pet = false } },
    { shade = "x" }, { { key = "shade", name = "Shade", choices = { { "x", "X" }, { "y", "Y" } } } })
local lone = part({ key = "lone", name = "Lone", frames = { player = true } }, { lone = false, mana = 1 },
    { { key = "mana", name = "Mana", min = 1, max = 5, step = 1 } })

c.Login()

local function option(key)
    for _, each in ipairs(bars.options) do
        if each.key == key then
            return each
        end
    end
end

-- What login makes ---------------------------------------------------------------------------------
eq(option("tall_player") ~= nil and option("tall_target") ~= nil, true, "frames: a part's checkbox for each of its frames")
eq(option("tall_pet"), nil, "frames: none for a frame it doesn't cover")
eq(option("lone_player") == nil and option("mana_player") == nil, true, "frames: none for a part of one frame")
eq(option("size_target").follows, "size", "frames: an option's value for a frame says what it follows")
eq(option("size_target").part, "tall", "frames: it's the part's")
eq(option("size_target").added, nil, "frames: it isn't marked NEW: the option is")
eq(option("wide_target").slider, "width_target", "frames: its slider is the frame's")
eq(option("width_target").requires, "wide_target", "frames: it's under the frame's own checkbox")
eq(option("corner_player"), nil, "frames: an option of one frame has none for another")
eq(option("corner_target").conflicts[1].key, "wide_target", "frames: its conflict is with the frame's own")
eq(option("once_target"), nil, "frames: one that can't differ has none")

-- What a frame reads -------------------------------------------------------------------------------
same(took(), { "color on" }, "frames: only what's on starts")
eq(tall:For("target").size, 100, "frames: a frame reads the default")
core.SetOption("Bars", "size", 120)
eq(tall:For("target").size, 120, "frames: then what's set for all frames")
core.SetOption("Bars", "size_target", 60)
eq(tall:For("target").size, 60, "frames: then its own")
eq(tall:For("player").size, 120, "frames: the others don't change")
eq(tall:For("target").once, 1, "frames: an option with no value for frames reads the one there is")
eq(lone:For("player").mana, 1, "frames: and so does a part of one frame")
eq(core.BaseValue(bars, "size_target"), 120, "frames: a reset gives what all frames have")
eq(option("wide_target").shown(bars.db), false, "frames: `shown` is asked about the frame's own settings")
eq(option("wide").shown(bars.db), true, "frames: and about all frames' for the option itself")
core.SetOption("Bars", "wide_target", true)
eq(option("corner_target").conflicts[1].when(bars.db), true, "frames: and so is a conflict")
eq(option("corner").conflicts[1].when(bars.db), false, "frames: each with its own")
core.ResetOption("Bars", "size_target")
eq(tall:For("target").size, 120, "frames: a reset follows all frames again")
core.ResetOption("Bars", "size")
core.SetOption("Bars", "size_target", 100)
core.SetOption("Bars", "size", 110)
eq(tall:For("target").size, 100, "frames: a frame's own value stays, even one that was the same")
core.ResetOption("Bars", "size_target")
core.ResetOption("Bars", "size")
core.ResetOption("Bars", "wide_target")

-- On and off ---------------------------------------------------------------------------------------
local function on(part_)
    local list = {}
    for _, frame in ipairs(bars.frames) do
        if part_:Covers(frame[1]) then
            list[#list + 1] = frame[1]
        end
    end
    return table.concat(list, " ")
end
eq(on(color), "player target", "frames: a part is on for the frames it starts on")
eq(on(tall), "", "frames: a part that's off is on for none")
took()
core.SetOption("Bars", "tall", true)
eq(on(tall), "player target", "frames: on, it's on for all of its frames")
core.SetOption("Bars", "tall_player", false)
eq(on(tall), "target", "frames: and off for one that's unticked")
same(took(), { "tall on", "tall tall_player" }, "frames: the part hears of it")
eq(core.PartOn(bars, "tall", "player"), false, "frames: PartOn says so for a frame")
eq(core.PartOn(bars, "tall", "pet"), false, "frames: never for one it doesn't cover")
eq(core.OptionOn(bars, option("size_player")), false, "frames: that frame's options are greyed out")
eq(core.OptionOn(bars, option("tall_player")), true, "frames: its checkbox isn't")
eq(core.OptionOn(bars, option("size_target")), true, "frames: nor are the other frame's")
core.SetOption("Bars", "tall_target", false)
eq(core.PartOn(bars, "tall"), false, "frames: off for the last frame is off")
same(took(), { "tall off" }, "frames: it hears only that it's off")
core.SetOption("Bars", "tall_target", true)
eq(on(tall), "target", "frames: ticked for one frame while it's off, it's on for that one alone")
same(took(), { "tall on" }, "frames: it hears only that it's on")
core.SetOption("Bars", "tall_player", true)
eq(on(tall), "player target", "frames: and for another beside it")
core.SetOption("Bars", "tall", false)
core.SetOption("Bars", "tall", true)
eq(on(tall), "player target", "frames: off and on again, it's as it was")
took()
core.SetOption("Bars", "size_target", 70)
same(took(), { "tall size" }, "frames: a frame's value changing is the option changing, to the part")
bars.db.tall_player, bars.db.tall_target, bars.db.tall = false, false, false
core.SetOption("Bars", "tall", true)
eq(on(tall), "player target", "frames: saved as on for no frame, it goes on for the ones it starts on")

-- A checkbox in Settings ---------------------------------------------------------------------------
local switch = core.PartControl(bars, "color", "target")
eq(switch.IsOn(), true, "frames: a frame's switch is on")
switch.Set(false)
eq(on(color), "player", "frames: and turns the part off there")
eq(core.PartControl(bars, "color").IsOn(), true, "frames: the part's own stays on")
eq(core.PartControl(bars, "lone", "player"), core.PartControl(bars, "lone"), "frames: a part of one frame has one switch")
core.SetOption("Bars", "tall", false)
core.SetEnabled("Bars", false)
for _, key in ipairs({ "color", "color_player", "color_target", "tall", "tall_player", "tall_target" }) do
    bars.db[key] = nil
end
core.PartControl(bars, "color", "target").Set(true)
eq(on(color), "target", "frames: with the module off, a frame's box starts the part for that frame alone")
core.SetEnabled("Bars", false)
bars.db.color, bars.db.color_player, bars.db.color_target = true, true, false
core.PartControl(bars, "color", "target").Set(true)
eq(on(color), "player target", "frames: but one the player had on comes back as they had it, with the frame")

-- Presets and profiles -----------------------------------------------------------------------------
core.Store.SetPreset(core.db, nil, "dev")
core.ResetOption("Bars", "size_target")
eq(tall:For("player").size, 150, "frames: a preset's value for all frames")
eq(tall:For("target").size, 80, "frames: and its own for one")
core.SetOption("Bars", "size", 110)
eq(tall:For("target").size, 80, "frames: which all frames' choice leaves alone")
core.Store.SetPreset(core.db, nil, nil)
eq(tall:For("target").size, 110, "frames: gone with the preset")
eq(core.Store.IsSet(core.db, nil, "Bars", "size"), true, "frames: a choice is told from what's read without one")
eq(core.Store.IsSet(core.db, nil, "Bars", "size_target"), false, "frames: a frame that follows has none")

-- /fpp ---------------------------------------------------------------------------------------------
-- A frame's own by its key, and a part's checkbox for a frame as Settings shows it: off with its part.
core.SetEnabled("Bars", true)
for _, key in ipairs({ "tall_player", "tall_target", "size", "size_target" }) do
    core.ResetOption("Bars", key)
end
core.SetOption("Bars", "tall", false)
local said
core.Print = function(text) said = text end
local fpp = SlashCmdList.FOREVERPLUSPLUS
fpp("set Bars size_target 70")
eq(bars.db.size_target == 70 and bars.db.size, 100, "frames: /fpp set gives one frame its own")
fpp("toggle Bars tall_target")
eq(core.PartOn(bars, "tall", "target") and not core.PartOn(bars, "tall", "player"), true,
    "frames: /fpp toggle turns a part that's off on for one frame alone")
eq(said:find("on", 1, true) ~= nil, true, "frames: and says so")
fpp("toggle Bars tall_target")
eq(core.PartOn(bars, "tall"), false, "frames: and off again with its last frame")
eq(said:find("off", 1, true) ~= nil, true, "frames: and says that, whatever is saved for the next time")
