-- Scroll-unlocked arcane innates, HLAs (Time Stop & Wish), and 7-choice / non-Wish-rest Wish rules.
-- LuaJIT 2.1 + Lua 5.3 compatible (no bitwise operators; uses EEex_BAnd).

local SCROLL_INNATES_ENABLED = (%cbm_ini_scroll_arcane_innates% ~= 0)
local WISH_CHOICES = %cbm_ini_wish_choices%
local CBM_TS_NAME_REF = %CBM_TS_NAME_REF%
local CBM_TS_DESC_READY = %CBM_TS_DESC_READY%
local CBM_TS_DESC_LOCKED = %CBM_TS_DESC_LOCKED%
local CBM_WS_NAME_REF = %CBM_WS_NAME_REF%
local CBM_WS_DESC_READY = %CBM_WS_DESC_READY%
local CBM_WS_DESC_LOCKED = %CBM_WS_DESC_LOCKED%

CBMScrollUnlocks = CBMScrollUnlocks or {}
local U = CBMScrollUnlocks

U.SCROLL_INNATES_ENABLED = SCROLL_INNATES_ENABLED
U.WISH_CHOICES = WISH_CHOICES
U._feedbackLog = U._feedbackLog or {}

U.SPELLS = {
    { key = "420", spell = "SPWI420", innate = "CBMI420",  reqLevel = 4, hla = false, label = "Minor Sequencer",   ordinal = "4th" },
    { key = "617", spell = "SPWI617", innate = "CBMI617",  reqLevel = 6, hla = false, label = "Contingency",       ordinal = "6th" },
    { key = "710", spell = "SPWI710", innate = "CBMI710",  reqLevel = 7, hla = false, label = "Spell Sequencer",   ordinal = "7th" },
    { key = "809", spell = "SPWI809", innate = "CBMI809",  reqLevel = 8, hla = false, label = "Spell Trigger",     ordinal = "8th" },
    { key = "908", spell = "SPWI908", innate = "CBMI908",  reqLevel = 9, hla = false, label = "Chain Contingency", ordinal = "9th" },
    { key = "909", spell = "SPWI909", innate = "CBMHTSTP", reqLevel = 9, hla = true,  label = "Time Stop",         ordinal = "9th",
      hlaNameRef = CBM_TS_NAME_REF, hlaReadyDesc = CBM_TS_DESC_READY, hlaLockedDesc = CBM_TS_DESC_LOCKED },
    { key = "919", spell = "SPWI919", innate = "CBMHWISH", reqLevel = 9, hla = true,  label = "Wish",              ordinal = "9th",
      hlaNameRef = CBM_WS_NAME_REF, hlaReadyDesc = CBM_WS_DESC_READY, hlaLockedDesc = CBM_WS_DESC_LOCKED },
}

U.BY_KEY = {}
U.BY_SPELL = {}
for _, spec in ipairs(U.SPELLS) do
    U.BY_KEY[spec.key] = spec
    U.BY_KEY[tonumber(spec.key)] = spec
    U.BY_SPELL[spec.spell] = spec
end

U.SCROLL_TO_KEY = {
%CBM_SCROLL_TO_KEY_LUA%
}

-- Fallback thresholds if MXSPL*.2DA cannot be loaded in a stripped test fixture.
local FALLBACK_REQ = {
    MXSPLWIZ = { 1, 3, 5, 7, 9, 12, 14, 16, 18 },
    MXSPLSRS = { 1, 4, 6, 8, 10, 12, 14, 16, 18 },
    MXSPLBRD = { 2, 4, 7, 10, 13, 16, 99, 99, 99 },
}

-- Vanilla BG2:EE WISH.2DA fallback columns (rows 1..27, omitting '*' placeholders).
local FALLBACK_WISH_COLS = {
    [1] = { 23, 24, 25, 26, 27, 28, 29, 32, 34, 35, 36, 37, 14, 17, 18, 19, 20, 1, 2, 3, 4, 5, 6, 7, 8, 9 },
    [2] = { 23, 24, 10, 26, 27, 11, 29, 32, 34, 35, 36, 37, 14, 17, 18, 19, 20, 1, 2, 3, 4, 5, 6, 7, 8, 9, 13, 21 },
    [3] = { 23, 24, 25, 33, 22, 28, 29, 32, 15, 35, 10, 21, 12, 17, 13, 19, 20, 1, 2, 3, 4, 5, 6, 7, 8, 9, 15, 16 },
    [4] = { 22, 24, 30, 26, 27, 16, 33, 11, 15, 21, 9, 31, 14, 17, 18, 19, 20, 12, 13, 3, 4, 5, 6, 7, 8 },
}

