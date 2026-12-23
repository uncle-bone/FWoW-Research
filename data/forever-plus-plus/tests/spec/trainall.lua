-- Trainers' Train All: one purchase at a time, never the same row twice, until nothing is left.
local T = ...
local eq = T.eq
local c = T.Core()
local ns = c.ns
local rows, money, bought, inspected
local function reset(cash, ...)
    rows, money, bought, inspected = { ... }, cash, {}, nil
end
reset(0)
GetNumTrainerServices = function() return #rows end
GetTrainerServiceInfo = function(i) return rows[i][1], rows[i][2] end
GetTrainerServiceCost = function(i) return rows[i][3], false end
GetMoney = function() return money end
BuyTrainerService = function(i) bought[#bought + 1] = rows[i][1]; inspected = i end
C_Trainer = nil
ClassTrainerFrame, ClassTrainerTrainButton = {}, {}
local press
ns.Frames.Button = function(_, _, _, click)
    press = click
    return setmetatable({}, { __index = function() return function() end end })
end
ns.AddOns = { WhenLoaded = function(_, fn) fn() end, Cancel = function() end }
T.load("Locales/enUS/Character", ns)
ns.NewModule("Trainers", "", { enabled = true })
T.load("Modules/Character/Trainers/TrainAll", ns)
c.Login()
SlashCmdList.FOREVERPLUSPLUS("set Trainers enabled on")
SlashCmdList.FOREVERPLUSPLUS("set Trainers trainAll on")

-- The trainer's answer: the money goes first, with the old rows still up, then the list.
local function answer(opens)
    local row = rows[inspected]
    money = money - row[3]
    c.fire("PLAYER_MONEY")
    c.wait(0.2)
    row[2] = "used"
    if opens then
        for _, other in ipairs(rows) do
            if other[1] == opens then other[2] = "available" end
        end
    end
    c.fire("TRAINER_UPDATE")
    c.wait(0.2)
end

reset(100, { "A", "available", 10 }, { "B", "available", 10 }, { "C", "available", 10 },
    { "B 2", "unavailable", 10 }, { "Dear", "available", 500 })
press()
eq(#bought, 1, "train all: one at a time")
answer()
eq(table.concat(bought, ","), "A,B", "train all: not bought again on the money alone")
answer("B 2")
answer()
eq(table.concat(bought, ","), "A,B,C,B 2", "train all: what a purchase opens up is learned too")
answer()
eq(#bought, 4, "train all: stops at what you can't afford")
c.fire("TRAINER_UPDATE")
c.wait(1)
eq(#bought, 4, "train all: and stays stopped")

reset(100, { nil, "available", 10 }, { "B", "available", 10 })
press()
rows[1][1] = "A"
c.fire("PLAYER_MONEY")
c.fire("TRAINER_UPDATE")
c.wait(0.2)
eq(#bought + (inspected == 1 and 1 or 0), 1, "train all: a name that loads late isn't the trainer's answer")
answer()
eq(inspected, 2, "train all: and the next is bought once it has answered")
answer()

reset(100, { "A", "available", 10 }, { "B", "available", 10 })
press()
c.wait(4)
c.fire("TRAINER_UPDATE")
c.wait(1)
eq(#bought, 1, "train all: gives up with no answer")
