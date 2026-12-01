-- Spell Shield (opcode 226) synchronous single-spell absorption fix (Baldur.exe 2.7.3.0).
-- In the unpatched engine, CGameEffect::CheckAdd queries CImmunitiesSchoolAndSecondaryDecrementing::OnList
-- and queues a deferred CBounceList::Add message for the end of the tick, while coalescing same-tick
-- secondary-type hits. Consequently, multiple spell-protection breakers arriving in the same tick
-- (Sequencer, Spell Trigger, Improved Alacrity) are all swallowed by one Spell Shield.
-- This hook stamps each decoded projectile cast with a unique monotonic token, absorbs all effects
-- belonging to the first matching cast synchronously, decrements opcode 226 immediately, cleans up
-- the depleted protection + portrait icon right away, and lets the second spell in the same tick pass.
-- Core state logic lives in CBMSH.evaluate() so it can be unit-tested under both LuaJIT and Lua 5.3.

CBMSH = CBMSH or {}
local S = CBMSH

S.nextCastId = S.nextCastId or 0
S.nextFallbackId = S.nextFallbackId or 0
S.absorbed = S.absorbed or {}
S.absorbedSecType = S.absorbedSecType or {}

local OP_DEC_SECTYPE = 226

function S.allocCastId()
    S.nextCastId = S.nextCastId + 1
    return S.nextCastId
end

function S.allocFallbackKey()
    S.nextFallbackId = S.nextFallbackId + 1
    return "f:" .. tostring(S.nextFallbackId)
end

-- Pure/testable synchronous decision for CImmunitiesSchoolAndSecondaryDecrementing::OnList.
-- Returns:
--   1  -> absorbed synchronously (caller must abort CheckAdd cleanly without CBounceList::Add)
--   0  -> not absorbed (all matching opcode 226 charges already consumed; let spell pass)
--  -1  -> no matching opcode 226 effect or node found (fall back to native OnList)
function S.evaluate(secType, spriteId, castId, listOps, effectOps)
    if not secType or secType == 0 then
        return 0
    end

    local castKey = castId or S.allocFallbackKey()
    if S.absorbed[spriteId] == castKey and S.absorbedSecType[spriteId] == secType then
        return 1
    end

    local matched, sawAny226ForSecType = effectOps.findAndDecrement(secType)
    if not matched then
        -- If there was no opcode 226 for this secondary type at all, let native OnList handle
        -- any other engine feature that may use this list. If an exhausted opcode 226 was found
        -- (m_effectAmount <= 0 / done), report not blocked so a second spell passes immediately.
        if sawAny226ForSecType or listOps.hasSecType(secType) then
            listOps.clearSecTypeIfEmpty(secType, not sawAny226ForSecType)
            return 0
        end
        return -1
    end

    S.absorbed[spriteId] = castKey
    S.absorbedSecType[spriteId] = secType

    local remaining = matched.remaining
    listOps.syncDecrement(secType, remaining)

    if remaining <= 0 and matched.feedbackRes and matched.feedbackRes ~= "" then
        effectOps.fireFeedback(matched.feedbackRes)
    end
    return 1
end

if not (EEex_LabelDefault and EEex_HookBeforeCallWithLabels and EEex_GenLuaCall
        and EEex_Utility_IterateCPtrList and EEex_Projectile_RegisterGlobalMutator
        and EEex_GetUDAux and EEex_TryGetUDAux and EEex_GameObject_ApplyEffect
        and EEex_Read32 and EEex_Write32 and EEex_ReadU8 and EEex_BAnd) then
    return
end

S.hook = S.hook or { status = "not installed" }

-- Stamp each decoded projectile and its effects with a unique cast id so multi-effect
-- casts absorb as one unit while consecutive spells in a Sequencer get distinct cast ids.
if not CBMSHPRJ then
    CBMSHPRJ = {
        ["projectileMutator"] = function(context)
            local projAux = EEex_GetUDAux(context.projectile)
            if not projAux.cbmCastId then
                projAux.cbmCastId = S.allocCastId()
            end
        end,
        ["effectMutator"] = function(context)
            local projAux = EEex_GetUDAux(context.projectile)
            local castId = projAux.cbmCastId
            if not castId then
                castId = S.allocCastId()
                projAux.cbmCastId = castId
            end
            EEex_GetUDAux(context.effect).cbmCastId = castId
        end,
    }
    EEex_Projectile_RegisterGlobalMutator("CBMSHPRJ")
