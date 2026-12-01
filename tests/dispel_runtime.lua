-- Offline runtime tests for M_CBMDIS.lua (Lua 5.3 and LuaJIT 2.1).
return function(dispel_src)
    local checks = 0
    local function check(cond, msg)
        checks = checks + 1
        if not cond then error(msg or "check failed") end
    end

    CBMDispel = nil
    local patched = dispel_src
        :gsub("%%CBM_DISPEL_SCREEN_STATE%%", "100")
        :gsub("%%CBM_SECTYPE_HASTE%%", "15")
        :gsub("%%CBM_SECTYPE_SLOW%%", "16")
        :gsub("%%CBM_RES_EMOTION_COURAGE%%", "CBMEMO1")
        :gsub("%%CBM_RES_EMOTION_HOPE%%", "CBMEMO2")
        :gsub("%%CBM_RES_RIGHTEOUS_WRATH%%", "CBMRWOF")
        :gsub("%%CBM_RES_BLOOD_RAGE%%", "CBMBRAG")
        :gsub("%%CBM_RES_ANIMAL_RAGE%%", "CBMARAG")
        :gsub("%%CBM_RES_RECITATION%%", "CBMRECT")
        :gsub("%%CBM_RES_CURSE%%", "CBMCURS")
        :gsub("%%CBM_RES_UNHOLY_BLIGHT%%", "SPPR314")
        :gsub("%%CBM_RES_ENTROPY_SHIELD%%", "CBMENTS")
        :gsub("%%CBM_RES_PROT_COLD_PRIEST%%", "CBMPCLD")
        :gsub("%%CBM_RES_PROT_ACID_PRIEST%%", "CBMPACD")
        :gsub("%%CBM_RES_MASS_REGEN_CBM%%", "CBMMREG")
        :gsub("%%CBM_RES_MASS_REGEN_IWD%%", "SPPR734")
        :gsub("%%CBM_RES_TROLLISH_FORT%%", "CBMTROL")
        :gsub("%%CBM_RES_LESSER_BREACH%%", "SPWI399")

    assert((loadstring or load)(patched, "M_CBMDIS.lua"))()
    local D = CBMDispel
    check(type(D) == "table", "CBMDispel loaded")

    -- 1. Formula: clamp(50 + 5 * (dispelLevel - groupLevel), 10, 90); potion baseline 6
    check(D.dispelChance(10, 10) == 50, "equal level -> 50%")
    check(D.dispelChance(11, 10) == 55, "+1 level -> 55%")
    check(D.dispelChance(9, 10) == 45, "-1 level -> 45%")
    check(D.dispelChance(18, 10) == 90, "+8 level -> 90% cap")
    check(D.dispelChance(30, 10) == 90, "+20 level -> 90% cap")
    check(D.dispelChance(2, 10) == 10, "-8 level -> 10% floor")
    check(D.dispelChance(1, 20) == 10, "-19 level -> 10% floor")
    check(D.dispelChance(6, 0) == 50, "potion/item groupLevel 0 -> baseline 6 (50%)")
    check(D.dispelChance(10, 0) == 70, "level 10 vs baseline 6 -> 70%")
    check(D.dispelChance(1, 0) == 25, "level 1 vs baseline 6 -> 25%")

    -- Mock sprite & ops harness
    local function makeOps(initialEffects, hasScreen)
        local state = {
            effects = initialEffects,
            hasScreen = hasScreen or false,
            removed = {},
            strings = {},
            breaches = 0,
            newEffectMarked = 0,
            worldTime = 12345,
        }
        local function endByRes(res)
            local target = res:upper()
            for _, ef in ipairs(state.effects) do
                if (ef.m_sourceRes or ""):upper() == target and (ef.m_done or 0) == 0 then
                    ef.m_done = 1
                end
            end
        end
        local ops = {
            hasSpellState = function(_, st)
                return st == 100 and state.hasScreen
            end,
            getTimedEffects = function(_)
                return state.effects
            end,
            getWorldTime = function(_)
                return state.worldTime
            end,
            removeResource = function(_, res, _)
                state.removed[#state.removed + 1] = res
                endByRes(res)
            end,
            markNewEffect = function(_)
                state.newEffectMarked = state.newEffectMarked + 1
            end,
            displayString = function(_, strref, _)
                state.strings[#state.strings + 1] = strref
            end,
            breachFeedback = function(_, _)
                state.breaches = state.breaches + 1
            end,
        }
        return state, ops
    end

    local function ef(src, op, clvl, opts)
        opts = opts or {}
        return {
            m_sourceRes = src,
            m_effectId = op or 0,
            m_casterLevel = clvl or 0,
            m_spellLevel = opts.slvl or 0,
            m_secondaryType = opts.sec or 0,
            m_flags = (opts.disp == false) and 0 or 1,
            m_durationType = opts.durType or 0,
            m_done = 0,
            m_res = opts.res or "",
            m_sourceId = opts.sid or 1,
        }
    end

    local ctx = D.makeContext({
        cbmBonusMap = { ["CBMFAV01"] = "SPPR101" },
    })

    -- 2. Dispelling Screen absorbs Dispel / Arrow / Lesser Breach
    do
        local st, ops = makeOps({ ef("SPWI611", 120, 12, { sec = 7, slvl = 6 }) }, true)
        check(D.runDispel({ m_effectAmount = 15, m_sourceId = 99 }, {}, ops, ctx, function() return 1 end) == 0,
            "runDispel blocked by Dispelling Screen")
        check(#st.removed == 0 and st.effects[1].m_done == 0, "Dispelling Screen leaves buffs intact on dispel")

        local st2, ops2 = makeOps({ ef("SPWI611", 120, 12, { sec = 7, slvl = 6 }) }, true)
        check(D.runArrow({ m_sourceId = 99 }, {}, ops2, ctx, function() return 1 end) == nil,
            "runArrow blocked by Dispelling Screen")
        check(#st2.removed == 0, "Dispelling Screen leaves buffs intact on arrow")

        local st3, ops3 = makeOps({ ef("SPWI611", 120, 12, { sec = 7, slvl = 6 }) }, true)
        check(D.runLesserBreach({ m_sourceId = 99 }, {}, ops3, ctx) == nil,
            "runLesserBreach blocked by Dispelling Screen")
        check(#st3.removed == 0, "Dispelling Screen leaves buffs intact on Lesser Breach")
    end

    -- 3. runDispel: 1 roll per group, whole-group removal, spares sectype 1 & SPWI510 & undispellable
    do
        local e_bless1 = ef("SPPR101", 278, 3)
        local e_bless2 = ef("CBMFAV01", 54, 3, { res = "CBTFAVOR" })
        local e_chant  = ef("SPPR203D", 142, 4)
        local e_prayer = ef("SPPR313", 1, 7)
        local e_armor  = ef("SPWI414", 0, 9, { sec = 7, slvl = 4 })
        local e_pfmw   = ef("SPWI611", 120, 12, { sec = 7, slvl = 6 })
        local e_haste  = ef("SPWI305", 16, 5, { sec = 15, slvl = 3 })
        local e_mirror = ef("SPWI212", 119, 4, { sec = 3, slvl = 2 })
        local e_curse  = ef("SPPR113", 54, 3)
        local e_slow   = ef("SPWI312", 40, 5, { sec = 16, slvl = 3 })
        local e_sprot  = ef("SPWI519", 226, 10, { sec = 1, slvl = 5 })
        local e_screen = ef("SPWI510", 328, 10, { slvl = 5 })
        local e_perm   = ef("MIXEDSRC", 18, 10, { disp = false })
        local e_disp   = ef("MIXEDSRC", 278, 10, { disp = true })
        local e_icon   = ef("MIXEDSRC", 142, 10, { disp = false })

        local st, ops = makeOps({
            e_bless1, e_bless2, e_chant, e_prayer,
            e_armor, e_pfmw, e_haste, e_mirror, e_curse, e_slow,
            e_sprot, e_screen, e_perm, e_disp, e_icon,
        }, false)

        local rolls = 0
        local stripped = D.runDispel({ m_effectAmount = 10, m_sourceId = 99 }, {}, ops, ctx, function(lo, hi)
            check(lo == 1 and hi == 100, "rng called with 1..100")
            rolls = rolls + 1
            return 1
        end)
        -- Expected 8 dispellable groups: FAVOR, ARCANE_ARMOR, WEAPON_IMM, HASTE, IMAGES, CURSE, SLOW, OTHER:MIXEDSRC
        check(rolls == 8, "expected 8 group rolls (1 per group), got " .. tostring(rolls))
        check(stripped == 8, "expected 8 stripped groups, got " .. tostring(stripped))
        check(e_bless1.m_done == 1 and e_bless2.m_done == 1 and e_chant.m_done == 1 and e_prayer.m_done == 1,
            "entire FAVOR group stripped together")
        check(e_armor.m_done == 1 and e_pfmw.m_done == 1 and e_haste.m_done == 1 and e_mirror.m_done == 1,
            "combat/haste/mirror groups stripped")
        check(e_curse.m_done == 1 and e_slow.m_done == 1, "debuff groups stripped too")
        check(e_sprot.m_done == 0, "sectype 1 Spell Protection spared by Dispel Magic")
        check(e_screen.m_done == 0, "Dispelling Screen itself spared")
        check(e_perm.m_done == 0 and e_perm.m_durationType == 0, "undispellable effect sharing source spared")
        check(e_disp.m_durationType == 4096 and e_disp.m_duration == 12345, "dispellable part of mixed source expired")
        check(e_icon.m_done == 0, "kept icon on still-active mixed source preserved")
        check(#st.strings == 1 and st.strings[1] == 14056, "dispel feedback strref emitted")
    end

    -- 3b. runDispel: roll strictly checks group chance threshold (10%..90%)
    do
        local e_high = ef("SPWI611", 120, 30, { sec = 7, slvl = 6 }) -- vs lvl 1 dispel -> 10% floor
        local e_low  = ef("SPPR101", 278, 1) -- vs lvl 1 dispel -> 50%
        local st, ops = makeOps({ e_high, e_low }, false)
        local n = 0
        -- Roll 10 hits <=10% on e_high, roll 51 misses 50% on e_low
        local stripped = D.runDispel({ m_effectAmount = 1, m_sourceId = 99 }, {}, ops, ctx, function()
            n = n + 1
            return (n == 1) and 10 or 51
        end)
        check(stripped == 1 and e_high.m_done == 1 and e_low.m_done == 0,
            "10% floor lets roll 10 succeed; 50% fails roll 51")
        check(#st.removed == 1, "only winning group removed")
    end

    -- 4. runArrow: 1 non-debuff group from outside in (Tier 1 -> Tier 2 -> Tier 3), highest level first
    do
        local e_curse   = ef("SPPR113", 54, 3, { slvl = 1 })
        local e_slow    = ef("SPWI312", 40, 5, { sec = 16, slvl = 3 })
        local e_odebuff = ef("MYDEBUF", 45, 5, { slvl = 9 })
        local e_sprot   = ef("SPWI519", 226, 10, { sec = 1, slvl = 5 })
        local e_haste   = ef("SPWI305", 16, 8, { sec = 15, slvl = 3 })
        local e_mirror  = ef("SPWI212", 119, 6, { sec = 3, slvl = 2 })
        local e_fire    = ef("SPWI418", 232, 9, { sec = 2, slvl = 4 })
        local e_skin    = ef("SPWI408", 218, 9, { sec = 7, slvl = 4 })
        local e_pfmw    = ef("SPWI611", 120, 12, { sec = 7, slvl = 6 })

        local st, ops = makeOps({
            e_curse, e_slow, e_odebuff, e_sprot, e_haste, e_mirror, e_fire, e_skin, e_pfmw,
        }, false)

        local picks = {}
        for i = 1, 6 do
            picks[i] = D.runArrow({ m_sourceId = 99 }, {}, ops, ctx, function() return 1 end)
        end
        check(picks[1] == "WEAPON_IMM", "Arrow 1 strips PFMW (Tier 1 L6), got " .. tostring(picks[1]))
        check(picks[2] == "SKINS", "Arrow 2 strips Stoneskin (Tier 1 L4), got " .. tostring(picks[2]))
        check(picks[3] == "FIRESHIELD", "Arrow 3 strips Fireshield (Tier 2 L4), got " .. tostring(picks[3]))
        check(picks[4] == "IMAGES", "Arrow 4 strips Mirror Image (Tier 2 L2), got " .. tostring(picks[4]))
        check(picks[5] == "HASTE", "Arrow 5 strips Haste (Tier 3), got " .. tostring(picks[5]))
        check(picks[6] == nil, "Arrow 6 ignores debuffs and sectype 1 Spell Protections, got " .. tostring(picks[6]))
        check(e_curse.m_done == 0 and e_slow.m_done == 0 and e_odebuff.m_done == 0 and e_sprot.m_done == 0,
            "Arrow never strips debuffs or Spell Protections")
    end

    -- 5. runLesserBreach: strips <=L6 combat protections highest-first; never touches Mantle/Improved/AbsImm
    do
        local e_absimm = ef("SPWI907", 120, 18, { sec = 7, slvl = 9 })
        local e_impmnt = ef("SPWI808", 120, 16, { sec = 7, slvl = 8 })
        local e_mantle = ef("SPWI708", 120, 14, { sec = 7, slvl = 7 })
        local e_pfmw   = ef("SPWI611", 120, 12, { sec = 7, slvl = 6 })
        local e_skin   = ef("SPWI408", 218, 10, { sec = 7, slvl = 4 })
        local e_armor  = ef("SPWI102", 0, 5, { sec = 7, slvl = 1 })
        local e_fire   = ef("SPWI418", 232, 9, { sec = 2, slvl = 4 })

        -- First test: 7th/8th/9th alone are untouched
        local st0, ops0 = makeOps({ e_mantle, e_impmnt, e_absimm }, false)
        check(D.runLesserBreach({ m_sourceId = 99 }, {}, ops0, ctx) == nil,
            "Lesser Breach leaves Mantle/Improved Mantle/Absolute Immunity untouched")

        -- Second test: Improved Mantle (L8) + Stoneskin (L4) -> strips Stoneskin, keeps Improved Mantle
        local st1, ops1 = makeOps({
            ef("SPWI808", 120, 16, { sec = 7, slvl = 8 }),
            ef("SPWI408", 218, 10, { sec = 7, slvl = 4 }),
        }, false)
        check(D.runLesserBreach({ m_sourceId = 99 }, {}, ops1, ctx) == "SKINS",
            "Lesser Breach strips Stoneskin beneath Improved Mantle")
        check(st1.effects[1].m_done == 0 and st1.effects[2].m_done == 1,
            "Improved Mantle kept while Stoneskin stripped")

        -- Third test: PFMW (L6) -> Stoneskin (L4) -> Armor (L1) -> leaves Fireshield (Specific)
        local st2, ops2 = makeOps({ e_armor, e_skin, e_pfmw, e_fire }, false)
        check(D.runLesserBreach({ m_sourceId = 99 }, {}, ops2, ctx) == "WEAPON_IMM", "1st Lesser Breach strips PFMW L6")
        check(D.runLesserBreach({ m_sourceId = 99 }, {}, ops2, ctx) == "SKINS", "2nd Lesser Breach strips Stoneskin L4")
        check(D.runLesserBreach({ m_sourceId = 99 }, {}, ops2, ctx) == "ARCANE_ARMOR", "3rd Lesser Breach strips Armor L1")
        check(D.runLesserBreach({ m_sourceId = 99 }, {}, ops2, ctx) == nil, "4th Lesser Breach ignores Fireshield")
        check(st2.breaches == 3, "breachFeedback emitted on each successful strip")
    end

    -- 6. Entrypoints CBMDISP / CBMAROW / CBMLBRC register when EEex globals exist and guard m_done / ptr re-entry
    check(CBMDISP == nil and CBMAROW == nil and CBMLBRC == nil,
        "op402 globals stay unregistered when EEex is absent")
    do
        local called = 0
        local origUt, origAp, origSt, origEg, origPtr =
            EEex_Utility_IterateCPtrList, EEex_GameObject_ApplyEffect, EEex_Sprite_GetSpellState, EngineGlobals, EEex_UDToPtr
        EEex_Utility_IterateCPtrList = function() end
        EEex_GameObject_ApplyEffect = function() end
        EEex_Sprite_GetSpellState = function() return false end
        EngineGlobals = { g_pBaldurChitin = { m_pObjectGame = { m_worldTime = { m_gameTime = 500 } } } }
        EEex_UDToPtr = function(t) return t._ptr end

        assert((loadstring or load)(patched, "M_CBMDIS.lua"))()
        check(type(CBMDISP) == "function" and type(CBMAROW) == "function" and type(CBMLBRC) == "function",
            "op402 globals register when EEex globals exist")

        local D2 = CBMDispel
        local origRunDispel, origRunArrow, origRunLesser = D2.runDispel, D2.runArrow, D2.runLesserBreach
        D2.runDispel = function() called = called + 1 return 0 end
        D2.runArrow = function() called = called + 1 return nil end
        D2.runLesserBreach = function() called = called + 1 return nil end

        local e1 = { m_done = 0, _ptr = 1001 }
        local e2 = { m_done = 0, _ptr = 1002 }
        local e3 = { m_done = 0, _ptr = 1003 }
        CBMDISP(e1, {})
        CBMDISP(e1, {}) -- blocked by m_done ~= 0
        CBMDISP({ m_done = 0, _ptr = 1001 }, {}) -- blocked by same-tick ptr guard
        CBMAROW(e2, {})
        CBMAROW(e2, {})
        CBMLBRC(e3, {})
        CBMLBRC(e3, {})

        D2.runDispel, D2.runArrow, D2.runLesserBreach = origRunDispel, origRunArrow, origRunLesser
        EEex_Utility_IterateCPtrList, EEex_GameObject_ApplyEffect, EEex_Sprite_GetSpellState, EngineGlobals, EEex_UDToPtr =
            origUt, origAp, origSt, origEg, origPtr
        CBMDISP, CBMAROW, CBMLBRC = nil, nil, nil
        check(called == 3 and e1.m_done == 1 and e2.m_done == 1 and e3.m_done == 1,
            "op402 entrypoints guard against multi-fire via m_done and ptr, calls=" .. tostring(called))
    end

    -- 7. Mixed-dispellability SPWI305A across distinct userdata wrappers (EEex_UDToPtr identity)
    do
        local origPtr = EEex_UDToPtr
        EEex_UDToPtr = function(t) return t._ptr end
        local backing = {
            {
                _ptr = 2001, m_sourceRes = "SPWI305A", m_effectId = 16, m_casterLevel = 9,
                m_spellLevel = 3, m_secondaryType = 15, m_flags = 1, m_durationType = 4096,
                m_duration = 50000, m_done = 0, m_sourceId = 77, m_res = "",
            },
            {
                _ptr = 2002, m_sourceRes = "SPWI305A", m_effectId = 93, m_casterLevel = 9,
                m_spellLevel = 3, m_secondaryType = 15, m_flags = 0, m_durationType = 4096,
                m_duration = 50000, m_done = 0, m_sourceId = 77, m_res = "",
            },
        }
        local wrapOps = {
            hasSpellState = function() return false end,
            getTimedEffects = function()
                local wrapped = {}
                for _, row in ipairs(backing) do
                    wrapped[#wrapped + 1] = setmetatable({}, {
                        __index = row,
                        __newindex = function(_, k, v) row[k] = v end,
                    })
                end
                return wrapped
            end,
            getWorldTime = function() return 12345 end,
            removeResource = function() error("must not removeResource when undispellable exists") end,
            markNewEffect = function() end,
            displayString = function() end,
            breachFeedback = function() end,
        }
        local hit = D.runArrow({ m_sourceId = 88 }, {}, wrapOps, ctx)
        EEex_UDToPtr = origPtr
        check(hit == "HASTE" and backing[1].m_duration == 12345 and backing[2].m_duration == 50000,
            "mixed-dispellability SPWI305A expires op=16 across separate wrapper objects via EEex_UDToPtr")
    end

    return checks
end
