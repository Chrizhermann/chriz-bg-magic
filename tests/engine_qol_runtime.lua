-- Offline runtime unit tests for M_CBMRNG.lua and M_CBMUSE.lua (Lua 5.3 and LuaJIT 2.1).
return function(rng_src, use_src)
    local checks = 0
    local function check(cond, msg)
        checks = checks + 1
        if not cond then error(msg or "check failed") end
    end

    assert(loadstring or load)(rng_src, "M_CBMRNG.lua")()
    assert(loadstring or load)(use_src, "M_CBMUSE.lua")()

    -- ------------------------------------------------------------------
    -- QoL 1: CBMRNG.resolveDepletion & CBMRNG.packCommand
    -- ------------------------------------------------------------------

    -- 1. Party ranged attacker depletes quiver0, backup quiver1 exists -> switch to slot 12, keep attacking
    local d1 = CBMRNG.resolveDepletion({
        isParty = true,
        prevWasRanged = true,
        prevSlot = CBMRNG.SLOT_AMMO_FIRST,
        curSlot = CBMRNG.SLOT_FIST,
        curIsRanged = false,
        backupRanged = { slot = 12, ability = 0 },
        actionID = 3,
        fromUnequip = false,
        worldActive = true,
    })
    check(d1.slotCmd == 12 and d1.stopAttack == false and d1.notify == false, "backup ranged keeps attacking")
    check(CBMRNG.packCommand(d1.slotCmd, d1.ability, d1.stopAttack) == 12, "pack backup quiver")

    -- 2. Summoned weapon (SLOT_MISC19 = 34) expires on Unequip -> curSlot == SLOT_FIST, no backup ranged -> equip melee + stop attack
    local d2 = CBMRNG.resolveDepletion({
        isParty = true,
        prevWasRanged = true,
        prevSlot = CBMRNG.SLOT_MISC19,
        curSlot = CBMRNG.SLOT_FIST,
        curIsRanged = false,
        backupRanged = nil,
        actionID = 3,
        fromUnequip = true,
        worldActive = true,
    })
    check(d2.slotCmd == CBMRNG.CMD_EQUIP_MELEE and d2.stopAttack == true and d2.notify == true,
        "expired magical ranged equips melee and halts attack")
    check(CBMRNG.packCommand(d2.slotCmd, d2.ability, d2.stopAttack) == CBMRNG.CMD_EQUIP_MELEE + CBMRNG.CMD_FLAG_STOP,
        "pack melee + stop flag")

    -- 3. Quiver empty -> engine already called EquipMostDamagingMelee (curSlot = 35, non-ranged) -> only halt attack
    local d3 = CBMRNG.resolveDepletion({
        isParty = true,
        prevWasRanged = true,
        prevSlot = 11,
        curSlot = 35,
        curIsRanged = false,
        backupRanged = nil,
        actionID = 105,
        fromUnequip = false,
        worldActive = true,
    })
    check(d3.slotCmd == CBMRNG.CMD_NO_CHANGE and d3.stopAttack == true and d3.notify == true,
        "CheckIfUsedUp with melee already equipped halts attack only")
    check(CBMRNG.packCommand(d3.slotCmd, d3.ability, d3.stopAttack) == CBMRNG.CMD_NO_CHANGE + CBMRNG.CMD_FLAG_STOP,
        "pack stop-only command")

    -- 4. Summoned ranged expires out of combat (actionID = 0, fromUnequip = true, curSlot = SLOT_FIST) -> equip melee, do not notify/stop
    local d4 = CBMRNG.resolveDepletion({
        isParty = true,
        prevWasRanged = true,
        prevSlot = CBMRNG.SLOT_MISC19,
        curSlot = CBMRNG.SLOT_FIST,
        curIsRanged = false,
        backupRanged = nil,
        actionID = 0,
        fromUnequip = true,
        worldActive = true,
    })
    check(d4.slotCmd == CBMRNG.CMD_EQUIP_MELEE and d4.stopAttack == false and d4.notify == false,
        "idle magical weapon expiry still restores melee instead of fists")

    -- 5. Engine fallback already selected valid quiver/ranged -> no-op
    local d5 = CBMRNG.resolveDepletion({
        isParty = true,
        prevWasRanged = true,
        prevSlot = 11,
        curSlot = 12,
        curIsRanged = true,
        backupRanged = { slot = 13, ability = 0 },
        actionID = 3,
        fromUnequip = false,
        worldActive = true,
    })
    check(CBMRNG.packCommand(d5.slotCmd, d5.ability, d5.stopAttack) == 0, "curIsRanged is no-op")

    -- 6. Non-party creature -> never touched
    local d6 = CBMRNG.resolveDepletion({
        isParty = false,
        prevWasRanged = true,
        prevSlot = 34,
        curSlot = 10,
        curIsRanged = false,
        actionID = 3,
        fromUnequip = true,
        worldActive = true,
    })
    check(CBMRNG.packCommand(d6.slotCmd, d6.ability, d6.stopAttack) == 0, "non-party never altered")

    -- 7. Pure melee weapon unequip while idle or attacking -> no-op
    local d7 = CBMRNG.resolveDepletion({
        isParty = true,
        prevWasRanged = false,
        prevSlot = 35,
        curSlot = 10,
        curIsRanged = false,
        actionID = 3,
        fromUnequip = true,
        worldActive = true,
    })
    check(CBMRNG.packCommand(d7.slotCmd, d7.ability, d7.stopAttack) == 0, "melee unequip untouched")

    -- ------------------------------------------------------------------
    -- QoL 2: CBMUSE.onStarted / onDelivered / evaluateCancel
    -- ------------------------------------------------------------------
    local pending = {}
    local spriteId = 42

    -- 1. Fresh windup interrupted during cast -> refunds m_castCounter
    CBMUSE.onStarted(pending, spriteId)
    check(CBMUSE.evaluateCancel(pending, spriteId, 12) == true, "interrupted pending item windup refunds")
    check(pending[spriteId] == nil, "pending cleared after cancel refund")
    check(CBMUSE.evaluateCancel(pending, spriteId, 12) == false, "duplicate cancel does not double-refund")

    -- 2. Fresh windup reaches delivery -> onDelivered clears pending -> no refund afterwards
    CBMUSE.onStarted(pending, spriteId)
    CBMUSE.onDelivered(pending, spriteId)
    check(CBMUSE.evaluateCancel(pending, spriteId, 20) == false, "delivered item does not refund")

    -- 3. Pre-existing cooldown (onStarted never called) cancelled -> never wipes pre-existing cooldown
    check(CBMUSE.evaluateCancel(pending, spriteId, 50) == false, "pre-existing cooldown never refunded")

    -- 4. Already idle aura (castCounter == -1) returns false cleanly
    CBMUSE.onStarted(pending, spriteId)
    check(CBMUSE.evaluateCancel(pending, spriteId, -1) == false, "castCounter -1 does not claim refund")

    return checks
end