end

local function effectPending(effect)
    local timing = EEex_BAnd(effect.m_durationType, 0xFF)
    return timing >= 3 and timing <= 8
end

local function resrefUpper(val)
    if type(val) == "string" then return val:upper() end
    return (val:get() or ""):upper()
end

local function makeListOps(list)
    return {
        hasSecType = function(secType)
            local found = false
            EEex_Utility_IterateCPtrList(list, function(entry)
                local ptr = EEex_UDToPtr(entry)
                if EEex_Read32(ptr) == secType then
                    found = true
                    return true
                end
            end)
            return found
        end,
        clearSecTypeIfEmpty = function(secType, onlyIfZeroCount)
            EEex_Utility_IterateCPtrList(list, function(entry)
                local ptr = EEex_UDToPtr(entry)
                if EEex_Read32(ptr) == secType then
                    local cnt = EEex_Read32(ptr + 4)
                    if (not onlyIfZeroCount) or cnt <= 0 then
                        EEex_Write32(ptr, -1)
                    end
                end
            end)
        end,
        syncDecrement = function(secType, remaining)
            EEex_Utility_IterateCPtrList(list, function(entry)
                local ptr = EEex_UDToPtr(entry)
                if EEex_Read32(ptr) == secType then
                    EEex_Write32(ptr + 4, remaining)
                    if remaining <= 0 then
                        EEex_Write32(ptr, -1)
                    end
                    return true
                end
            end)
        end,
    }
end

local function makeEffectOps(sprite)
    local spriteId = sprite.m_id
    return {
        findAndDecrement = function(secType)
            local matched = nil
            local sawAny = false
            local function scan(ptrList, isEquipped)
                EEex_Utility_IterateCPtrList(ptrList, function(ef)
                    if matched then return true end
                    if ef.m_effectId == OP_DEC_SECTYPE and ef.m_dWFlags == secType then
                        sawAny = true
                        local timing = EEex_BAnd(ef.m_durationType, 0xFF)
                        if ef.m_done == 0 and (not effectPending(ef)) and ef.m_effectAmount > 0 then
                            local rem = ef.m_effectAmount - 1
                            ef.m_effectAmount = rem
                            if rem <= 0 then
                                if not isEquipped and timing ~= 2 then
                                    ef.m_done = 1
                                end
                                sprite.m_newEffect = 1
                            end
                            local fb = resrefUpper(ef.m_res)
                            if fb == "" and resrefUpper(ef.m_sourceRes) == "SPWI519" then
                                fb = "SPWI519B"
                            end
                            matched = { remaining = rem, feedbackRes = fb }
                            return true
                        end
                    end
                end)
            end
            scan(sprite.m_timedEffectList, false)
            if not matched then
                scan(sprite.m_equipedEffectList, true)
            end
            return matched, sawAny
        end,
        fireFeedback = function(feedbackRes)
            EEex_GameObject_ApplyEffect(sprite, {
                effectID = 146, dwFlags = 1, res = feedbackRes, durationType = 1,
                sourceID = spriteId, sourceTarget = spriteId,
            })
        end,
    }
end

function CBMSH_CheckSecType(list, secType, effect, sprite)
    if secType > 0x7FFFFFFF then secType = secType - 0x100000000 end
    local ok, res = pcall(function()
        local aux = EEex_TryGetUDAux(effect)
        local castId = aux and aux.cbmCastId or nil
        if aux then aux.cbmCastId = nil end
        return S.evaluate(secType, sprite.m_id, castId, makeListOps(list), makeEffectOps(sprite))
    end)
    if ok then return res end
    print("chriz-bg-magic: Spell Shield check error: " .. tostring(res))
    return -1
end

