-- Unified functional-group Dispel / Remove Magic, Arrow of Dispelling, and Lesser Breach
-- runtime for chriz-bg-magic (BG2:EE / EET 2.7.3.0 with EEex v1.2.0 or v1.3.1).
-- Core logic lives in CBMDispel so it can be unit-tested under both Lua 5.3 and LuaJIT 2.1.

CBMDispel = CBMDispel or {}
local D = CBMDispel

local DISPEL_SCREEN_STATE = %CBM_DISPEL_SCREEN_STATE%
local SECTYPE_HASTE = %CBM_SECTYPE_HASTE%
local SECTYPE_SLOW = %CBM_SECTYPE_SLOW%

local SECTYPE_SPELL_PROT = 1
local SECTYPE_SPECIFIC_PROT = 2
local SECTYPE_ILLUSION_PROT = 3
local SECTYPE_COMBAT_PROT = 7
local SECTYPE_OFFENSIVE = 10
local SECTYPE_DISABLING = 11

local STRREF_EFFECTS_DISPELLED = 14056
local STRREF_COMBAT_DISPELLED = 40690
local POTION_BASELINE_LEVEL = 6
local ABSOLUTE_TIMING = 4096

local STATIC_ALIASES = {
    SPWI305A = "SPWI305",
    SPWI613A = "SPWI613",
    CBHI613A = "SPWI613",
    SPWI312A = "SPWI312",
    SPPR203D = "SPPR203",
    SPPR203E = "SPPR203",
    ["#PRAYERG"] = "SPPR313",
    ["#PRAYERB"] = "SPPR313",
    DWSW305 = "SPWI305",
    DWSW613 = "SPWI613",
    DWSW418 = "SPWI418",
    DWSW403 = "SPWI403",
    DWSW311 = "SPWI311",
    DWSP730 = "SPPR730",
    DWWP418 = "SPWI418",
    DWWI418 = "SPWI418",
    DWWP403 = "SPWI403",
    DWWI403 = "SPWI403",
}

local DEBUFF_OPCODES = {
    [5] = true, [24] = true, [25] = true, [38] = true, [39] = true, [40] = true,
    [45] = true, [60] = true, [74] = true, [76] = true, [78] = true, [80] = true,
    [109] = true, [128] = true, [157] = true, [158] = true, [175] = true,
    [185] = true, [210] = true, [213] = true, [217] = true,
}

local LEFTOVER_OPCODES = {
    [50] = true, [61] = true, [142] = true, [174] = true, [215] = true,
}

local COMBAT_TIE_PRIORITY = {
    WEAPON_IMM = 5,
    SKINS = 4,
    ARCANE_ARMOR = 3,
    MISSILE_PROT = 2,
}

local KNOWN_SPELL_LEVELS = {
    SPWI102 = 1, SPWI113 = 1, SPWI120 = 1,
    SPWI201 = 2, SPWI206 = 2, SPWI209 = 2, SPWI210 = 2, SPWI212 = 2, SPWI214 = 2, SPWI298 = 2,
    SPWI305 = 3, SPWI307 = 3, SPWI311 = 3, SPWI312 = 3, SPWI317 = 3, SPWI319 = 3, SPWI320 = 3,
    SPWI403 = 4, SPWI405 = 4, SPWI408 = 4, SPWI414 = 4, SPWI418 = 4,
    SPWI505 = 5, SPWI511 = 5, SPWI512 = 5, SPWI517 = 5,
    SPWI603 = 6, SPWI606 = 6, SPWI607 = 6, SPWI611 = 6, SPWI613 = 6,
    SPWI702 = 7, SPWI708 = 7,
    SPWI803 = 8, SPWI808 = 8,
    SPWI907 = 9,
    SPPR101 = 1, SPPR107 = 1, SPPR108 = 1, SPPR113 = 1,
    SPPR202 = 2, SPPR203 = 2, SPPR214 = 2,
    SPPR306 = 3, SPPR312 = 3, SPPR313 = 3,
    SPPR406 = 4, SPPR407 = 4, SPPR408 = 4, SPPR412 = 4,
    SPPR506 = 5, SPPR507 = 5, SPPR513 = 5, SPPR516 = 5,
    SPPR711 = 7, SPPR730 = 7,
    SPCL213 = 1, SPCL222 = 1, SPCL237 = 4,
    SPRA303 = 3,
}

