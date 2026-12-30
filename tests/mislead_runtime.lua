-- Offline runtime tests for M_CBMMSL.lua (Lua 5.3 and LuaJIT 2.1).
return function(src)
    local checks = 0
    local function ok(cond, msg)
        checks = checks + 1
        assert(cond, "FAIL[" .. checks .. "]: " .. tostring(msg))
    end

    local function loadChunk(code, name)
        if setfenv then
            local fn = assert(loadstring(code, name))
            local env = setmetatable({}, { __index = _G })
            setfenv(fn, env)
            return fn, env
        else
            local env = setmetatable({}, { __index = _G })
            return assert(load(code, name, "t", env)), env
        end
    end

    -- 1. Pure decision tests (no EEex globals present).
    do
        local fn, env = loadChunk(src, "M_CBMMSL.lua")
        fn()
        local M = env.CBMMSL
        ok(M ~= nil, "CBMMSL exposed without EEex")
        ok(M.evaluateTether ~= nil, "evaluateTether exposed")
        ok(M.CBMMISLD == nil and env.CBMMISLD == nil, "no EEex handler without EEex")

        ok(math.abs(M.isoDistance(0, 0, 560, 0) - 560) < 1e-6, "iso horizontal 560")
        ok(math.abs(M.isoDistance(0, 0, 0, 420) - 560) < 1e-6, "iso vertical 420 -> 560")

        local d = M.evaluateTether({
            nowTick = 100, sameArea = true, casterAlive = true,
            cloneX = 0, cloneY = 0, casterX = 559, casterY = 0,
            hasLOS = true, isParty = true, isHostileAI = false,
        })
        ok(d.action == "ok" and not d.warnPulse and not d.pullback, "under 35ft no warn")

        d = M.evaluateTether({
            nowTick = 100, sameArea = true, casterAlive = true,
            cloneX = 0, cloneY = 0, casterX = 0, casterY = 420,
            hasLOS = true, isParty = true, isHostileAI = false,
        })
        ok(d.action == "ok" and d.warnPulse and not d.pullback, "isometric vertical 35ft warns party")

        d = M.evaluateTether({
            nowTick = 105, sameArea = true, casterAlive = true,
            cloneX = 0, cloneY = 0, casterX = 600, casterY = 0,
            hasLOS = true, isParty = true, isHostileAI = false,
            lastPulseTick = 100,
        })
        ok(d.action == "ok" and not d.warnPulse, "pulse throttled within 15 ticks")

        d = M.evaluateTether({
            nowTick = 115, sameArea = true, casterAlive = true,
            cloneX = 0, cloneY = 0, casterX = 600, casterY = 0,
            hasLOS = true, isParty = true, isHostileAI = false,
            lastPulseTick = 100,
        })
        ok(d.action == "ok" and d.warnPulse, "pulse fires again at 15 ticks")

        d = M.evaluateTether({
            nowTick = 100, sameArea = true, casterAlive = true,
            cloneX = 0, cloneY = 0, casterX = 721, casterY = 0,
            hasLOS = true, isParty = true, isHostileAI = false,
        })
        ok(d.action == "break" and d.reason == "range", "beyond 45ft breaks range")

        d = M.evaluateTether({
            nowTick = 100, sameArea = false, casterAlive = true,
            cloneX = 0, cloneY = 0, casterX = 10, casterY = 0,
            hasLOS = true, isParty = true, isHostileAI = false,
        })
        ok(d.action == "break" and d.reason == "area", "different area breaks immediately")

        d = M.evaluateTether({
            nowTick = 100, sameArea = true, casterAlive = false,
            cloneX = 0, cloneY = 0, casterX = 10, casterY = 0,
            hasLOS = true, isParty = true, isHostileAI = false,
        })
        ok(d.action == "break" and d.reason == "area", "dead caster breaks immediately")

        d = M.evaluateTether({
            nowTick = 100, sameArea = true, casterAlive = true,
            cloneX = 0, cloneY = 0, casterX = 100, casterY = 0,
            hasLOS = false, isParty = true, isHostileAI = false,
        })
        ok(d.action == "ok" and d.noLosSinceTick == 100 and d.warnPulse, "LOS loss starts timer and warns party")

        d = M.evaluateTether({
            nowTick = 189, sameArea = true, casterAlive = true,
            cloneX = 0, cloneY = 0, casterX = 100, casterY = 0,
            hasLOS = false, isParty = true, isHostileAI = false,
            noLosSinceTick = 100, lastPulseTick = 180,
        })
        ok(d.action == "ok" and d.noLosSinceTick == 100, "LOS grace holds at 89 ticks")

        d = M.evaluateTether({
            nowTick = 190, sameArea = true, casterAlive = true,
            cloneX = 0, cloneY = 0, casterX = 100, casterY = 0,
            hasLOS = false, isParty = true, isHostileAI = false,
            noLosSinceTick = 100, lastPulseTick = 180,
        })
        ok(d.action == "break" and d.reason == "los", "LOS loss breaks at 90 ticks")

        d = M.evaluateTether({
            nowTick = 150, sameArea = true, casterAlive = true,
            cloneX = 0, cloneY = 0, casterX = 100, casterY = 0,
            hasLOS = true, isParty = true, isHostileAI = false,
            noLosSinceTick = 100,
        })
        ok(d.action == "ok" and d.noLosSinceTick == nil, "regaining LOS resets timer")

        d = M.evaluateTether({
            nowTick = 100, sameArea = true, casterAlive = true,
            cloneX = 0, cloneY = 0, casterX = 576, casterY = 0,
            hasLOS = true, isParty = false, isHostileAI = true,
        })
        ok(d.action == "ok" and not d.warnPulse and d.pullback, "hostile AI pulls back at 36ft without pulse")

        d = M.evaluateTether({
            nowTick = 120, sameArea = true, casterAlive = true,
            cloneX = 0, cloneY = 0, casterX = 600, casterY = 0,
            hasLOS = true, isParty = false, isHostileAI = true,
            lastPullbackTick = 100,
        })
        ok(d.action == "ok" and not d.warnPulse and not d.pullback, "hostile AI pullback throttled within 30 ticks")
    end

    -- 2. Full mocked-EEex runtime tests.
    do
        local nowTick = 1000
        local objects = {}
        local applied = {}
        local queued = {}
        local messages = {}
        local area1 = { name = "AR01", ptr = 0x1001, m_lVertSort = {}, m_lVertSortBack = {} }
        local area2 = { name = "AR02", ptr = 0x2002, m_lVertSort = {}, m_lVertSortBack = {} }
        local losVisible = {}
        local losFlagChecks = {}
        local listeners = {}
        local destroyedListeners = {}
        local anyoneToken = { tag = "ANYONE" }

        local function makeSprite(id, opts)
            opts = opts or {}
            local s = {
                m_id = id,
                m_name = opts.name or ("Sprite" .. id),
                m_pArea = opts.area or area1,
                m_pos = { x = opts.x or 0, y = opts.y or 0 },
                m_nCopyParent = opts.parent ~= nil and opts.parent or -1,
                m_typeAI = { m_EnemyAlly = opts.ea or 2 },
                m_baseStats = { m_hitPoints = opts.hp or 50, m_stateFlags = opts.state or 0 },
                m_nModalState = opts.modalState or 0,
                _portrait = opts.portrait ~= nil and opts.portrait or -1,
                _puppetType = opts.puppetType or 0,
            }
            objects[id] = s
            return s
        end

        local env = {
            EngineGlobals = {
                g_pBaldurChitin = {
                    m_pObjectGame = {
                        m_worldTime = { m_gameTime = nowTick },
                    },
                },
            },
            EEex_GameObject_Get = function(id) return objects[id] end,
            EEex_GameObject_IsSprite = function(obj, _) return obj and obj.m_id ~= nil end,
            EEex_GameObject_ApplyEffect = function(sprite, eff)
                applied[#applied + 1] = { id = sprite.m_id, eff = eff }
                if eff.effectID == 168 then
                    sprite.m_baseStats.m_hitPoints = 0
                    sprite.m_baseStats.m_stateFlags = 0x800
                end
            end,
            EEex_Sprite_GetStat = function(sprite, stat)
                if stat == 139 then return sprite._puppetType or 0 end
                return 0
            end,
            EEex_Sprite_GetState = function(sprite) return sprite.m_baseStats.m_stateFlags or 0 end,
            EEex_Sprite_GetPortraitIndex = function(sprite) return sprite._portrait end,
            EEex_Sprite_GetName = function(sprite) return sprite.m_name end,
            EEex_UDToPtr = function(ud) return ud and ud.ptr or 0 end,
            EEex_Utility_IterateCPtrList = function(list, fn)
                for i = 1, #list do fn(list[i]) end
            end,
            EEex_Object_ParseString = function(str)
                assert(str == "[ANYONE]")
                return anyoneToken
            end,
            EEex_Area_ForAllOfTypeInRange = function(area, x, y, aiObj, range, fn, los, nonSprites)
                losFlagChecks[#losFlagChecks + 1] = { type(los), los, type(nonSprites), nonSprites, aiObj == anyoneToken, range }
                local visible = losVisible[area]
                if visible then
                    for _, id in ipairs(visible) do
                        fn(objects[id])
                    end
                end
            end,
            EEex_Action_QueueResponseStringOnAIBase = function(cmd, sprite)
                queued[#queued + 1] = { id = sprite.m_id, cmd = cmd }
            end,
            EEex_Opcode_AddDeferredListsResolvedListener = function(fn)
                listeners[#listeners + 1] = fn
            end,
            EEex_GameState_AddDestroyedListener = function(fn)
                destroyedListeners[#destroyedListeners + 1] = fn
            end,
            Infinity_DisplayString = function(line)
                messages[#messages + 1] = line
            end,
        }
        setmetatable(env, { __index = _G })

        local function setTime(t)
            nowTick = t
            env.EngineGlobals.g_pBaldurChitin.m_pObjectGame.m_worldTime.m_gameTime = t
        end

        local function resetLogs()
            applied = {}
            queued = {}
            messages = {}
            losFlagChecks = {}
        end

        local function hasEffect(id, opcode, res)
            for _, item in ipairs(applied) do
                if item.id == id and item.eff.effectID == opcode then
                    if res == nil or item.eff.res == res then return true end
                end
            end
            return false
        end

        local function countEffect(id, opcode)
            local n = 0
            for _, item in ipairs(applied) do
                if item.id == id and item.eff.effectID == opcode then n = n + 1 end
            end
            return n
        end

        local chunk
        if setfenv then
            chunk = assert(loadstring(src, "M_CBMMSL.lua"))
            setfenv(chunk, env)
        else
            chunk = assert(load(src, "M_CBMMSL.lua", "t", env))
        end
        chunk()

        local tick = listeners[1]
        ok(tick ~= nil, "deferred listener registered")
        ok(#destroyedListeners == 1, "destroyed listener registered")

        -- Replace-instead-of-stacking without touching PI, Simulacrum, or other casters' Mislead doubles.
        local p1 = makeSprite(1, { name = "Aerie", portrait = 0, area = area1, x = 0, y = 0 })
        local p2 = makeSprite(2, { name = "Imoen", portrait = 1, area = area1, x = 50, y = 0 })
        local oldMislead = makeSprite(101, { area = area1, parent = 1, puppetType = 1, x = 10, y = 0 })
        local projImg = makeSprite(102, { area = area1, parent = 1, puppetType = 2, x = 15, y = 0 })
        local sim = makeSprite(103, { area = area1, parent = 1, puppetType = 3, x = 20, y = 0 })
        local otherMislead = makeSprite(201, { area = area1, parent = 2, puppetType = 1, x = 55, y = 0 })
        local newMislead = makeSprite(104, { area = area1, parent = 1, puppetType = 1, x = 0, y = 0 })
        area1.m_lVertSort = { 1, 2, 101, 102, 103, 201, 104 }
        losVisible[area1] = { 1, 2, 102, 103, 201, 104 }

        local eff402 = { m_done = 0 }
        env.CBMMISLD(eff402, newMislead)
        ok(eff402.m_done == 1, "CBMMISLD marks effect done")
        ok(hasEffect(101, 168), "previous Mislead clone of same owner destroyed")
        ok(not hasEffect(102, 168), "Project Image untouched")
        ok(not hasEffect(103, 168), "Simulacrum untouched")
        ok(not hasEffect(201, 168), "other mage Mislead untouched")
        ok(not hasEffect(104, 168), "new Mislead kept")

        -- Delayed init: CBMMISLD fires before m_nCopyParent and stat 139 settle.
        resetLogs()
        local delayedMislead = makeSprite(105, { area = area1, parent = -1, puppetType = 0, x = 0, y = 0 })
        area1.m_lVertSort = { 1, 2, 102, 103, 201, 104, 105 }
        env.CBMMISLD({ m_done = 0 }, delayedMislead)
        ok(not hasEffect(104, 168), "unsettled clone does not purge yet")
        delayedMislead.m_nCopyParent = 1
        delayedMislead._puppetType = 1
        setTime(1002)
        tick(delayedMislead)
        ok(hasEffect(104, 168), "settled clone purges previous Mislead 104")
        ok(not hasEffect(102, 168) and not hasEffect(103, 168) and not hasEffect(201, 168),
           "delayed settle keeps PI/Sim/otherMislead")
        ok(#losFlagChecks >= 1 and losFlagChecks[1][1] == "number" and losFlagChecks[1][2] == 1
           and losFlagChecks[1][3] == "number" and losFlagChecks[1][4] == 0 and losFlagChecks[1][5] == true,
           "LOS query uses numeric 1, 0 flags and precompiled ANYONE")

        -- Party red pulse warning at >= 35ft, throttled, and paused time makes no duplicate pulses.
        resetLogs()
        losVisible[area1] = { 1, 2, 105 }
        p1.m_pos.x = 600
        setTime(1010)
        tick(delayedMislead)
        ok(countEffect(1, 61) == 1 and countEffect(105, 61) == 1, "party red pulse on caster and clone")
        resetLogs()
        tick(delayedMislead) -- paused (same gameTime)
        ok(#applied == 0 and #messages == 0, "paused frame does nothing")
        setTime(1016)
        tick(delayedMislead) -- only 6 ticks since pulse
        ok(countEffect(1, 61) == 0, "pulse still throttled at 6 ticks")
        setTime(1025)
        tick(delayedMislead) -- 15 ticks since pulse
        ok(countEffect(1, 61) == 1 and countEffect(105, 61) == 1, "pulse repeats after 15 ticks")

        -- LOS loss grace window (60 ticks -> recover -> 60 ticks -> no break -> 90 ticks -> break).
        resetLogs()
        p1.m_pos.x = 100
        losVisible[area1] = {} -- LOS blocked by wall/door
        setTime(1100)
        tick(delayedMislead)
        ok(not hasEffect(105, 168) and countEffect(1, 61) == 1, "LOS loss warns party without instant break")
        setTime(1160)
        tick(delayedMislead)
        ok(not hasEffect(105, 168), "still alive at 60 ticks without LOS")
        losVisible[area1] = { 1, 105 } -- LOS regained
        setTime(1165)
        tick(delayedMislead)
        losVisible[area1] = {} -- LOS lost again; timer must start fresh at 1170
        setTime(1170)
        tick(delayedMislead)
        setTime(1230)
        tick(delayedMislead)
        ok(not hasEffect(105, 168), "LOS timer reset after brief sight recovery")
        resetLogs()
        setTime(1260)
        tick(delayedMislead)
        ok(hasEffect(105, 168), "clone destroyed at 90 ticks without LOS")
        ok(hasEffect(1, 321, "SPWI607") and hasEffect(1, 321, "DW#MISLD") and hasEffect(1, 136),
           "caster stripped of Mislead + forced visible on break")
        ok(#messages == 1 and messages[1]:find("line of sight lost", 1, true) ~= nil,
           "party caster receives LOS break combat log message")

        -- Different m_pArea breaks immediately with "left area".
        resetLogs()
        local areaClone = makeSprite(106, { area = area1, parent = 1, puppetType = 1, x = 10, y = 0 })
        area1.m_lVertSort = { 1, 106 }
        env.CBMMISLD({ m_done = 0 }, areaClone)
        ok(env.CBMMSL.byOwner[1] == 106, "byOwner tracks active clone")
        p1.m_pArea = area2
        setTime(1300)
        tick(areaClone)
        ok(hasEffect(106, 168) and hasEffect(1, 321, "SPWI607") and hasEffect(1, 136),
           "area change breaks Mislead immediately")
        ok(env.CBMMSL.byOwner[1] == nil, "byOwner cleared on break")
        ok(#messages == 1 and messages[1]:find("left area", 1, true) ~= nil,
           "party caster receives left-area notice")

        -- Caster-side area change break while clone's old area NEVER ticks.
        resetLogs()
        p1.m_pArea = area1
        local oldAreaClone = makeSprite(107, { area = area1, parent = 1, puppetType = 1, x = 10, y = 0 })
        area1.m_lVertSort = { 1, 107 }
        env.CBMMISLD({ m_done = 0 }, oldAreaClone)
        ok(env.CBMMSL.byOwner[1] == 107, "byOwner tracks clone 107")
        p1.m_pArea = nil -- transient load state must NOT break
        setTime(1310)
        tick(p1)
        ok(not hasEffect(107, 168) and env.CBMMSL.byOwner[1] == 107,
           "transient nil area does not break Mislead")
        p1.m_pArea = area2
        setTime(1315)
        tick(p1) -- only caster ticks, oldAreaClone never ticks
        ok(hasEffect(107, 168) and hasEffect(1, 321, "SPWI607") and hasEffect(1, 321, "DW#MISLD")
           and hasEffect(1, 136), "caster-side area change breaks Mislead without clone tick")
        ok(env.CBMMSL.byOwner[1] == nil and env.CBMMSL.tracked[107] == nil,
           "caster-side break clears byOwner and tracked")
        ok(#messages == 1 and messages[1]:find("left area", 1, true) ~= nil,
           "caster-side break emits left-area notice")

        -- Re-entrancy guard: deferred op168 has not yet killed oldAreaClone on a subsequent tick.
        oldAreaClone.m_baseStats.m_hitPoints = 50
        oldAreaClone.m_baseStats.m_stateFlags = 0
        resetLogs()
        setTime(1316)
        tick(oldAreaClone)
        tick(p1)
        ok(env.CBMMSL.tracked[107] == nil and env.CBMMSL.byOwner[1] == nil,
           "broken clone tombstone prevents re-tracking while op168 is deferred")
        ok(#applied == 0 and #messages == 0,
           "broken clone tombstone prevents duplicate breakMislead and duplicate message")

        -- Pre-singing decoy m_nModalState = 1 cleared to 0 on settleClone.
        resetLogs()
        p1.m_pArea = area1
        local singingClone = makeSprite(108, { area = area1, parent = 1, puppetType = 1, x = 10, y = 0, modalState = 1 })
        area1.m_lVertSort = { 1, 108 }
        env.CBMMISLD({ m_done = 0 }, singingClone)
        ok(singingClone.m_nModalState == 0, "party decoy modal state cleared to 0 on settle")
        ok(#queued == 1 and queued[1].id == 108 and queued[1].cmd == "ClearActions(Myself)",
           "party singing decoy receives ClearActions(Myself)")

        -- Hostile pre-singing decoy clears modal state without disrupting enemy AI script.
        resetLogs()
        local singingEnemy = makeSprite(31, { name = "BardEnemy", portrait = -1, ea = 255, area = area1, x = 0, y = 0 })
        local singingEnemyClone = makeSprite(311, { area = area1, parent = 31, puppetType = 1, ea = 255, x = 0, y = 0, modalState = 1 })
        area1.m_lVertSort = { 31, 311 }
        env.CBMMISLD({ m_done = 0 }, singingEnemyClone)
        ok(singingEnemyClone.m_nModalState == 0, "enemy decoy modal state cleared to 0 on settle")
        ok(#queued == 0, "enemy decoy ClearActions skipped so SCS script stays intact")

        -- Enemy mage: ZERO warning pulses, ZERO combat-log messages, pullback at >= 36ft, fair break at > 45ft.
        resetLogs()
        local enemy = makeSprite(30, { name = "HostileMage", portrait = -1, ea = 255, area = area1, x = 0, y = 0 })
        local enemyClone = makeSprite(301, { area = area1, parent = 30, puppetType = 1, ea = 255, x = 0, y = 0 })
        area1.m_lVertSort = { 30, 301 }
        losVisible[area1] = { 30, 301 }
        env.CBMMISLD({ m_done = 0 }, enemyClone)
        enemy.m_pos.x = 600 -- 37.5 ft
        enemy.m_pos.y = 0
        setTime(1400)
        tick(enemyClone)
        ok(countEffect(30, 61) == 0 and countEffect(301, 61) == 0, "enemy NEVER emits red warning pulse")
        ok(#messages == 0, "enemy NEVER prints combat log warning")
        ok(#queued == 1 and queued[1].id == 301
           and queued[1].cmd == "ClearActions(Myself)\nMoveToPoint([600.0])",
           "hostile AI clone queues pullback command")
        resetLogs()
        enemy.m_pos.x = 730 -- > 45 ft
        setTime(1410)
        tick(enemyClone)
        ok(hasEffect(301, 168) and hasEffect(30, 321, "SPWI607") and hasEffect(30, 321, "DW#MISLD")
           and hasEffect(30, 136), "enemy Mislead breaks fairly beyond 45 ft.")
        ok(#messages == 0 and countEffect(30, 61) == 0, "enemy break emits no player notice or red pulse")

        -- Destroyed listener resets tracked state.
        destroyedListeners[1]()
        ok(next(env.CBMMSL.tracked) == nil, "destroyed listener clears tracked table")
        ok(next(env.CBMMSL.byOwner) == nil, "destroyed listener clears byOwner table")
        ok(next(env.CBMMSL.broken) == nil, "destroyed listener clears broken tombstone table")
    end

    return checks
end
