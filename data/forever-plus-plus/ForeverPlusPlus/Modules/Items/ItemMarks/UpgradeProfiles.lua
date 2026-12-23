-- Named weights belong to a character, as do its equipment sets. The original tree weights
-- remain account-wide. Editing a named profile never changes the tree used by the public API.
local _, ns = ...

local ipairs, pairs, type, remove = ipairs, pairs, type, table.remove
local Equipment, ItemStats, L = ns.Equipment, ns.ItemStats, ns.L
local module = ns.modules.ItemMarks.partsByKey.upgradeArrows
local internal = module.internal

---@return table[]
function internal.NamedProfiles()
    return module.db.gearProfiles.named or {}
end

---@param record table
---@param text string
---@return string? error
function internal.NameProfile(record, text)
    local name = ns.Profiles.CleanName(text)
    if name == "" then
        return L.PROFILES_NAME_EMPTY
    end
    local lower = ns.Text.Lower(name)
    if lower == ns.Text.Lower(L.UPGRADEARROWS_PRIMARY) then
        return string.format(L.PROFILES_NAME_TAKEN, name)
    end
    for _, other in ipairs(internal.NamedProfiles()) do
        if other ~= record and ns.Text.Lower(other.name) == lower then
            return string.format(L.PROFILES_NAME_TAKEN, name)
        end
    end
    record.name = name
end

-- Copy overrides, including explicit zeroes. A new scale starts with the tree defaults.
---@param source table
---@param name string
---@param copy boolean
---@return table? record
---@return string? error
function internal.NewProfile(source, name, copy)
    local record = { index = source.index, bear = source.bear, weights = {} }
    local err = internal.NameProfile(record, name)
    if err then
        return nil, err
    end
    if copy then
        local saved = source.custom and source.custom.weights or module.db.weights[source.key]
        for key, value in pairs(saved or {}) do
            record.weights[key] = value
        end
    end
    local data = module.db.gearProfiles
    data.named = data.named or {}
    data.named[#data.named + 1] = record
    return record
end

---@param record table
function internal.DeleteProfile(record)
    local list = internal.NamedProfiles()
    for i, other in ipairs(list) do
        if other == record then
            remove(list, i)
            if record.enabled then
                internal.ComparisonsChanged()
            end
            return
        end
    end
end

---@param scale table
---@return table
function internal.Comparison(scale)
    return scale.custom or module.db.gearProfiles[scale.key] or {}
end

---@param scale table
---@param value number|string|nil
function internal.SetComparison(scale, value)
    local record = internal.Comparison(scale)
    record.compare = value -- nil for worn, "best" for best worn, or an equipment set ID
    if not scale.custom then
        module.db.gearProfiles[scale.key] = record
    end
    if not scale.custom or scale.custom.enabled then
        internal.ComparisonsChanged()
    end
end

---@param primary table
---@return table[]
function internal.ActiveProfiles(primary)
    local list = { primary }
    for _, record in ipairs(internal.NamedProfiles()) do
        if record.enabled then
            list[#list + 1] = internal.Profile(primary.class, record.index, record.bear, record)
        end
    end
    for _, scale in ipairs(list) do
        -- Keep the mode and its cache together until the queued settings refresh.
        scale.compare = internal.Comparison(scale).compare
        scale.gear, scale.missing, scale.hitDelta = nil, nil, nil
        scale.results = {}
    end
    return list
end

---@param scale table
---@param info table
---@return number
function internal.Score(scale, info)
    return ItemStats.Score(ItemStats.Slotted(info.stats, info.slot), scale.weights)
end

-- Keep the best two rings and trinkets, even when a ring changes fingers. Count two copies
-- only if they were worn together. Keep hands as one legal pair (including a two-hander).
---@param scale table
---@param worn table
---@param best table
---@param waiting table
---@return table? missing
function internal.RememberGear(scale, worn, best, waiting)
    local missing = {}
    local function score(link, slot)
        if not link then
            return 0
        end
        local info, id = ItemStats.Get(link)
        if info then
            return internal.Score(scale, info)
        end
        if id then
            waiting[id] = true
        end
        missing[slot] = id or true
    end
    for slot = 1, 18 do
        if slot == 16 then
            local a, b = score(worn[16], 16), score(worn[17], 17)
            local c, d = score(best[16], 16), score(best[17], 17)
            if a and b and c and d and (a + b > c + d or not best[16] and not best[17]) then
                best[16], best[17] = worn[16], worn[17]
            end
        elseif slot ~= 4 and slot ~= 17 and worn[slot] then
            local link = worn[slot]
            local value = score(link, slot)
            if slot >= 11 and slot <= 14 then
                local first = slot <= 12 and 11 or 13
                local second = first + 1
                local key = Equipment.ItemKey(link)
                local duplicate = key == Equipment.ItemKey(best[first]) or key == Equipment.ItemKey(best[second])
                local both = slot == second and key == Equipment.ItemKey(worn[first])
                if not duplicate or both then
                    local a, b = score(best[first], first), score(best[second], second)
                    if value and a and b then
                        local weak = (not best[first] or best[second] and a < b) and first or second
                        if not best[weak] or value > (weak == first and a or b) then
                            best[weak] = link
                        end
                    end
                end
            else
                local previous = score(best[slot], slot)
                if value and previous and (not best[slot] or value > previous) then
                    best[slot] = link
                end
            end
        end
    end
    return next(missing) and missing or nil
end

-- Read each baseline once per refresh. Unresolved set slots must never look like empty ones.
---@param scale table
---@param waiting table
---@param sets table
function internal.ReadGear(scale, waiting, sets)
    local id = scale.compare
    scale.gear, scale.missing, scale.hitDelta = nil, nil, nil
    if id == "best" then
        local record = internal.Comparison(scale)
        sets.worn = sets.worn or Equipment.UsualGear()
        record.best = record.best or {}
        scale.missing = internal.RememberGear(scale, sets.worn, record.best, waiting)
        scale.gear = record.best
    elseif type(id) == "number" then
        -- Several profiles may share one set. Only walk the bags once for it.
        local cached = sets[id]
        if not cached then
            cached = { Equipment.SetGear(id, sets.scan) }
            sets[id] = cached
        end
        scale.gear, scale.missing = cached[1], cached[2]
        for _, id in pairs(scale.missing or {}) do
            if type(id) == "number" then
                waiting[id] = true
            end
        end
    end
end

-- The character sheet already counts the worn hit. Replace just the gear contribution.
---@param scale table
---@param key string
---@param waiting table
---@return number?
function internal.GearHit(scale, key, waiting)
    if scale.hitDelta ~= nil then
        return scale.hitDelta
    end
    local delta = 0
    for slot = 1, 18 do
        local worn, other = Equipment.Worn(slot), scale.gear[slot]
        if worn ~= other and not (scale.missing and scale.missing[slot]) then
            for sign, link in pairs({ [-1] = worn, [1] = other }) do
                local info, id = ItemStats.Get(link)
                if not info then
                    if id then
                        waiting[id] = true
                    end
                    return nil
                end
                delta = delta + sign * (info.stats[key] or 0)
            end
        end
    end
    scale.hitDelta = delta
    return delta
end