local INSTALLED_RESREFS = {
    EMOTION_COURAGE = "%CBM_RES_EMOTION_COURAGE%",
    EMOTION_HOPE = "%CBM_RES_EMOTION_HOPE%",
    RIGHTEOUS_WRATH = "%CBM_RES_RIGHTEOUS_WRATH%",
    BLOOD_RAGE = "%CBM_RES_BLOOD_RAGE%",
    ANIMAL_RAGE = "%CBM_RES_ANIMAL_RAGE%",
    RECITATION = "%CBM_RES_RECITATION%",
    CURSE = "%CBM_RES_CURSE%",
    UNHOLY_BLIGHT = "%CBM_RES_UNHOLY_BLIGHT%",
    ENTROPY_SHIELD = "%CBM_RES_ENTROPY_SHIELD%",
    PROT_COLD_PRIEST = "%CBM_RES_PROT_COLD_PRIEST%",
    PROT_ACID_PRIEST = "%CBM_RES_PROT_ACID_PRIEST%",
    MASS_REGEN_CBM = "%CBM_RES_MASS_REGEN_CBM%",
    MASS_REGEN_IWD = "%CBM_RES_MASS_REGEN_IWD%",
    TROLLISH_FORT = "%CBM_RES_TROLLISH_FORT%",
    LESSER_BREACH = "%CBM_RES_LESSER_BREACH%",
}

local function upperStr(val)
    if not val then return "" end
    if type(val) == "string" then return val:upper() end
    return (val:get() or ""):upper()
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

local function isPending(effect)
    local timing = band(effect.m_durationType or 0, 0xFF)
    return timing >= 3 and timing <= 8
end

local function isDispellable(effect)
    return band(effect.m_flags or 0, 1) ~= 0
end

local function buildSpellGroupTable(installed)
    local map = {}
    local function add(res, group, tier, isCombat, isDebuff)
        if not res or res == "" or res == "NONE" then return end
        map[res:upper()] = {
            group = group,
            tier = tier,
            isCombat = isCombat or false,
            isDebuff = isDebuff or false,
        }
    end

    -- Tier 1: Combat Protections
    for _, res in ipairs({ "SPWI511", "SPWI611", "SPWI708", "SPWI808", "SPWI907" }) do
        add(res, "WEAPON_IMM", 1, true, false)
    end
    for _, res in ipairs({ "SPWI408", "SPPR506" }) do
        add(res, "SKINS", 1, true, false)
    end
    for _, res in ipairs({ "SPWI102", "SPWI317", "SPWI414" }) do
        add(res, "ARCANE_ARMOR", 1, true, false)
    end
    for _, res in ipairs({ "SPWI311", "SPRA303" }) do
        add(res, "MISSILE_PROT", 1, true, false)
    end

    -- Tier 2: Specific & Illusion Protections
    for _, res in ipairs({ "SPWI418", "SPWI403", "SPPR730", "SPCL237", "1TARSS" }) do
        add(res, "FIRESHIELD", 2, false, false)
    end
    for _, res in ipairs({ "SPWI319", "SPPR306" }) do
        add(res, "PROT_FIRE", 2, false, false)
    end
    add("SPWI320", "PROT_COLD", 2, false, false)
    add(installed.PROT_COLD_PRIEST, "PROT_COLD", 2, false, false)
    add("SPWI517", "PROT_ACID", 2, false, false)
    add(installed.PROT_ACID_PRIEST, "PROT_ACID", 2, false, false)
    for _, res in ipairs({ "SPWI512", "SPPR407" }) do
        add(res, "PROT_ELEC", 2, false, false)
    end
    for _, res in ipairs({ "SPWI606", "SPWI702", "SPWI803" }) do
        add(res, "PROT_ENERGY", 2, false, false)
    end
    for _, res in ipairs({ "SPWI113", "SPPR107", "SPPR408", "SPCL213" }) do
        add(res, "PROT_EVIL", 2, false, false)
    end
    for _, res in ipairs({ "SPWI210", "SPPR108", "SPCL222" }) do
        add(res, "RESIST_FEAR", 2, false, false)
    end
    for _, res in ipairs({ "SPWI212", "SPWI298", "SPWI120" }) do
        add(res, "IMAGES", 2, false, false)
    end
    for _, res in ipairs({ "SPWI206", "SPWI307", "SPWI405", "SPWI505", "SPWI607", "SPPR516", "POTN10", "RING05", "RING42" }) do
        add(res, "INVIS", 2, false, false)
    end
    for _, res in ipairs({ "SPWI201", "SPPR406" }) do
        add(res, "DODGE", 2, false, false)
    end

    -- Tier 3: Active Buffs
    for _, res in ipairs({ "SPWI305", "SPWI613", "SPIN572", "POTN14" }) do
        add(res, "HASTE", 3, false, false)
    end
    add("SPPR101", "FAVOR", 3, false, false)
    add("SPPR313", "FAVOR", 3, false, false)
    add(installed.RECITATION, "FAVOR", 3, false, false)
    add(installed.EMOTION_COURAGE, "MORALE", 3, false, false)
    add(installed.EMOTION_HOPE, "MORALE", 3, false, false)
    add(installed.RIGHTEOUS_WRATH, "MORALE", 3, false, false)
    add("SPWI209", "LUCK", 3, false, false)
    add("SPPR202", "DEFLECTION_SAVE", 3, false, false)
    add(installed.ENTROPY_SHIELD, "DEFLECTION_SAVE", 3, false, false)
    for _, res in ipairs({ "SPWI603", "SPPR412", "SPPR513", "SPPR507", "SPPR214", "SPWI214", "SPPR312" }) do
        add(res, "TRANSFORM", 3, false, false)
    end
    add(installed.BLOOD_RAGE, "TRANSFORM", 3, false, false)
    add(installed.ANIMAL_RAGE, "TRANSFORM", 3, false, false)
    add("SPPR711", "REGEN", 3, false, false)
    add(installed.MASS_REGEN_CBM, "REGEN", 3, false, false)
    add(installed.MASS_REGEN_IWD, "REGEN", 3, false, false)
    add(installed.TROLLISH_FORT, "REGEN", 3, false, false)

    -- Debuffs
    add("SPPR113", "CURSE", 3, false, true)
    add(installed.CURSE, "CURSE", 3, false, true)
    add(installed.UNHOLY_BLIGHT, "CURSE", 3, false, true)
    add("SPWI312", "SLOW", 3, false, true)

    return map