-- Arcane part classes: { tableName, levelStatID, dualInactiveBit } (matching M_CBMSIM.lua).
local ARCANE_PARTS = {
    [1]  = { "MXSPLWIZ", 34, 0x10 }, -- MAGE
    [5]  = { "MXSPLBRD", 34, 0x00 }, -- BARD
    [7]  = { "MXSPLWIZ", 68, 0x10 }, -- FIGHTER_MAGE
    [10] = { "MXSPLWIZ", 68, 0x10 }, -- FIGHTER_MAGE_THIEF
    [13] = { "MXSPLWIZ", 34, 0x10 }, -- MAGE_THIEF
    [14] = { "MXSPLWIZ", 68, 0x10 }, -- CLERIC_MAGE
    [17] = { "MXSPLWIZ", 68, 0x10 }, -- FIGHTER_MAGE_CLERIC
    [19] = { "MXSPLSRS", 34, 0x10 }, -- SORCERER
}

local cbmInMagicalRest = false
local cbmMagicalRestTick = nil
local cbmRealRestPending = {}
local mxsplCache = {}

local function spriteIdKey(sprite)
    if type(sprite) == "table" and sprite.m_id ~= nil then
        return sprite.m_id
    end
    local ok, id = pcall(function() return sprite.m_id end)
    return (ok and id ~= nil) and id or sprite
end

local function band(a, b)
    if EEex_BAnd then return EEex_BAnd(a, b) end
    a, b = math.floor(a or 0), math.floor(b or 0)
    local r, p = 0, 1
    while a > 0 and b > 0 do
        if (a % 2 == 1) and (b % 2 == 1) then r = r + p end
        a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
    end
    return r
end

local function getLocal(sprite, name)
    if sprite.getLocalInt then
        local ok, v = pcall(function() return sprite:getLocalInt(name) end)
        if ok and v ~= nil then return v end
    end
    if EEex_Sprite_GetLocalInt then
        return EEex_Sprite_GetLocalInt(sprite, name) or 0
    end
    return 0
end

local function setLocal(sprite, name, value)
    if sprite.setLocalInt then
        pcall(function() sprite:setLocalInt(name, value) end)
        return
    end
    if EEex_Sprite_SetLocalInt then
        EEex_Sprite_SetLocalInt(sprite, name, value)
    end
end

local function isPartyMember(sprite)
    if not sprite then return false end
    if EEex_Sprite_GetCharacterIndex then
        local ok, idx = pcall(EEex_Sprite_GetCharacterIndex, sprite)
        if ok and type(idx) == "number" then return idx >= 0 end
    end
    local ok, idx = pcall(function() return sprite:getPortraitIndex() end)
    if ok and type(idx) == "number" then return idx >= 0 end
    return false
end

local function applySpellOpcode(sprite, opcode, spellRes)
    if not EEex_GameObject_ApplyEffect then return end
    local sid = spriteIdKey(sprite)
    EEex_GameObject_ApplyEffect(sprite, {
        effectID = opcode,
        res = spellRes,
        durationType = 1,
        sourceID = sid,
        sourceTarget = sid,
    })
end

local function slotsFromTable(tableName, level, reqLevel)
    if level <= 0 then return 0 end
    if mxsplCache[tableName] == nil then
        local loaded = false
        if EEex_Resource_Load2DA then
            local ok, arr = pcall(EEex_Resource_Load2DA, tableName)
            if ok and arr then
                local map = {}
                for row in arr:getRowTableItr(true) do
                    local lvlNum = tonumber(row[1])
                    if lvlNum then
                        map[lvlNum] = {}
                        for spLvl = 1, 9 do
                            map[lvlNum][spLvl] = tonumber(row[spLvl + 1]) or 0
                        end
                    end
                end
                if EEex_Resource_Free2DA then pcall(EEex_Resource_Free2DA, arr) end
                mxsplCache[tableName] = map
                loaded = true
            end
        end
        if not loaded then mxsplCache[tableName] = false end
    end
    local tbl = mxsplCache[tableName]
    if tbl then
        local row = tbl[level]
        if not row then
            local best = 0
            for k in pairs(tbl) do
                if k <= level and k > best then best = k end
            end
            row = tbl[best]
        end
        return (row and row[reqLevel]) or 0
    end
    local fb = FALLBACK_REQ[tableName]
    return (fb and level >= (fb[reqLevel] or 99)) and 1 or 0