local function with_jit_headroom(minBytes, fn)
    local skipped = {}
    if EEex_Assembly_Private_AllocNearItr then
        for _, _, entry in EEex_Assembly_Private_AllocNearItr() do
            if entry.size >= minBytes then break end
            entry.reserved = true
            skipped[#skipped + 1] = entry
        end
    end
    local ok, err = pcall(fn)
    for _, entry in ipairs(skipped) do entry.reserved = false end
    if not ok then error(err, 0) end
end

(function()
    if S.hook.done then return end
    S.hook.done = true

    local callAddr = EEex_LabelDefault("CBMSH-CheckAdd-SecTypeOnListCall", nil)
    local probFailed = EEex_LabelDefault("Hook-CGameEffect::CheckAdd()-ProbabilityFailed", nil)
    if not callAddr or not probFailed then
        S.hook.status = "off: pattern not found"
        print("chriz-bg-magic: Spell Shield: " .. S.hook.status)
        return
    end
    if EEex_ReadU8(callAddr) ~= 0xE8 then
        S.hook.status = "off: unexpected engine bytes"
        print("chriz-bg-magic: Spell Shield: " .. S.hook.status)
        return
    end

    EEex_DisableCodeProtection()
    local ok, err = pcall(function()
        with_jit_headroom(2400, function()
            EEex_HookBeforeCallWithLabels(callAddr, {},
            EEex_FlattenTable({
                {[[
                    ; Fast-path: no secondary type or empty protection list.
                    test edx, edx
                    jz cbmsh_fast_pass
                    cmp qword ptr ds:[rcx+8], 0
                    je cbmsh_fast_pass

                    #MAKE_SHADOW_SPACE(96)
                    mov qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-8)], rcx
                    mov qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-16)], rdx
                ]]},
                EEex_GenLuaCall("CBMSH_CheckSecType", {
                    ["args"] = {
                        function(rspOffset) return {[[
                            mov rax, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-8)]
                            mov qword ptr ss:[rsp+#$(1)], rax ]], {rspOffset}, [[ #ENDL
                        ]]}, "CImmunitiesSchoolAndSecondaryDecrementing" end,
                        function(rspOffset) return {[[
                            mov eax, dword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-16)]
                            mov qword ptr ss:[rsp+#$(1)], rax ]], {rspOffset}, [[ #ENDL
                        ]]} end,
                        function(rspOffset) return {"mov qword ptr ss:[rsp+#$(1)], rdi #ENDL", {rspOffset}}, "CGameEffect" end,
                        function(rspOffset) return {"mov qword ptr ss:[rsp+#$(1)], r14 #ENDL", {rspOffset}}, "CGameSprite" end,
                    },
                    ["returnType"] = EEex_LuaCallReturnType.Number,
                }),
                {[[
                    jmp cbmsh_after_call

                    call_error:
                    mov rax, -1

                    cbmsh_after_call:
                    mov rdx, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-16)]
                    mov rcx, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-8)]
                    #DESTROY_SHADOW_SPACE

                    cmp rax, 0
                    jl #L(return)
                    je cbmsh_pass_now

                    ; rax == 1 -> Spell Shield absorbed synchronously: abort CheckAdd cleanly.
                    #MANUAL_HOOK_EXIT(1)
                    jmp #L(Hook-CGameEffect::CheckAdd()-ProbabilityFailed)

                    cbmsh_pass_now:
                    xor eax, eax
                    jmp #L(return_skip)

                    cbmsh_fast_pass:
                    xor eax, eax
                    jmp #L(return_skip)
                ]]},
            })
        )
        if EEex_HookIntegrityWatchdog_IgnoreRegisters then
            EEex_HookIntegrityWatchdog_IgnoreRegisters(callAddr, {
                EEex_HookIntegrityWatchdogRegister.RAX,
                EEex_HookIntegrityWatchdogRegister.RCX,
                EEex_HookIntegrityWatchdogRegister.RDX,
                EEex_HookIntegrityWatchdogRegister.R8,
                EEex_HookIntegrityWatchdogRegister.R9,
                EEex_HookIntegrityWatchdogRegister.R10,
                EEex_HookIntegrityWatchdogRegister.R11,
            })
        end
        if EEex_HookIntegrityWatchdog_IgnoreRegistersForInstance then
            EEex_HookIntegrityWatchdog_IgnoreRegistersForInstance(callAddr, 1, {
                EEex_HookIntegrityWatchdogRegister.RAX,
                EEex_HookIntegrityWatchdogRegister.RCX,
                EEex_HookIntegrityWatchdogRegister.RDX,
                EEex_HookIntegrityWatchdogRegister.R8,
                EEex_HookIntegrityWatchdogRegister.R9,
                EEex_HookIntegrityWatchdogRegister.R10,
                EEex_HookIntegrityWatchdogRegister.R11,
            })
        end
        end)
    end)
    EEex_EnableCodeProtection()

    S.hook.status = ok and "active" or ("off: " .. tostring(err))
    if not ok then print("chriz-bg-magic: Spell Shield: " .. S.hook.status) end
end)()
