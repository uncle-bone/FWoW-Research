-- BagMoney: one hover over the coins of a bag's money, and the modules' lines in its tooltip.
local T = ...
local ns, eq, same = T.ns, T.eq, T.same

local made, lines, owner = {}, {}, nil

local function newFrame(level)
    local frame = { level = level, scripts = {}, shown = true }
    function frame:GetFrameLevel() return self.level end
    function frame:SetFrameLevel(value) self.level = value end
    function frame:SetPoint() end
    function frame:SetScript(name, fn) self.scripts[name] = fn end
    function frame:SetMouseMotionEnabled(on) self.motion = on end
    function frame:SetMouseClickEnabled(on) self.clicks = on end
    function frame:SetShown(on) self.shown = on end
    function frame:Hide() self.shown = false end
    return frame
end
CreateFrame = function(_, _, parent)
    local frame = newFrame(1)
    frame.parent = parent
    made[#made + 1] = frame
    return frame
end
GameTooltip = {
    SetOwner = function(_, frame) owner, lines = frame, {} end,
    IsOwned = function(_, frame) return owner == frame end,
    Show = function() end,
    Hide = function() owner = nil end,
}

local money = { GoldButton = newFrame(4), SilverButton = newFrame(4), CopperButton = newFrame(5) }
ContainerFrame1 = { MoneyFrame = money }
T.load("Lib/BagMoney", ns)
local SetLines = ns.BagMoney.SetLines

local function says(text)
    return function(short) lines[#lines + 1] = text .. (short and " short" or "") end
end
local bar, value = {}, {}

SetLines("ContainerFrame1", value, 2)
SetLines("ContainerFrameCombinedBags", bar, 1, says("bar"))
eq(#made, 0, "bagmoney: no frame with no lines, or for a bag this client doesn't have")

SetLines("ContainerFrame1", value, 2, says("value"))
SetLines("ContainerFrame1", bar, 1, says("bar"))
eq(#made, 1, "bagmoney: one frame for a bag, however many modules have lines")
local hover = made[1]
eq(hover.parent, money, "bagmoney: a child of the money")
same({ hover.level, hover.motion, hover.clicks, hover.shown }, { 6, true, false, true },
    "bagmoney: over every coin, for the mouse's motion and not its clicks")

hover.scripts.OnEnter(hover)
same(lines, { "bar", "value" }, "bagmoney: lines in their order, not the order they came in")
eq(owner, hover, "bagmoney: the tooltip is the whole money's, not a coin's")
hover.scripts.OnLeave(hover)
eq(owner, nil, "bagmoney: and closes with the mouse gone")
owner = money
hover.scripts.OnHide(hover)
eq(owner, money, "bagmoney: but never another frame's tooltip")

money.showTooltip = true
hover.scripts.OnEnter(hover)
same(lines, { "bar short", "value" }, "bagmoney: only the first lines are told the coins are cut short")

SetLines("ContainerFrame1", bar, 1, says("bar again"))
hover.scripts.OnEnter(hover)
same(lines, { "bar again short", "value" }, "bagmoney: a module's lines are replaced, not added twice")
SetLines("ContainerFrame1", bar, 1)
hover.scripts.OnEnter(hover)
same(lines, { "value short" }, "bagmoney: and taken out alone")
SetLines("ContainerFrame1", value, 2)
eq(hover.shown, false, "bagmoney: with none left the coins are Blizzard's alone")
SetLines("ContainerFrame1", value, 2, says("value"))
same({ #made, hover.shown }, { 1, true }, "bagmoney: and the same frame comes back")