end

function U.hasArcaneSlotAtLevel(sprite, reqLevel)
    if not sprite then return false end
    local classId = nil
    local okClass, cid = pcall(function() return sprite.m_typeAI.m_Class end)
    if okClass and type(cid) == "number" then classId = cid end
    if classId == nil then
        local okC2, c2 = pcall(function() return sprite.m_class end)
        if okC2 and type(c2) == "number" then classId = c2 end
    end
    local part = ARCANE_PARTS[classId]
    if part then
        local tableName, statId, inactiveBit = part[1], part[2], part[3]
        local dualInactive = false
        if inactiveBit ~= 0 then
            local okFlags, flags = pcall(function() return sprite.m_baseStats.m_flags end)
            if okFlags and type(flags) == "number" and band(flags, inactiveBit) ~= 0 then
                dualInactive = true
            end
        end
        if not dualInactive then
            local level = 0
            if EEex_Sprite_GetStat then
                local okLv, lv = pcall(EEex_Sprite_GetStat, sprite, statId)
                if okLv and type(lv) == "number" then level = lv end
            elseif sprite.getStat then
                level = sprite:getStat(statId) or 0
            end
            if slotsFromTable(tableName, level, reqLevel) > 0 then
                return true
            end
        end
    end
    -- Also honor explicit memorized spell slots (e.g. from scripted overrides or bonus items)
    local okMem = false
    pcall(function()
        if sprite.m_memorizedSpellsMage then
            local list = sprite.m_memorizedSpellsMage:getReference(reqLevel - 1)
            if list and list.GetCount and list:GetCount() > 0 then
                okMem = true
            end
        end
    end)
    return okMem
end

function U.readyInnateCount(sprite, resref)
    if not (sprite and sprite.GetQuickButtons and EEex_Utility_IterateCPtrList) then
        return 0
    end
    local want = resref:upper()
    local total = 0
    local list = sprite:GetQuickButtons(4, false)
    if list then
        EEex_Utility_IterateCPtrList(list, function(button)
            local res = button.m_abilityId and button.m_abilityId.m_res and button.m_abilityId.m_res:get() or ""
            if res:upper() == want then
                total = total + (button.m_count or 0)
            end
        end)
        if EEex_Utility_FreeCPtrList then
            EEex_Utility_FreeCPtrList(list)
        end
    end
    return total
end

local function spriteDisplayName(sprite)
    if not sprite then return nil end
    if sprite.getName then
        local ok, n = pcall(function() return sprite:getName() end)
        if ok and type(n) == "string" and n ~= "" then return n end
    end
    local ok2, n2 = pcall(function() return sprite.m_sName and sprite.m_sName:get() end)
    if ok2 and type(n2) == "string" and n2 ~= "" then return n2 end
    return nil
end

