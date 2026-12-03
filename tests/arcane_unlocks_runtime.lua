-- Offline Lua 5.3 + LuaJIT 2.1 runtime suite for M_CBMSCR.lua (Scroll-Unlocked Innates, HLAs & Wish).
return function(code)
    local globals = {}
    local gameTime = 100
    local listsListeners = {}
    local resetListeners = {}

    local function makeSprite(opts)
        local s = {
            m_id = opts.id,
            m_portrait = opts.portrait or 0,
            m_class = opts.class or 1,
            m_typeAI = { m_Class = opts.class or 1 },
            m_baseStats = { m_flags = opts.flags or 0 },
            m_stats = opts.stats or { [34] = opts.level or 18, [68] = opts.level2 or 0, [69] = 0 },
            locals = opts.locals or {},
            knownMage = opts.knownMage or {},
            knownInnate = opts.knownInnate or {},
            readyInnate = opts.readyInnate or {},
            applied = {},
        }
        function s:getLocalInt(k) return self.locals[k] or 0 end
        function s:setLocalInt(k, v) self.locals[k] = v end
        function s:getPortraitIndex() return self.m_portrait end
        function s:getStat(st) return self.m_stats[st] or 0 end
        function s:getKnownMageSpellsIterator()
            local list = {}
            for _, res in ipairs(self.knownMage) do list[#list + 1] = res end
            local i = 0
            return function()
                i = i + 1
                if list[i] then return 1, i, list[i] end
                return nil
            end
        end
        function s:GetQuickButtons(kind, _)
            local out = {}
            if kind == 4 then
                for res, cnt in pairs(self.readyInnate) do
                    if cnt > 0 then
                        out[#out + 1] = {
                            m_abilityId = { m_res = { get = function() return res end } },
                            m_count = cnt,
                        }
                    end
                end
            end
            return out
        end
        return s
    end

    local spritesById = {}
    local uiState = {
        mode = 0,
        id = 10,
        slot = 1,
        res = "SCRL8L",
    }

    local env
    env = {
        math = math, string = string, table = table, pairs = pairs, ipairs = ipairs,
        type = type, pcall = pcall, tonumber = tonumber, tostring = tostring,
        assert = assert, error = error, next = next, setmetatable = setmetatable,
        EEex_BAnd = function(a, b)
            a, b = math.floor(a or 0), math.floor(b or 0)
            local r, p = 0, 1
            while a > 0 and b > 0 do
                if (a % 2 == 1) and (b % 2 == 1) then r = r + p end
                a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
            end
            return r
        end,
        EEex_Sprite_GetCharacterIndex = function(s) return s.m_portrait end,
        EEex_Sprite_GetInPortraitID = function(p)
            for id, s in pairs(spritesById) do if s.m_portrait == p then return id end end
            return -1
        end,
        EEex_GameObject_Get = function(id) return spritesById[id] end,
        EEex_Sprite_GetStat = function(s, st) return s:getStat(st) end,
        EEex_Sprite_GetLocalInt = function(s, k) return s:getLocalInt(k) end,
        EEex_Sprite_SetLocalInt = function(s, k, v) s:setLocalInt(k, v) end,
        EEex_GameState_GetGlobalInt = function(k) return globals[k] or globals[k:upper()] or 0 end,
        EEex_GameState_SetGlobalInt = function(k, v) globals[k] = v end,
        EEex_GameState_GetGameTime = function() return gameTime end,
        EEex_Utility_IterateCPtrList = function(list, fn)
            for _, item in ipairs(list) do fn(item) end
        end,
        EEex_Utility_FreeCPtrList = function() end,
        EEex_Opcode_AddListsResolvedListener = function(fn) listsListeners[#listsListeners + 1] = fn end,
        EEex_Sprite_AddQuickListCountsResetListener = function(fn) resetListeners[#resetListeners + 1] = fn end,
        EEex_Menu_AddAfterMainFileLoadedListener = function(fn) env._menuLoadedListeners[#env._menuLoadedListeners + 1] = fn end,
        Infinity_DisplayString = function(msg) env._displayed[#env._displayed + 1] = msg end,
        _menuLoadedListeners = {},
        _displayed = {},
        EEex_GameObject_ApplyEffect = function(s, args)
            s.applied[#s.applied + 1] = { opcode = args.effectID, res = args.res }
            if args.effectID == 172 then
                local up = args.res:upper()
                for i = #s.knownMage, 1, -1 do
                    if s.knownMage[i]:upper() == up then table.remove(s.knownMage, i) end
                end
                s.knownInnate[up] = nil
                s.readyInnate[up] = 0
            elseif args.effectID == 171 then
                local up = args.res:upper()
                s.knownInnate[up] = true
                s.readyInnate[up] = (s.readyInnate[up] or 0) + 1
            end
        end,
        -- Simulate UI.MENU loading AFTER M_CBMSCR.lua via EEex_Menu_AddAfterMainFileLoadedListener
        -- (also verifies Write Magic grey-out, HLA picker grey-out & locked description).
        itemDesc = { mode = 0 },
        characters = {
            [10] = { equipment = { [1] = { item = { res = "SCRL8L" }, useMode = 1 } } },
        },
        id = 10,
        selectedSlot = 1,
        chargen = nil,
        currentHLASelection = nil,
    }
    -- Wire UI state mutator helper on env
    env.setSelectedScroll = function(res)
        env.characters[10].equipment[1].item.res = res
    end

    if load and setfenv == nil then
        assert(load(code, "M_CBMSCR.lua", "t", env))()
    else
        local fn = assert(loadstring(code, "M_CBMSCR.lua"))
        setfenv(fn, env)
        fn()
    end

    -- Now UI.MENU loads and defines the global UI functions, then fires AfterMainFileLoaded
    local tsReadyRef = assert(env.CBMScrollUnlocks.BY_KEY["909"].hlaReadyDesc)
    local tsLockedRef = assert(env.CBMScrollUnlocks.BY_KEY["909"].hlaLockedDesc)
    local wsReadyRef = assert(env.CBMScrollUnlocks.BY_KEY["919"].hlaReadyDesc)
    local wsLockedRef = assert(env.CBMScrollUnlocks.BY_KEY["919"].hlaLockedDesc)
    assert(tsReadyRef >= 0 and tsLockedRef >= 0 and tsReadyRef ~= tsLockedRef, "Time Stop HLA strrefs injected")
    assert(wsReadyRef >= 0 and wsLockedRef >= 0 and wsReadyRef ~= wsLockedRef, "Wish HLA strrefs injected")
    env.chargen = {
        HLAs = {
            { name = env.CBMScrollUnlocks.BY_KEY["909"].hlaNameRef, description = tsReadyRef, canAdd = true, canSubtract = false, count = 0 },
            { name = env.CBMScrollUnlocks.BY_KEY["919"].hlaNameRef, description = wsReadyRef, canAdd = true, canSubtract = false, count = 0 },
            { name = 999, description = 8888, canAdd = true, canSubtract = false, count = 0 },
        }
    }
    env.itemDescRightButtonEnabled = function() return 1 end
    env.chargenHLAPlusMinusFrame = function(cell, row)
        return (cell == 3 and env.chargen.HLAs[row].canAdd) and 1 or 3
    end
    env.chargenHLADescription = function()
        return env.currentHLASelection and env.chargen.HLAs[env.currentHLASelection].description or 63817
    end
    for _, cb in ipairs(env._menuLoadedListeners) do cb() end

    local checks = 0
    local function ok(cond, msg)
        checks = checks + 1
        assert(cond, msg or ("check " .. checks .. " failed"))
    end

    -- 0. Before learning Time Stop / Wish scrolls, Sorcerer sees locked greyed-out HLAs in chargen
    local preSorc = makeSprite({ id = 15, portrait = 2, class = 19, level = 18 })
    spritesById[15] = preSorc
    env.id = 15
    ok(env.chargenHLAPlusMinusFrame(3, 1) == 3, "Time Stop HLA locked before scroll")
    ok(env.chargenHLAPlusMinusFrame(3, 2) == 3, "Wish HLA locked before scroll")
    ok(env.chargenHLAPlusMinusFrame(3, 3) == 1, "Unrelated HLA stays pickable")
    env.currentHLASelection = 1
    ok(env.chargenHLADescription() == tsLockedRef, "Time Stop HLA shows locked description before scroll")
    env.currentHLASelection = 2
    ok(env.chargenHLADescription() == wsLockedRef, "Wish HLA shows locked description before scroll")

    env.id = 10

    -- 1. Party Mage (L15: up to L7 slots) learns SPWI420, SPWI710, SPWI909, SPWI919
    local mage = makeSprite({
        id = 10, portrait = 0, class = 1, level = 15,
        knownMage = { "SPWI420", "SPWI710", "SPWI909", "SPWI919", "SPWI304" },
    })
    spritesById[10] = mage
    for _, fn in ipairs(listsListeners) do fn(mage) end
    ok(mage:getLocalInt("CBM_SCR_420") == 1 and mage:getLocalInt("CBM_SCR_710") == 1, "Mage absorbed sequencer scrolls")
    ok(mage:getLocalInt("CBM_SCR_909") == 1 and mage:getLocalInt("CBM_SCR_919") == 1, "Mage absorbed L9 scrolls")
    ok(mage.knownInnate["CBMI420"] and mage.knownInnate["CBMI710"], "CBMI420/710 granted at L15")
    ok(not mage.knownInnate["CBMHTSTP"] and not mage.knownInnate["CBMHWISH"], "HLAs not granted before HLA+L9")
    ok(#mage.knownMage == 1 and mage.knownMage[1] == "SPWI304", "Ordinary spell SPWI304 preserved")

    -- Once Mage has learned Time Stop & Wish scrolls, HLA picker unlocks + shows ready description
    ok(env.chargenHLAPlusMinusFrame(3, 1) == 1 and env.chargenHLAPlusMinusFrame(3, 2) == 1, "HLAs unlock after scroll learned")
    env.currentHLASelection = 1
    ok(env.chargenHLADescription() == tsReadyRef, "Time Stop HLA switches to ready description")
    env.currentHLASelection = 2
    ok(env.chargenHLADescription() == wsReadyRef, "Wish HLA switches to ready description")

    -- Combat log feedback emitted once per transition (learned vs unlocked)
    local joined = table.concat(env._displayed, "\n")
    ok(joined:find("Minor Sequencer unlocked as a 1/rest Special Ability", 1, true) ~= nil, "Log notifies Minor Sequencer unlock")
    ok(joined:find("Time Stop scroll awakened", 1, true) ~= nil, "Log notifies Time Stop pending HLA")
    local countAfterSync1 = #env._displayed
    for _, fn in ipairs(listsListeners) do fn(mage) end
    ok(#env._displayed == countAfterSync1, "Log feedback does not spam on repeated ListsResolved")

    -- 2. Sequencer CBMI710 -> CBMI710D swap does NOT re-grant infinite CBMI710
    mage.readyInnate["CBMI710"] = 0
    mage.knownInnate["CBMI710"] = nil
    mage.knownInnate["CBMI710D"] = true
    local prevCount = #mage.applied
    for _, fn in ipairs(listsListeners) do fn(mage) end
    ok(not mage.knownInnate["CBMI710"] and #mage.applied == prevCount, "Loading sequencer does not re-grant CBMI710")

    -- 3. UI Write Magic grey-out on already-unlocked scroll (SCRL8L=710 locked out, SCRL9D=809 enabled)
    env.setSelectedScroll("SCRL8L")
    ok(env.itemDescRightButtonEnabled() == 0, "Unlocked scroll disables Write Magic")
    env.setSelectedScroll("SCRL9D")
    ok(env.itemDescRightButtonEnabled() == 1, "Unlearned scroll still allows Write Magic")

    -- 4. Enemy Mage (portrait = -1) left untouched
    local enemy = makeSprite({
        id = 99, portrait = -1, class = 1, level = 20,
        knownMage = { "SPWI710", "SPWI909", "SPWI919" },
    })
    spritesById[99] = enemy
    for _, fn in ipairs(listsListeners) do fn(enemy) end
    ok(#enemy.knownMage == 3 and #enemy.applied == 0, "Enemy mage spellbook untouched")

    -- 5. Sorcerer (class = 19, L18) quickslot scroll cast awakens innate & HLA reverse/forward order
    local sorc = makeSprite({ id = 20, portrait = 1, class = 19, level = 18 })
    spritesById[20] = sorc
    env.CBMSCRL({ m_effectAmount = 617, m_done = 0 }, sorc)
    ok(sorc:getLocalInt("CBM_SCR_617") == 1 and sorc.knownInnate["CBMI617"], "Sorcerer quickslot cast unlocked CBMI617")
    -- Forward order: scroll 909 first, then HLA 909
    env.CBMSCRL({ m_effectAmount = 909, m_done = 0 }, sorc)
    ok(not sorc.knownInnate["CBMHTSTP"], "Time Stop waits for HLA")
    env.CBMHLAT({ m_done = 0 }, sorc)
    ok(sorc.knownInnate["CBMHTSTP"] and sorc.readyInnate["CBMHTSTP"] == 1, "Time Stop granted once scroll + HLA")
    -- Low-level Sorcerer learning Contingency early logs "once you can cast 6th-level arcane spells"
    local lowSorc = makeSprite({ id = 25, portrait = 3, class = 19, level = 6 })
    spritesById[25] = lowSorc
    env.CBMSCRL({ m_effectAmount = 617, m_done = 0 }, lowSorc)
    ok(not lowSorc.knownInnate["CBMI617"], "Low-level Sorcerer does not gain L6 innate before L12")
    ok(table.concat(env._displayed, "\n"):find("once you can cast 6th%-level arcane spells") ~= nil, "Log notes required spell level")
    -- Reverse order: HLA 919 first, then scroll 919
    env.CBMHLAW({ m_done = 0 }, sorc)
    ok(not sorc.knownInnate["CBMHWISH"], "Wish waits for scroll")
    env.CBMSCRL({ m_effectAmount = 919, m_done = 0 }, sorc)
    ok(sorc.knownInnate["CBMHWISH"] and sorc.readyInnate["CBMHWISH"] == 1, "Wish granted once HLA + scroll")

    -- 6. Wish-Rest keeps spent Wish locked, while real rest restores Wish without re-spamming unlock msg
    local msgsBeforeRest = #env._displayed
    sorc.readyInnate["CBMHWISH"] = 0  -- player just cast Wish!
    env.CBMWSHB({ m_done = 0 }, sorc)
    for _, fn in ipairs(resetListeners) do fn(sorc) end
    env.CBMWSHA({ m_done = 0 }, sorc)
    ok(sorc:getLocalInt("CBM_WSH_LOCK") == 1 and not sorc.knownInnate["CBMHWISH"], "Spent Wish stays locked after Wish Magical Rest")
    for _, fn in ipairs(listsListeners) do fn(sorc) end
    ok(not sorc.knownInnate["CBMHWISH"], "ListsResolved respects CBM_WSH_LOCK")

    -- Now real 8-hour rest at a later tick
    gameTime = gameTime + 300
    for _, fn in ipairs(resetListeners) do fn(sorc) end
    for _, fn in ipairs(listsListeners) do fn(sorc) end
    ok(sorc:getLocalInt("CBM_WSH_LOCK") == 0 and sorc.knownInnate["CBMHWISH"] and sorc.readyInnate["CBMHWISH"] == 1,
       "Genuine rest clears CBM_WSH_LOCK and restores CBMHWISH")
    ok(#env._displayed == msgsBeforeRest, "Genuine rest restoring Wish does not re-spam unlock log message")

    -- 7. Wish-Rest does NOT lock an UNSPENT Wish on another companion
    sorc.readyInnate["CBMHWISH"] = 1
    env.CBMWSHB({ m_done = 0 }, sorc)
    for _, fn in ipairs(resetListeners) do fn(sorc) end
    env.CBMWSHA({ m_done = 0 }, sorc)
    ok(sorc:getLocalInt("CBM_WSH_LOCK") == 0 and sorc.knownInnate["CBMHWISH"], "Unspent Wish stays unlocked after Wish-Rest")

    -- 8. CBMWSH7 populates 7 distinct Wisdom-tiered WISHPOWER globals across columns 1..4
    for col = 1, 4 do
        globals = {}
        env.CBMWSH7({ m_effectAmount = col, m_done = 0 }, sorc)
        local cnt = 0
        for id = 1, 37 do
            if (globals["WISHPOWER" .. string.format("%02d", id)] or 0) ~= 0 then
                cnt = cnt + 1
            end
        end
        ok(cnt == 7, "Column " .. col .. " produced " .. cnt .. " Wish options (expected 7)")
    end

    return checks
end
