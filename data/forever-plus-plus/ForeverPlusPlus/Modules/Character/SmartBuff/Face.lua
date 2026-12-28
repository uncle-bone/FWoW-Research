-- Smart Buff's Reminder Button: what its options add to the face and when they hide it, apart from
-- the buff it shows (SmartBuff.lua, which is at Lua's 200 locals).
--
-- Action Button Feedback: the cooldown swipe an action button would show for what the button holds,
-- the global cooldown included, and the pressed look while it's clicked, or for a moment when the
-- macro or its key is used. The cooldown is the held spell's or item's own, as an action button's
-- is, since Forever's tables have no global cooldown spell (Mainline's 61304). A time that's secret
-- (in combat mostly) draws none.
--
-- Hide While Moving, Hide in Rest Areas, and Hide While Mounted keep the button away out of combat
-- only: a rage buff it holds for combat shows as ever, and the macro and key do the same as before.
local _, ns = ...

local IsMounted, UnitOnTaxi, UnitInVehicle, IsResting = IsMounted, UnitOnTaxi, UnitInVehicle, IsResting
local GetUnitSpeed, C_Spell, C_Container = GetUnitSpeed, C_Spell, C_Container

local internal = ns.modules.SmartBuff.internal

local Face = {}
internal.Face = Face

local PRESS_TIME = 0.15 -- seconds the pressed look stays after the macro or key
Face.FULL = internal.TEXT_FULL -- as wide as the text

local moving = false

---Notes that you started or stopped moving, or with nil reads it now.
---@param now? boolean
function Face.SeeMoving(now)
    if now == nil then
        local speed = GetUnitSpeed and GetUnitSpeed("player")
        now = ns.IsNumber(speed) and speed > 0
    end
    moving = now
end

---Whether an option hides the button out of combat now, with `choice` on it.
---@param db table Smart Buff's settings
---@param choice table? what it would show
---@return boolean
function Face.Held(db, choice)
    if db.smartBuffHideMoving and moving and choice and (choice.item or choice.buff == "campfire") then
        return true
    end
    if db.smartBuffHideResting and ns.IsTrue(IsResting and IsResting()) then
        return true
    end
    return db.smartBuffHideMounted and (ns.IsTrue(IsMounted()) or ns.IsTrue(UnitOnTaxi("player"))
        or ns.IsTrue(UnitInVehicle and UnitInVehicle("player"))) and true or false
end

---Sets one of the button's texts, cut off with "..." at Text Width.
---@param text table the FontString
---@param value string
---@param most number the option's value
---@return number width
function Face.SetText(text, value, most)
    text:SetWidth(0)
    text:SetText(value)
    local width = text:GetStringWidth()
    if most and most < Face.FULL and width > most then
        text:SetWidth(most)
        return most
    end
    return width
end

local function cooldownOf(choice)
    if choice.item then
        if C_Container and C_Container.GetItemCooldown then
            return C_Container.GetItemCooldown(choice.item)
        end
        return nil
    end
    local info = C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(choice.cast or choice.id)
    if type(info) == "table" then
        return info.startTime, info.duration
    end
    return nil
end

---Draws the cooldown of what a button shows, or none. The Cooldown frame is made the first time
---it's wanted: call it with `make` out of combat only.
---@param frame table the button, with its `face`
---@param on boolean the option
---@param choice table? what it shows
---@param make? boolean
function Face.DrawCooldown(frame, on, choice, make)
    local face = frame.face
    if not face.cooldown then
        if not (on and make) then
            return
        end
        face.cooldown = ns.Cooldowns.New(face, face.icon:GetWidth())
        face.cooldown:SetAllPoints(face.icon)
        face.cooldown:SetDrawEdge(false)
        face.cooldown:EnableMouse(false)
    end
    local start, duration
    if on and choice then
        start, duration = cooldownOf(choice)
    end
    if ns.IsNumber(start) and ns.IsNumber(duration) and start > 0 and duration > 0 then
        face.cooldown:SetCooldown(start, duration)
    else
        face.cooldown:Clear()
    end
end

---Gives the real button its pressed look, on its own clicks and through `Flash`.
---@param frame table the secure button
---@param module table Smart Buff's part
function Face.Watch(frame, module)
    local timer = ns.Frames.Timer(module)
    local function release()
        frame.face.style:SetPressed(false)
    end
    frame:HookScript("OnMouseDown", function(_, button)
        if module.db.smartBuffFeedback and button == "LeftButton" then
            timer:Cancel()
            frame.face.style:SetPressed(true)
        end
    end)
    frame:HookScript("OnMouseUp", release)
    frame:HookScript("OnHide", release)
    function Face.Flash()
        if module.db.smartBuffFeedback and frame:IsVisible() then
            frame.face.style:SetPressed(true)
            timer:Start(PRESS_TIME, release)
        end
    end
end

---The pressed look for a moment, as the macro or its key is used. Nothing without the button.
function Face.Flash() end