local function emitFeedback(sprite, msg)
    local name = spriteDisplayName(sprite)
    local line = name and (name .. ": " .. msg) or msg
    U._feedbackLog[#U._feedbackLog + 1] = line
    if type(Infinity_DisplayString) == "function" then
        pcall(Infinity_DisplayString, line)
    end
end

function U.syncSprite(sprite)
    if not (SCROLL_INNATES_ENABLED and isPartyMember(sprite)) then
        return
    end
    local sid = spriteIdKey(sprite)
    if cbmRealRestPending[sid] then
        cbmRealRestPending[sid] = nil
        setLocal(sprite, "CBM_WSH_LOCK", 0)
    end

    -- Absorb any newly learned scroll spells (from "Write Magic" or pre-existing saves)
    if sprite.getKnownMageSpellsIterator then
        local toRemove = {}
        for _, _, spellRes in sprite:getKnownMageSpellsIterator(1, 9) do
            local up = spellRes:upper()
            local spec = U.BY_SPELL[up]
            if spec then
                toRemove[up] = spec
            end
        end
        for up, spec in pairs(toRemove) do
            setLocal(sprite, "CBM_SCR_" .. spec.key, 1)
            applySpellOpcode(sprite, 172, up)
        end
    end

    -- Grant unlocked 1x/rest Innates cleanly with CBM_GNT_* gate and one-time log feedback
    for _, spec in ipairs(U.SPELLS) do
        local key = spec.key
        local hasScr = (getLocal(sprite, "CBM_SCR_" .. key) ~= 0)
        if hasScr and getLocal(sprite, "CBM_GNT_" .. key) == 0 then
            local hlaOk = (not spec.hla) or (getLocal(sprite, "CBM_HLA_" .. key) ~= 0)
            local wishOk = (key ~= "919") or (getLocal(sprite, "CBM_WSH_LOCK") == 0)
            if hlaOk and wishOk and U.hasArcaneSlotAtLevel(sprite, spec.reqLevel) then
                setLocal(sprite, "CBM_GNT_" .. key, 1)
                applySpellOpcode(sprite, 171, spec.innate)
            end
        end
        local msgStage = getLocal(sprite, "CBM_MSG_" .. key)
        if getLocal(sprite, "CBM_GNT_" .. key) ~= 0 and msgStage < 2 then
            setLocal(sprite, "CBM_MSG_" .. key, 2)
            emitFeedback(sprite, spec.label .. " unlocked as a 1/rest Special Ability.")
        elseif hasScr and msgStage < 1 then
            setLocal(sprite, "CBM_MSG_" .. key, 1)
            if spec.hla and getLocal(sprite, "CBM_HLA_" .. key) == 0 then
                emitFeedback(sprite, spec.label .. " scroll awakened — select the " .. spec.label .. " High-Level Ability at level-up to unlock its 1/rest Special Ability.")
            else
                emitFeedback(sprite, spec.label .. " scroll learned — unlocks as a 1/rest Special Ability once you can cast " .. spec.ordinal .. "-level arcane spells.")
            end
        end
    end
end

-- Opcode 402: scroll cast wrapper callback (p1 = key int e.g. 420..919).
function CBMSCRL(effect, object)
    effect.m_done = 1
    if not (SCROLL_INNATES_ENABLED and object and isPartyMember(object)) then
        return
    end
    local spec = U.BY_KEY[effect.m_effectAmount]
    if spec then
        setLocal(object, "CBM_SCR_" .. spec.key, 1)
        U.syncSprite(object)
    end
end

-- Opcode 402: Time Stop & Wish passive HLA grants.
function CBMHLAT(effect, object)
    effect.m_done = 1
    if not object then return end
    setLocal(object, "CBM_HLA_909", 1)
    U.syncSprite(object)
end

function CBMHLAW(effect, object)
    effect.m_done = 1
    if not object then return end
    setLocal(object, "CBM_HLA_919", 1)
    U.syncSprite(object)
end

-- Opcode 402: WISH25 SetupWish helper adding extra distinct choices up to WISH_CHOICES.
local function readWishPool(col)
    local pool, seen = {}, {}
    local loaded = false
    if EEex_Resource_Load2DA then
        local ok, arr = pcall(EEex_Resource_Load2DA, "WISH")
        if ok and arr then
            for row in arr:getRowTableItr(true) do
                local id = tonumber(row[col + 1] or "")
                if id and id >= 1 and id <= 37 and not seen[id] then
                    seen[id] = true
                    pool[#pool + 1] = id
                end
            end
            if EEex_Resource_Free2DA then pcall(EEex_Resource_Free2DA, arr) end
            loaded = (#pool > 0)
        end
    end
    if not loaded then
        for _, id in ipairs(FALLBACK_WISH_COLS[col] or FALLBACK_WISH_COLS[4]) do
            if not seen[id] then
                seen[id] = true
                pool[#pool + 1] = id
            end
        end
    end
    return pool
end

local function isWishPowerSet(id)
    if not EEex_GameState_GetGlobalInt then return false end
    local num = string.format("%02d", id)
    if (EEex_GameState_GetGlobalInt("WISHPOWER" .. num) or 0) ~= 0 then
        return true
    end
    if (EEex_GameState_GetGlobalInt("WishPower" .. num) or 0) ~= 0 then
        return true
    end
    return false
end

function CBMWSH7(effect, object)
    effect.m_done = 1
    if WISH_CHOICES <= 5 or not (EEex_GameState_GetGlobalInt and EEex_GameState_SetGlobalInt) then
        return
    end
    local col = effect.m_effectAmount or 4
    if col < 1 or col > 4 then col = 4 end

    local active = 0
    for id = 1, 37 do
        if isWishPowerSet(id) then
            active = active + 1
        end
    end
    if active >= WISH_CHOICES then
        return
    end

    local candidates = {}
    for _, id in ipairs(readWishPool(col)) do
        if not isWishPowerSet(id) then
            candidates[#candidates + 1] = id
        end
    end
    while active < WISH_CHOICES and #candidates > 0 do
        local idx = math.random(1, #candidates)
        local chosen = table.remove(candidates, idx)
        EEex_GameState_SetGlobalInt("WISHPOWER" .. string.format("%02d", chosen), 1)
        active = active + 1
    end
end

local function currentTick()
    if EEex_GameState_GetGameTime then
        local ok, t = pcall(EEex_GameState_GetGameTime)
        if ok and type(t) == "number" then return t end
    end
    return nil
end

-- Opcode 402: Before SPWISH16 Magical Rest (opcode 316).
function CBMWSHB(effect, object)
    effect.m_done = 1
    cbmInMagicalRest = true
    cbmMagicalRestTick = currentTick()
    if not (SCROLL_INNATES_ENABLED and object and isPartyMember(object)) then
        return
    end
    if getLocal(object, "CBM_SCR_919") ~= 0 and getLocal(object, "CBM_HLA_919") ~= 0 then
        if getLocal(object, "CBM_WSH_LOCK") ~= 0 or U.readyInnateCount(object, "CBMHWISH") <= 0 then
            setLocal(object, "CBM_WSH_LOCK", 1)
        end
    end
end

-- Opcode 402: 2 ticks after SPWISH16 Magical Rest — keep spent Wish locked.
function CBMWSHA(effect, object)
    effect.m_done = 1
    cbmInMagicalRest = false
    if not (SCROLL_INNATES_ENABLED and object and isPartyMember(object)) then
        return
    end
    if getLocal(object, "CBM_WSH_LOCK") ~= 0 then
        setLocal(object, "CBM_GNT_919", 0)
        applySpellOpcode(object, 172, "CBMHWISH")
    end
end

-- Listener registration (guarded cleanly for headless test environments).
if EEex_Opcode_AddListsResolvedListener then
    EEex_Opcode_AddListsResolvedListener(function(sprite)
        U.syncSprite(sprite)
    end)
end

if EEex_Sprite_AddQuickListCountsResetListener then
    EEex_Sprite_AddQuickListCountsResetListener(function(sprite)
        if not (SCROLL_INNATES_ENABLED and sprite and isPartyMember(sprite)) then
            return
        end
        local now = currentTick()
        local sameMagicalTick = cbmInMagicalRest or (now ~= nil and cbmMagicalRestTick == now)
        if not sameMagicalTick then
            cbmRealRestPending[spriteIdKey(sprite)] = true
        end
    end)
end

-- UI helpers: prevent duplicate Write Magic on already-unlocked scrolls & lock Time Stop / Wish HLAs until scroll awakened.
function U.getActiveUISprite()
    local sprite = nil
    if id ~= nil then
        if EEex_Sprite_GetInPortraitID and EEex_GameObject_Get then
            for p = 0, 5 do
                local pid = EEex_Sprite_GetInPortraitID(p)
                local cand = pid and EEex_GameObject_Get(pid)
                if cand and cand.m_id == id then
                    sprite = cand
                    break
                end
            end
        end
        if not sprite and EEex_GameObject_Get then
            sprite = EEex_GameObject_Get(id)
        end
    end
    if not sprite and EEex_Sprite_GetSelected then
        local ok, sel = pcall(EEex_Sprite_GetSelected)
        if ok then sprite = sel end
    end
    return sprite
end

function U.hlaSpecForRow(hlaRow)
    if not hlaRow then return nil end
    for _, key in ipairs({ "909", "919" }) do
        local spec = U.BY_KEY[key]
        if spec and ((spec.hlaReadyDesc >= 0 and hlaRow.description == spec.hlaReadyDesc)
                  or (spec.hlaLockedDesc >= 0 and hlaRow.description == spec.hlaLockedDesc)
                  or (spec.hlaNameRef >= 0 and hlaRow.name == spec.hlaNameRef)) then
            return spec
        end
    end
    return nil
end

function U.installUIHooks()
    if not SCROLL_INNATES_ENABLED then return end

    if type(mageBookStrings) == "table" then
        mageBookStrings.CBMI420  = mageBookStrings.CBMI420  or mageBookStrings.SPWI420
        mageBookStrings.CBMI617  = mageBookStrings.CBMI617  or mageBookStrings.SPWI617
        mageBookStrings.CBMI617W = mageBookStrings.CBMI617W or mageBookStrings.SPWI617
        mageBookStrings.CBMI710  = mageBookStrings.CBMI710  or mageBookStrings.SPWI710
        mageBookStrings.CBMI809  = mageBookStrings.CBMI809  or mageBookStrings.SPWI809
        mageBookStrings.CBMI908  = mageBookStrings.CBMI908  or mageBookStrings.SPWI908
        mageBookStrings.CBMI908W = mageBookStrings.CBMI908W or mageBookStrings.SPWI908
    end

    if type(itemDescRightButtonEnabled) == "function" and itemDescRightButtonEnabled ~= U._wrappedRightBtn then
        local origRightButtonEnabled = itemDescRightButtonEnabled
        U._wrappedRightBtn = function(...)
            local res = origRightButtonEnabled(...)
            if res == 0 or res == false then
                return res
            end
            local ok, blocked = pcall(function()
                if not (itemDesc and itemDesc.mode == 0 and characters and id and selectedSlot) then
                    return false
                end
                local charData = characters[id]
                local slotData = charData and charData.equipment and charData.equipment[selectedSlot]
                local itemRes = slotData and slotData.item and slotData.item.res
                if not itemRes then return false end
                local specKey = U.SCROLL_TO_KEY[itemRes:upper()]
                if not specKey then return false end
                local sprite = U.getActiveUISprite()
                return sprite ~= nil and getLocal(sprite, "CBM_SCR_" .. specKey) ~= 0
            end)
            if ok and blocked then
                return 0
            end
            return res
        end
        itemDescRightButtonEnabled = U._wrappedRightBtn
    end

    if type(chargenHLAPlusMinusFrame) == "function" and chargenHLAPlusMinusFrame ~= U._wrappedHLAFrame then
        local origHLAFrame = chargenHLAPlusMinusFrame
        U._wrappedHLAFrame = function(cell, rownumber, ...)
            if cell == 3 and chargen and chargen.HLAs and rownumber and chargen.HLAs[rownumber] then
                local spec = U.hlaSpecForRow(chargen.HLAs[rownumber])
                if spec then
                    local sprite = U.getActiveUISprite()
                    if not sprite or getLocal(sprite, "CBM_SCR_" .. spec.key) == 0 then
                        return 3
                    end
                end
            end
            return origHLAFrame(cell, rownumber, ...)
        end
        chargenHLAPlusMinusFrame = U._wrappedHLAFrame
    end

    if type(chargenHLADescription) == "function" and chargenHLADescription ~= U._wrappedHLADesc then
        local origHLADesc = chargenHLADescription
        U._wrappedHLADesc = function(...)
            local res = origHLADesc(...)
            if currentHLASelection ~= nil and chargen and chargen.HLAs then
                local hlaRow = chargen.HLAs[currentHLASelection]
                local spec = U.hlaSpecForRow(hlaRow)
                if spec and spec.hlaLockedDesc >= 0 then
                    local sprite = U.getActiveUISprite()
                    if not sprite or getLocal(sprite, "CBM_SCR_" .. spec.key) == 0 then
                        return spec.hlaLockedDesc
                    end
                end
            end
            return res
        end
        chargenHLADescription = U._wrappedHLADesc
    end
end

if EEex_Menu_AddAfterMainFileLoadedListener then
    EEex_Menu_AddAfterMainFileLoadedListener(U.installUIHooks)
end
U.installUIHooks()
