-- Mislead (SPWI607 / MISLEAD.SPL) runtime tether, LOS check, warning pulse, and replace-on-recast.
-- * Pure decision logic (CBMMSL.isoDistance, CBMMSL.evaluateTether) runs under Lua 5.3 and LuaJIT 2.1.
-- * When EEex is present, MISLEAD.SPL calls CBMMISLD via opcode 402 on each new Mislead double:
--   1. Replaces any older living Mislead double (stat 139 == 1) owned by the same caster, leaving
--      Project Image (stat 139 == 2), Simulacrum (stat 139 == 3), and other casters' clones intact.
--   2. Tracks numeric object IDs only (never caching CGameSprite userdata across ticks/reloads).
--   3. Enforces a 45-ft (720 px isometric) tether, same-area check (m_pArea pointer), and line of
--      sight (walls/closed doors) with a 1-round (90-tick) grace window.
--   4. Pulses a red warning (opcode 61) ONLY when the caster is a party member, never revealing
--      invisible enemy mages.
--   5. Gently steers hostile AI clones (e.g. SCS dw#mislm) back toward their caster starting at
--      36 ft or lost LOS so random walks do not self-destruct Mislead or wander off into Fog of War.
-- LuaJIT 2.1 and Lua 5.3 compatible.

CBMMSL = CBMMSL or {}
local M = CBMMSL

M.ISO_Y_SCALE = 4 / 3
M.WARN_DIST_PX = 35 * 16         -- 560 px (35 ft.)
M.MAX_DIST_PX = 45 * 16          -- 720 px (45 ft.)
M.AI_PULLBACK_DIST_PX = 36 * 16  -- 576 px (36 ft.)
M.LOS_QUERY_RADIUS = 750
M.LOS_GRACE_TICKS = 90           -- 6 seconds (1 round) at 15 ticks/sec
M.CHECK_INTERVAL_TICKS = 5
M.WARN_PULSE_INTERVAL_TICKS = 15
M.AI_PULLBACK_INTERVAL_TICKS = 30
M.SETTLE_TIMEOUT_TICKS = 45
M.PUPPET_MISLEAD = 1
M.DEAD_STATE_MASK = 0xFC0
M.RED_PULSE_COLOR = 0x1414dc00
M.RED_PULSE_SPEED = 0x00190000

function M.isoDistance(x1, y1, x2, y2)
    local dx = (x2 or 0) - (x1 or 0)
    local dy = ((y2 or 0) - (y1 or 0)) * M.ISO_Y_SCALE
    return math.sqrt(dx * dx + dy * dy)
end

-- Pure decision helper for Mislead tether evaluation.
-- state = {
--   nowTick = int,
--   sameArea = bool,
--   casterAlive = bool,
--   cloneX = number, cloneY = number,
--   casterX = number, casterY = number,
--   hasLOS = bool,
--   isParty = bool,
--   isHostileAI = bool,
--   noLosSinceTick = int or nil,
--   lastPulseTick = int or nil,
--   lastPullbackTick = int or nil,
-- }
function M.evaluateTether(state)
    if not state or not state.casterAlive or not state.sameArea then
        return {
            action = "break",
            reason = "area",
            distPx = 0,
            noLosSinceTick = nil,
            warnPulse = false,
            pullback = false,
        }
    end

    local distPx = M.isoDistance(state.cloneX, state.cloneY, state.casterX, state.casterY)
    if distPx > M.MAX_DIST_PX then
        return {
            action = "break",
            reason = "range",
            distPx = distPx,
            noLosSinceTick = nil,
            warnPulse = false,
            pullback = false,
        }
    end

    local nowTick = state.nowTick or 0
    local noLosSince = nil
    if not state.hasLOS then
        noLosSince = state.noLosSinceTick
        if noLosSince == nil then
            noLosSince = nowTick
        end
        if (nowTick - noLosSince) >= M.LOS_GRACE_TICKS then
            return {
                action = "break",
                reason = "los",
                distPx = distPx,
                noLosSinceTick = noLosSince,
                warnPulse = false,
                pullback = false,
            }
        end
    end

    local warnPulse = false
    if state.isParty and (distPx >= M.WARN_DIST_PX or (not state.hasLOS)) then
        if state.lastPulseTick == nil or (nowTick - state.lastPulseTick) >= M.WARN_PULSE_INTERVAL_TICKS then
            warnPulse = true
        end
    end

    local pullback = false
    if (not state.isParty) and state.isHostileAI and (distPx >= M.AI_PULLBACK_DIST_PX or (not state.hasLOS)) then
        if state.lastPullbackTick == nil or (nowTick - state.lastPullbackTick) >= M.AI_PULLBACK_INTERVAL_TICKS then
            pullback = true
        end
    end

    return {
        action = "ok",
        reason = nil,
        distPx = distPx,
        noLosSinceTick = noLosSince,
        warnPulse = warnPulse,
        pullback = pullback,
    }
end

if not (EEex_GameObject_Get and EEex_GameObject_ApplyEffect and EEex_Sprite_GetStat
        and (EEex_Opcode_AddDeferredListsResolvedListener or EEex_Opcode_AddListsResolvedListener)) then
    return
end

M.tracked = M.tracked or {}
M.byOwner = M.byOwner or {}
M.broken = M.broken or {}
M._diagSeen = M._diagSeen or {}

local function logOnce(key, msg)
    if M._diagSeen[key] then return end
    M._diagSeen[key] = true
    print("chriz-bg-magic: mislead: " .. tostring(msg))
end

local function band(a, b)
    if EEex_BAnd then return EEex_BAnd(a, b) end
    a = math.floor(a) % 4294967296
    b = math.floor(b) % 4294967296
    local r, p = 0, 1
    while a > 0 or b > 0 do
        if (a % 2 == 1) and (b % 2 == 1) then r = r + p end
        a = math.floor(a / 2)
        b = math.floor(b / 2)
        p = p * 2
    end
    return r
end

local function getGameTime()
    local ok, ticks = pcall(function()
        return EngineGlobals.g_pBaldurChitin.m_pObjectGame.m_worldTime.m_gameTime
    end)
    if ok and type(ticks) == "number" then
        return ticks
    end
    return nil
end

local function getAreaPtr(sprite)
    if not sprite then return nil end
    local ok, area = pcall(function() return sprite.m_pArea end)
    if not ok or not area then return nil end
    if EEex_UDToPtr then
        local okPtr, ptr = pcall(EEex_UDToPtr, area)
        if okPtr and ptr and ptr ~= 0 then
            return ptr
        end
        return nil
    end
    return area
end

local function sameArea(a, b)
    local pa = getAreaPtr(a)
    local pb = getAreaPtr(b)
    return pa ~= nil and pb ~= nil and pa == pb
end

local function isPartyMember(sprite)
    if not sprite or not EEex_Sprite_GetPortraitIndex then return false end
    local ok, idx = pcall(EEex_Sprite_GetPortraitIndex, sprite)
    return ok and type(idx) == "number" and idx >= 0
end

local function isHostileAI(sprite)
    if not sprite then return false end
    local ok, ea = pcall(function() return sprite.m_typeAI.m_EnemyAlly end)
    return ok and type(ea) == "number" and ea >= 200
end

local function isAlive(sprite)
    if not sprite then return false end
    local stateVal = nil
    if EEex_Sprite_GetState then
        local ok, s = pcall(EEex_Sprite_GetState, sprite)
        if ok and type(s) == "number" then stateVal = s end
    end
    if stateVal == nil then
        local ok, s = pcall(function() return sprite.m_baseStats.m_stateFlags end)
        if ok and type(s) == "number" then stateVal = s end
    end
    if stateVal ~= nil and band(stateVal, M.DEAD_STATE_MASK) ~= 0 then
        return false
    end
    local okHP, hp = pcall(function() return sprite.m_baseStats.m_hitPoints end)
    if okHP and type(hp) == "number" and hp <= 0 then
        return false
    end
    return true
end

local function isSpriteObject(obj)
    if not obj then return false end
    if EEex_GameObject_IsSprite then
        local ok, res = pcall(EEex_GameObject_IsSprite, obj, false)
        return ok and res and true or false
    end
    return true
end

local function getAnyoneObject()
    if M._anyoneObj ~= nil then
        return M._anyoneObj ~= false and M._anyoneObj or nil
    end
    if EEex_Object_ParseString then
        local ok, obj = pcall(EEex_Object_ParseString, "[ANYONE]")
        if ok and obj then
            M._anyoneObj = obj
            return obj
        end
    end
    M._anyoneObj = false
    return nil
end

-- Check searchmap Line-of-Sight between clone and caster (walls/closed doors only; ignores blindness).
local function checkLineOfSight(clone, casterId)
    local okArea, area = pcall(function() return clone.m_pArea end)
    if not okArea or not area then return false end
    local okPos, pos = pcall(function() return clone.m_pos end)
    if not okPos or not pos then return false end
    local cx = math.floor((pos.x or 0) + 0.5)
    local cy = math.floor((pos.y or 0) + 0.5)
    local found = false
    local function visit(other)
        if not found and other ~= nil and other.m_id == casterId then
            found = true
        end
    end
    local anyone = getAnyoneObject()
    if anyone and EEex_Area_ForAllOfTypeInRange then
        -- Always pass numeric 1, 0 (never Lua booleans) for LOS and non-sprite flags.
        EEex_Area_ForAllOfTypeInRange(area, cx, cy, anyone, M.LOS_QUERY_RADIUS, visit, 1, 0)
        return found
    end
    if EEex_Area_ForAllOfTypeStringInRange then
        EEex_Area_ForAllOfTypeStringInRange(area, cx, cy, "[ANYONE]", M.LOS_QUERY_RADIUS, visit, 1, 0)
        return found
    end
    logOnce("no-los-api", "EEex_Area_ForAllOfTypeInRange unavailable; assuming LOS intact.")
    return true
end

local function applyDestroy(clone)
    local id = clone.m_id
    EEex_GameObject_ApplyEffect(clone, {
        effectID = 168,
        durationType = 1,
        sourceID = id,
        sourceTarget = id,
    })
end

local function applyRedPulse(sprite)
    local id = sprite.m_id
    EEex_GameObject_ApplyEffect(sprite, {
        effectID = 61,
        effectAmount = M.RED_PULSE_COLOR,
        dwFlags = M.RED_PULSE_SPEED,
        durationType = 1,
        sourceID = id,
        sourceTarget = id,
    })
end

local function stripMisleadFromCaster(caster)
    local id = caster.m_id
    EEex_GameObject_ApplyEffect(caster, {
        effectID = 321,
        dwFlags = 2,
        res = "SPWI607",
        durationType = 1,
        sourceID = id,
        sourceTarget = id,
    })
    EEex_GameObject_ApplyEffect(caster, {
        effectID = 321,
        dwFlags = 2,
        res = "DW#MISLD",
        durationType = 1,
        sourceID = id,
        sourceTarget = id,
    })
    EEex_GameObject_ApplyEffect(caster, {
        effectID = 136,
        durationType = 1,
        sourceID = id,
        sourceTarget = id,
    })
end

local REASON_TEXT = {
    range = "beyond 45 ft.",
    los = "line of sight lost",
    area = "left area",
}

local function notifyBreak(caster, reason)
    if type(Infinity_DisplayString) ~= "function" then return end
    local name = "Caster"
    if EEex_Sprite_GetName then
        local ok, n = pcall(EEex_Sprite_GetName, caster)
        if ok and type(n) == "string" and n ~= "" then
            name = n
        end
    end
    local reasonStr = REASON_TEXT[reason] or tostring(reason)
    pcall(Infinity_DisplayString, name .. ": Mislead ended (" .. reasonStr .. ").")
end

local function clearTracked(cloneId, ownerId)
    local rec = M.tracked[cloneId]
    if ownerId == nil and rec then
        ownerId = rec.ownerId
    end
    M.tracked[cloneId] = nil
    if ownerId ~= nil and M.byOwner[ownerId] == cloneId then
        M.byOwner[ownerId] = nil
    end
end

local function hasDistinctAreas(a, b)
    local pa = getAreaPtr(a)
    local pb = getAreaPtr(b)
    return pa ~= nil and pb ~= nil and pa ~= pb
end

local function breakMislead(clone, caster, reason)
    local cloneId = clone.m_id
    if M.broken[cloneId] then return end
    M.broken[cloneId] = true
    clearTracked(cloneId, caster and caster.m_id or nil)
    applyDestroy(clone)
    if caster and isAlive(caster) then
        stripMisleadFromCaster(caster)
        if isPartyMember(caster) then
            notifyBreak(caster, reason)
        end
    end
end

local function isMisleadDoubleOf(sprite, ownerId, excludeId)
    if not sprite or not isSpriteObject(sprite) then return false end
    local id = sprite.m_id
    if id == nil or id == excludeId then return false end
    local okParent, parent = pcall(function() return sprite.m_nCopyParent end)
    if not okParent or parent ~= ownerId then return false end
    local okType, puppetType = pcall(EEex_Sprite_GetStat, sprite, 139)
    if not okType or puppetType ~= M.PUPPET_MISLEAD then return false end
    return true
end

local function purgePreviousMislead(newClone, ownerId)
    local newId = newClone.m_id
    local purged = {}

    local function maybePurge(obj)
        if not obj or not isSpriteObject(obj) then return end
        local oid = obj.m_id
        if purged[oid] or M.broken[oid] then return end
        if isMisleadDoubleOf(obj, ownerId, newId) then
            purged[oid] = true
            M.broken[oid] = true
            clearTracked(oid, ownerId)
            applyDestroy(obj)
        end
    end

    local okArea, area = pcall(function() return newClone.m_pArea end)
    if okArea and area and EEex_Utility_IterateCPtrList then
        for _, listField in ipairs({ "m_lVertSort", "m_lVertSortBack" }) do
            local okList, list = pcall(function() return area[listField] end)
            if okList and list then
                EEex_Utility_IterateCPtrList(list, function(entry)
                    local obj = nil
                    if type(entry) == "number" then
                        obj = EEex_GameObject_Get(entry)
                    else
                        obj = entry
                    end
                    maybePurge(obj)
                end)
            end
        end
    end

    -- Also sweep any tracked IDs for this owner in case an older double sat in another list/area.
    local staleIds = {}
    for oid, rec in pairs(M.tracked) do
        if oid ~= newId and not purged[oid] and rec.ownerId == ownerId then
            staleIds[#staleIds + 1] = oid
        end
    end
    for _, oid in ipairs(staleIds) do
        local obj = EEex_GameObject_Get(oid)
        if obj then
            maybePurge(obj)
        else
            clearTracked(oid, ownerId)
        end
    end
end

local function settleClone(clone, rec)
    local okParent, parent = pcall(function() return clone.m_nCopyParent end)
    if not okParent or type(parent) ~= "number" or parent < 0 then
        return false
    end
    local okType, puppetType = pcall(EEex_Sprite_GetStat, clone, 139)
    if not okType or puppetType ~= M.PUPPET_MISLEAD then
        return false
    end
    rec.settled = true
    rec.ownerId = parent
    local okMs, ms = pcall(function() return clone.m_nModalState end)
    if okMs and type(ms) == "number" and ms ~= 0 then
        pcall(function() clone.m_nModalState = 0 end)
        local caster = EEex_GameObject_Get(parent)
        if caster and isPartyMember(caster) and EEex_Action_QueueResponseStringOnAIBase then
            pcall(EEex_Action_QueueResponseStringOnAIBase, "ClearActions(Myself)", clone)
        end
    end
    purgePreviousMislead(clone, parent)
    M.byOwner[parent] = clone.m_id
    return true
end

local function checkCasterArea(caster)
    local ownerId = caster.m_id
    local cloneId = M.byOwner[ownerId]
    if cloneId == nil then return end
    if M.broken[cloneId] then
        clearTracked(cloneId, ownerId)
        return
    end
    local clone = EEex_GameObject_Get(cloneId)
    if not clone or not isAlive(clone) then
        clearTracked(cloneId, ownerId)
        return
    end
    if hasDistinctAreas(clone, caster) then
        breakMislead(clone, caster, "area")
    end
end

local function queuePullback(clone, casterX, casterY)
    if not EEex_Action_QueueResponseStringOnAIBase then return end
    local cmd = string.format("ClearActions(Myself)\nMoveToPoint([%d.%d])", math.floor(casterX), math.floor(casterY))
    pcall(EEex_Action_QueueResponseStringOnAIBase, cmd, clone)
end

local function processClone(clone)
    if not clone then return end
    local cloneId = clone.m_id
    if cloneId == nil then return end

    if M.broken[cloneId] then
        clearTracked(cloneId, nil)
        return
    end

    local rec = M.tracked[cloneId]
    if not rec then
        if M.byOwner[cloneId] ~= nil then
            checkCasterArea(clone)
        end
        -- Fast O(1) guard: normal sprites and non-clones exit without reading stats.
        local okParent, parent = pcall(function() return clone.m_nCopyParent end)
        if not okParent or type(parent) ~= "number" or parent < 0 then
            return
        end
        local okType, puppetType = pcall(EEex_Sprite_GetStat, clone, 139)
        if not okType or puppetType ~= M.PUPPET_MISLEAD then
            return
        end
        local now = getGameTime()
        if now == nil then return end
        rec = {
            bornTick = now,
            settled = false,
            ownerId = nil,
            lastCheckTick = nil,
            noLosSinceTick = nil,
            lastPulseTick = nil,
            lastPullbackTick = nil,
        }
        M.tracked[cloneId] = rec
        settleClone(clone, rec)
    end

    if not isAlive(clone) then
        clearTracked(cloneId, rec.ownerId)
        return
    end

    local nowTick = getGameTime()
    if nowTick == nil then return end

    if not rec.settled then
        if not settleClone(clone, rec) then
            if (nowTick - (rec.bornTick or nowTick)) > M.SETTLE_TIMEOUT_TICKS then
                clearTracked(cloneId, rec.ownerId)
            end
            return
        end
    end

    if rec.lastCheckTick ~= nil then
        if nowTick == rec.lastCheckTick then
            return
        end
        if nowTick < rec.lastCheckTick then
            rec.lastCheckTick = nowTick
            rec.noLosSinceTick = nil
            rec.lastPulseTick = nil
            rec.lastPullbackTick = nil
            return
        end
        if (nowTick - rec.lastCheckTick) < M.CHECK_INTERVAL_TICKS then
            return
        end
    end
    rec.lastCheckTick = nowTick

    local ownerId = rec.ownerId
    local caster = ownerId ~= nil and EEex_GameObject_Get(ownerId) or nil
    local casterAlive = caster ~= nil and isAlive(caster)
    local inSameArea = casterAlive and sameArea(clone, caster)

    local clonePos, casterPos = nil, nil
    local distPx = 0
    local hasLOS = false
    if inSameArea then
        local okCP, cp = pcall(function() return clone.m_pos end)
        local okMP, mp = pcall(function() return caster.m_pos end)
        if not okCP or not cp or not okMP or not mp then
            return
        end
        clonePos = cp
        casterPos = mp
        distPx = M.isoDistance(clonePos.x, clonePos.y, casterPos.x, casterPos.y)
        if distPx <= M.MAX_DIST_PX then
            hasLOS = checkLineOfSight(clone, ownerId)
        end
    end

    local party = casterAlive and isPartyMember(caster) or false
    local hostile = casterAlive and (not party) and isHostileAI(caster) or false

    local decision = M.evaluateTether({
        nowTick = nowTick,
        sameArea = inSameArea,
        casterAlive = casterAlive,
        cloneX = clonePos and clonePos.x or 0,
        cloneY = clonePos and clonePos.y or 0,
        casterX = casterPos and casterPos.x or 0,
        casterY = casterPos and casterPos.y or 0,
        hasLOS = hasLOS,
        isParty = party,
        isHostileAI = hostile,
        noLosSinceTick = rec.noLosSinceTick,
        lastPulseTick = rec.lastPulseTick,
        lastPullbackTick = rec.lastPullbackTick,
    })

    rec.noLosSinceTick = decision.noLosSinceTick

    if decision.action == "break" then
        breakMislead(clone, caster, decision.reason)
        return
    end

    if decision.warnPulse then
        rec.lastPulseTick = nowTick
        applyRedPulse(caster)
        applyRedPulse(clone)
    end

    if decision.pullback then
        rec.lastPullbackTick = nowTick
        queuePullback(clone, casterPos.x, casterPos.y)
    end
end

-- Opcode 402 entry point (uppercase global, max 8 chars). Called from MISLEAD.SPL on the new double.
function CBMMISLD(effect, sprite)
    if effect then effect.m_done = 1 end
    local ok, err = pcall(function()
        if not sprite or sprite.m_id == nil then return end
        local now = getGameTime()
        if now == nil then return end
        local rec = {
            bornTick = now,
            settled = false,
            ownerId = nil,
            lastCheckTick = nil,
            noLosSinceTick = nil,
            lastPulseTick = nil,
            lastPullbackTick = nil,
        }
        M.tracked[sprite.m_id] = rec
        settleClone(sprite, rec)
    end)
    if not ok then
        logOnce("cbmmisld:" .. tostring(err), "CBMMISLD error: " .. tostring(err))
    end
end

if not M._registered then
    M._registered = true
    local addListener = EEex_Opcode_AddDeferredListsResolvedListener or EEex_Opcode_AddListsResolvedListener
    addListener(function(sprite)
        local ok, err = pcall(processClone, sprite)
        if not ok then
            logOnce("tick:" .. tostring(err), "listener error: " .. tostring(err))
        end
    end)
    if EEex_GameState_AddDestroyedListener then
        EEex_GameState_AddDestroyedListener(function()
            M.tracked = {}
            M.byOwner = {}
            M.broken = {}
            M._diagSeen = {}
            M._anyoneObj = nil
        end)
    end
end