end

local function makeContext(opts)
    opts = opts or {}
    local installed = opts.installed or INSTALLED_RESREFS
    local cbmBonusMap = opts.cbmBonusMap or {}
    local spellLevelFn = opts.getSpellLevel
    local spellMap = buildSpellGroupTable(installed)

    local function resolveRoot(srcRes)
        local r = upperStr(srcRes)
        if r == "" then return "" end
        if cbmBonusMap[r] then r = cbmBonusMap[r] end
        if STATIC_ALIASES[r] then r = STATIC_ALIASES[r] end
        if r:match("^DWSW(%d%d%d)$") then
            r = "SPWI" .. r:sub(5)
        elseif r:match("^DWSP(%d%d%d)$") then
            r = "SPPR" .. r:sub(5)
        end
        return r
    end

    local function getSpellLevel(rootRes, fallback)
        if spellLevelFn then
            local lvl = spellLevelFn(rootRes, fallback)
            if lvl and lvl > 0 then return lvl end
        end
        if KNOWN_SPELL_LEVELS[rootRes] then
            return KNOWN_SPELL_LEVELS[rootRes]
        end
        return fallback or 0
    end

    local function classify(effect)
        local rawSrc = upperStr(effect.m_sourceRes)
        if rawSrc == "SPWI510" or rawSrc == "CBHDSRM" or rawSrc == "SPWI513C" then
            return nil
        end
        local sec = effect.m_secondaryType or 0
        if sec == SECTYPE_SPELL_PROT then
            return nil
        end

        local root = resolveRoot(rawSrc)
        local tag = upperStr(effect.m_res)
        local op = effect.m_effectId or 0

        -- Tag-driven classification from cbmagic_bonus takes priority for typed payloads
        if tag == "CBTFAVOR" then
            return { group = "FAVOR", tier = 3, isCombat = false, isDebuff = false, root = root }
        elseif tag == "CBTMORAL" then
            return { group = "MORALE", tier = 3, isCombat = false, isDebuff = false, root = root }
        elseif tag == "CBTLUCK" then
            return { group = "LUCK", tier = 3, isCombat = false, isDebuff = false, root = root }
        elseif tag == "CBTDODGE" then
            return { group = "DODGE", tier = 2, isCombat = false, isDebuff = false, root = root }
        elseif tag == "CBTDEFLE" then
            return { group = "DEFLECTION_SAVE", tier = 3, isCombat = false, isDebuff = false, root = root }
        elseif tag == "CBTCURSE" then
            return { group = "CURSE", tier = 3, isCombat = false, isDebuff = true, root = root }
        elseif tag == "CBTAPR" then
            if root ~= "" and root == upperStr(installed.RIGHTEOUS_WRATH) then
                return { group = "MORALE", tier = 3, isCombat = false, isDebuff = false, root = root }
            end
            return { group = "HASTE", tier = 3, isCombat = false, isDebuff = false, root = root }
        end

        -- Special handling for Chant (bad Chant is SPPR203E, good Chant is SPPR203D)
        if rawSrc == "SPPR203E" then
            return { group = "BAD_CHANT", tier = 3, isCombat = false, isDebuff = true, root = "SPPR203" }
        elseif rawSrc == "SPPR203D" or rawSrc == "SPPR203" then
            return { group = "FAVOR", tier = 3, isCombat = false, isDebuff = false, root = "SPPR203" }
        end

        local known = root ~= "" and spellMap[root] or nil
        if known then
            return {
                group = known.group,
                tier = known.tier,
                isCombat = known.isCombat,
                isDebuff = known.isDebuff,
                root = root,
            }
        end

        if SECTYPE_HASTE >= 0 and sec == SECTYPE_HASTE then
            return { group = "HASTE", tier = 3, isCombat = false, isDebuff = false, root = root }
        end
        if (SECTYPE_SLOW >= 0 and sec == SECTYPE_SLOW) or op == 40 then
            return { group = "SLOW", tier = 3, isCombat = false, isDebuff = true, root = root }
        end

        local keyRes = (root ~= "" and root) or ("ANON_" .. tostring(effect.m_sourceId or 0))
        if sec == SECTYPE_COMBAT_PROT then
            return { group = "COMBAT:" .. keyRes, tier = 1, isCombat = true, isDebuff = false, root = root }
        elseif sec == SECTYPE_SPECIFIC_PROT or sec == SECTYPE_ILLUSION_PROT then
            return { group = "SHIELD:" .. keyRes, tier = 2, isCombat = false, isDebuff = false, root = root }
        end

        local debuff = DEBUFF_OPCODES[op] or (sec == SECTYPE_OFFENSIVE) or (sec == SECTYPE_DISABLING)
        return { group = "OTHER:" .. keyRes, tier = 3, isCombat = false, isDebuff = debuff, root = root }
    end

    return {
        installed = installed,
        resolveRoot = resolveRoot,
        getSpellLevel = getSpellLevel,
        classify = classify,
    }
end

local function collectGroups(sprite, ops, ctx, mode)
    local groups = {}
    local order = {}
    local effects = ops.getTimedEffects(sprite)

    for _, ef in ipairs(effects) do
        local done = ef.m_done or 0
        local durType = ef.m_durationType or 0
        if done == 0 and durType ~= 9 and not isPending(ef) then
            local allow = (mode == "breach") or isDispellable(ef)
            if allow then
                local info = ctx.classify(ef)
                if info then
                    local rawSrc = upperStr(ef.m_sourceRes)
                    local spellLvl = ctx.getSpellLevel(info.root ~= "" and info.root or rawSrc, ef.m_spellLevel or 0)
                    local include = true
                    if mode == "breach" then
                        include = info.isCombat and (spellLvl <= 6)
                    elseif mode == "arrow" then
                        include = not info.isDebuff
                    end
                    if include then
                        local g = groups[info.group]
                        if not g then
                            g = {
                                key = info.group,
                                tier = info.tier,
                                isCombat = info.isCombat,
                                isDebuff = info.isDebuff,
                                maxSpellLevel = 0,
                                maxCasterLevel = 0,
                                sources = {},
                                effects = {},
                            }
                            groups[info.group] = g
                            order[#order + 1] = g
                        end
                        if spellLvl > g.maxSpellLevel then
                            g.maxSpellLevel = spellLvl
                        end
                        local cLvl = ef.m_casterLevel or 0
                        if cLvl > g.maxCasterLevel then
                            g.maxCasterLevel = cLvl
                        end
                        if rawSrc ~= "" then
                            g.sources[rawSrc] = true
                        end
                        g.effects[#g.effects + 1] = ef
                    end
                end
            end
        end
    end

    -- Propagate debuff flag if any effect in an OTHER:* group was harmful
    for _, g in ipairs(order) do
        if g.key:sub(1, 6) == "OTHER:" then
            for _, ef in ipairs(g.effects) do
                local op = ef.m_effectId or 0
                local sec = ef.m_secondaryType or 0
                if DEBUFF_OPCODES[op] or sec == SECTYPE_OFFENSIVE or sec == SECTYPE_DISABLING then
                    g.isDebuff = true
                    break
                end
            end
        end
    end

    if mode == "arrow" then
        local filtered = {}
        for _, g in ipairs(order) do
            if not g.isDebuff then
                filtered[#filtered + 1] = g
            end
        end
        return filtered
    end
    return order
end

local function effectIdentity(ef)
    if EEex_UDToPtr then
        local ok, ptr = pcall(EEex_UDToPtr, ef)
        if ok and ptr and ptr ~= 0 then
            return ptr
        end
    end
    return ef
end

local function stripGroup(sprite, group, ops, sourceId)
    local allEffects = ops.getTimedEffects(sprite)
    local now = ops.getWorldTime()

    -- Determine per-source whether any undispellable gameplay effect shares the same m_sourceRes
    local hasUndispellable = {}
    for _, ef in ipairs(allEffects) do
        local done = ef.m_done or 0
        local durType = ef.m_durationType or 0
        if done == 0 and durType ~= 9 and not isDispellable(ef) and not LEFTOVER_OPCODES[ef.m_effectId or 0] then
            local src = upperStr(ef.m_sourceRes)
            if src ~= "" then
                hasUndispellable[src] = true
            end
        end
    end

    local endedSources = {}
    local targetEffectSet = {}
    for _, ef in ipairs(group.effects) do
        targetEffectSet[effectIdentity(ef)] = true
    end

    for src in pairs(group.sources) do
        if not hasUndispellable[src] then
            ops.removeResource(sprite, src, sourceId)
        else
            endedSources[src] = true
        end
    end

    local kept = {}
    local leftovers = {}
    for _, ef in ipairs(allEffects) do
        local src = upperStr(ef.m_sourceRes)
        local key = src .. "|" .. tostring(ef.m_sourceId or 0)
        if targetEffectSet[effectIdentity(ef)] and (src == "" or endedSources[src]) then
            if isPending(ef) then
                ef.m_done = 1
            else
                ef.m_durationType = ABSOLUTE_TIMING
                ef.m_duration = now
            end
            endedSources[key] = true
        elseif src == "" or endedSources[src] then
            if LEFTOVER_OPCODES[ef.m_effectId or 0] then
                leftovers[#leftovers + 1] = ef
            elseif (ef.m_done or 0) == 0 and (ef.m_durationType or 0) ~= 9 then
                kept[key] = true
            end
        end
    end

    for _, ef in ipairs(leftovers) do
        local key = upperStr(ef.m_sourceRes) .. "|" .. tostring(ef.m_sourceId or 0)
        if endedSources[key] and not kept[key] then
            if isPending(ef) then
                ef.m_done = 1
            else
                ef.m_durationType = ABSOLUTE_TIMING
                ef.m_duration = now
            end
        end
    end

    ops.markNewEffect(sprite)
end

function D.dispelChance(dispelLevel, groupLevel)
    local effGroupLevel = (groupLevel and groupLevel > 0) and groupLevel or POTION_BASELINE_LEVEL
    local raw = 50 + 5 * (dispelLevel - effGroupLevel)
    if raw < 10 then return 10 end
    if raw > 90 then return 90 end
    return raw
end

function D.runDispel(effect, sprite, ops, ctx, rng)
    ctx = ctx or makeContext()
    rng = rng or math.random
    if DISPEL_SCREEN_STATE >= 0 and ops.hasSpellState(sprite, DISPEL_SCREEN_STATE) then
        return 0
    end

    local dispelLevel = effect.m_effectAmount or 0
    if dispelLevel <= 0 then
        dispelLevel = effect.m_casterLevel or 1
    end
    if dispelLevel <= 0 then
        dispelLevel = 1
    end

    local groups = collectGroups(sprite, ops, ctx, "dispel")
    local stripped = 0
    for _, g in ipairs(groups) do
        local chance = D.dispelChance(dispelLevel, g.maxCasterLevel)
        if rng(1, 100) <= chance then
            stripGroup(sprite, g, ops, effect.m_sourceId)
            stripped = stripped + 1
        end
    end

    if stripped > 0 then
        ops.displayString(sprite, STRREF_EFFECTS_DISPELLED, effect.m_sourceId)
    end
    return stripped
end

function D.runArrow(effect, sprite, ops, ctx, rng)
    ctx = ctx or makeContext()
    rng = rng or math.random
    if DISPEL_SCREEN_STATE >= 0 and ops.hasSpellState(sprite, DISPEL_SCREEN_STATE) then
        return nil
    end

    local groups = collectGroups(sprite, ops, ctx, "arrow")
    if #groups == 0 then
        return nil
    end

    local bestTier = 99
    for _, g in ipairs(groups) do
        if g.tier < bestTier then
            bestTier = g.tier
        end
    end

    local topLevel = -1
    local candidates = {}
    for _, g in ipairs(groups) do
        if g.tier == bestTier then
            if g.maxSpellLevel > topLevel then
                topLevel = g.maxSpellLevel
                candidates = { g }
            elseif g.maxSpellLevel == topLevel then
                candidates[#candidates + 1] = g
            end
        end
    end

    local chosen = candidates[rng(1, #candidates)]
    stripGroup(sprite, chosen, ops, effect.m_sourceId)
    ops.displayString(sprite, STRREF_EFFECTS_DISPELLED, effect.m_sourceId)
    return chosen.key
end

function D.runLesserBreach(effect, sprite, ops, ctx)
    ctx = ctx or makeContext()
    if DISPEL_SCREEN_STATE >= 0 and ops.hasSpellState(sprite, DISPEL_SCREEN_STATE) then
        return nil
    end

    local groups = collectGroups(sprite, ops, ctx, "breach")
    if #groups == 0 then
        return nil
    end

    local best = nil
    local bestScore = -1
    for _, g in ipairs(groups) do
        local prio = COMBAT_TIE_PRIORITY[g.key] or 1
        local score = g.maxSpellLevel * 10 + prio
        if score > bestScore then
            bestScore = score
            best = g
        end
    end

    if not best then
        return nil
    end

    stripGroup(sprite, best, ops, effect.m_sourceId)
    ops.breachFeedback(sprite, effect.m_sourceId)
    return best.key
end

D.makeContext = makeContext

if not (EEex_Utility_IterateCPtrList and EEex_GameObject_ApplyEffect and EEex_Sprite_GetSpellState) then
    return
end

local runtimeBonusMap = nil
local runtimeSpellLevelCache = {}

local function getRuntimeBonusMap()
    if runtimeBonusMap then return runtimeBonusMap end
    runtimeBonusMap = {}
    if EEex_Resource_Load2DA then
        pcall(function()
            local arr = EEex_Resource_Load2DA("CBMBONUS")
            if arr then
                local _, lastRow = arr:getMaxIndices()
                local rootCol = arr:findColumnLabel("ROOT")
                local privCol = arr:findColumnLabel("PRIVATE")
                if rootCol >= 0 and privCol >= 0 then
                    for r = 0, lastRow do
                        local root = upperStr(arr:getAtPoint(rootCol, r))
                        local priv = upperStr(arr:getAtPoint(privCol, r))
                        if root ~= "" and root ~= "*" and priv ~= "" and priv ~= "*" then
                            runtimeBonusMap[priv] = root
                        end
                    end
                end
            end
        end)
    end
    return runtimeBonusMap
end

local function getRuntimeSpellLevel(res, fallback)
    if not res or res == "" then return fallback or 0 end
    if KNOWN_SPELL_LEVELS[res] then return KNOWN_SPELL_LEVELS[res] end
    if runtimeSpellLevelCache[res] ~= nil then
        local cached = runtimeSpellLevelCache[res]
        return cached > 0 and cached or (fallback or 0)
    end
    local lvl = 0
    if EEex_Resource_Demand then
        local ok, hdr = pcall(EEex_Resource_Demand, res, "SPL")
        if ok and hdr then
            local ok2, v = pcall(function() return hdr.spellLevel end)
            if ok2 and type(v) == "number" then
                lvl = v
            end
        end
    end
    runtimeSpellLevelCache[res] = lvl
    return lvl > 0 and lvl or (fallback or 0)
end

local runtimeOps = {
    hasSpellState = function(sprite, stateId)
        return EEex_Sprite_GetSpellState(sprite, stateId)
    end,
    getTimedEffects = function(sprite)
        local list = {}
        EEex_Utility_IterateCPtrList(sprite.m_timedEffectList, function(ef)
            list[#list + 1] = ef
        end)
        return list
    end,
    getWorldTime = function()
        return EngineGlobals.g_pBaldurChitin.m_pObjectGame.m_worldTime.m_gameTime
    end,
    removeResource = function(sprite, resref, sourceId)
        EEex_GameObject_ApplyEffect(sprite, {
            effectID = 321,
            dwFlags = 0,
            durationType = 1,
            m_flags = 2,
            res = resref,
            targetType = 2,
            sourceID = sourceId or sprite.m_id,
            sourceTarget = sprite.m_id,
        })
    end,
    markNewEffect = function(sprite)
        sprite.m_newEffect = 1
    end,
    displayString = function(sprite, strref, sourceId)
        EEex_GameObject_ApplyEffect(sprite, {
            effectID = 139,
            effectAmount = strref,
            durationType = 1,
            m_flags = 2,
            targetType = 2,
            sourceID = sourceId or sprite.m_id,
            sourceTarget = sprite.m_id,
        })
    end,
    breachFeedback = function(sprite, sourceId)
        local sid = sourceId or sprite.m_id
        EEex_GameObject_ApplyEffect(sprite, {
            effectID = 215,
            dwFlags = 1,
            durationType = 0,
            duration = 2,
            m_flags = 2,
            res = "SPATTCK1",
            targetType = 2,
            sourceID = sid,
            sourceTarget = sprite.m_id,
        })
        EEex_GameObject_ApplyEffect(sprite, {
            effectID = 139,
            effectAmount = STRREF_COMBAT_DISPELLED,
            durationType = 1,
            m_flags = 2,
            targetType = 2,
            sourceID = sid,
            sourceTarget = sprite.m_id,
        })
    end,
}

local function runtimeContext()
    return makeContext({
        installed = INSTALLED_RESREFS,
        cbmBonusMap = getRuntimeBonusMap(),
        getSpellLevel = getRuntimeSpellLevel,
    })
end

local lastInvokeTick = nil
local seenInvokePtrs = {}

local function claimOp402(effect)
    if effect.m_done and effect.m_done ~= 0 then
        return false
    end
    effect.m_done = 1
    if EEex_UDToPtr then
        local okPtr, ptr = pcall(EEex_UDToPtr, effect)
        if okPtr and ptr and ptr ~= 0 then
            local now = runtimeOps.getWorldTime()
            if lastInvokeTick ~= now then
                lastInvokeTick = now
                seenInvokePtrs = {}
            end
            if seenInvokePtrs[ptr] then
                return false
            end
            seenInvokePtrs[ptr] = true
        end
    end
    return true
end

function CBMDISP(effect, targetSprite)
    if not claimOp402(effect) then return end
    local ok, err = pcall(D.runDispel, effect, targetSprite, runtimeOps, runtimeContext())
    if not ok then print("CBMDISP: " .. tostring(err)) end
end

function CBMAROW(effect, targetSprite)
    if not claimOp402(effect) then return end
    local ok, err = pcall(D.runArrow, effect, targetSprite, runtimeOps, runtimeContext())
    if not ok then print("CBMAROW: " .. tostring(err)) end
end

function CBMLBRC(effect, targetSprite)
    if not claimOp402(effect) then return end
    local ok, err = pcall(D.runLesserBreach, effect, targetSprite, runtimeOps, runtimeContext())
    if not ok then print("CBMLBRC: " .. tostring(err)) end
end
