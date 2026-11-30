-- Cone AoE template alignment (Baldur.exe 2.7.3.0).
-- CInfinity::RenderAOE has three cone rendering bugs relative to CProjectileArea::AreaEffect:
--   1. Snaps the aim angle to 16 discrete directions (22.5-degree steps) instead of continuous aiming.
--   2. Computes ry = rx * 9 / 16 (25% flatter vertically than AreaEffect's rx * 3 / 4 ellipse).
--   3. Passes unprojected screen boundary angles into DrawEllipseArc instead of ellipse parameters
--      theta = atan2((4/3) * sin(alpha), cos(alpha)), and DrawEllipseArc steps in 12-degree chunks.
-- CBMCON.compute_arc is pure Lua (LuaJIT and Lua 5.3 compatible) so it can be unit-tested offline.

CBMCON = CBMCON or {}
local C = CBMCON
local atan2 = math.atan2 or math.atan
local PI = math.pi
local RAD_TO_DEG = 180 / PI
local DEG_TO_RAD = PI / 180

-- Pack a positive finite number into an IEEE-754 float32 unsigned 32-bit integer (pure Lua).
function C.float32_bits(x)
    if x == 0 then return 0 end
    local sign = 0
    if x < 0 then sign = 0x80000000; x = -x end
    local exp = 0
    local m = x
    while m >= 2 do m = m * 0.5; exp = exp + 1 end
    while m < 1 and exp > -126 do m = m * 2; exp = exp - 1 end
    if exp <= -126 and m < 1 then
        local frac = math.floor(m * 8388608 + 0.5)
        return sign + frac
    end
    local frac = math.floor((m - 1) * 8388608 + 0.5)
    if frac >= 8388608 then frac = 0; exp = exp + 1 end
    local biased = exp + 127
    if biased >= 255 then return sign + 0x7F800000 end
    return sign + biased * 8388608 + frac
end

-- Exact cone ellipse geometry matching CProjectileArea::AreaEffect:
-- Distance check is dx^2 + (dy * 4/3)^2 <= R^2, angle check uses unscaled atan2(dy, dx).
function C.compute_arc(origX, origY, aimX, aimY, baseR, pulse, coneWidth)
    local rx = baseR + (pulse or 0)
    if rx < 1 then rx = 1 end
    local ry = rx * 0.75

    local dx = (aimX or 0) - (origX or 0)
    local dy = (aimY or 0) - (origY or 0)
    local alphaAim
    if dx == 0 and dy == 0 then
        alphaAim = PI * 0.5
    else
        alphaAim = atan2(dy, dx)
    end

    local halfDeg = math.floor((coneWidth or 90) / 2)
    if halfDeg < 1 then halfDeg = 1 end
    if halfDeg > 179 then halfDeg = 179 end
    local halfRad = halfDeg * DEG_TO_RAD

    local a1 = alphaAim - halfRad
    local a2 = alphaAim + halfRad
    local theta1 = atan2((4 / 3) * math.sin(a1), math.cos(a1)) * RAD_TO_DEG
    local theta2 = atan2((4 / 3) * math.sin(a2), math.cos(a2)) * RAD_TO_DEG
    while theta2 <= theta1 do theta2 = theta2 + 360 end

    local step = 2
    local sweepDeg = math.floor(((theta2 - theta1) / step) + 0.5) * step
    if sweepDeg < step then sweepDeg = step end
    if sweepDeg > 358 then sweepDeg = 358 end

    local mid = 0.5 * (theta1 + theta2)
    local rotDeg = math.floor((mid - 0.5 * sweepDeg) + 0.5) % 360
    return rx, ry, sweepDeg, rotDeg
end

if not (EEex_LabelDefault and EEex_HookBeforeCallWithLabels and EEex_GenLuaCall
        and EEex_DisableCodeProtection and EEex_EnableCodeProtection
        and EEex_Malloc and EEex_WriteU32 and EEex_WriteU8 and EEex_ReadU8 and EEex_ReadS32) then
    return
end

C.hook = C.hook or { status = "not installed" }

local function expected_call(addr)
    return EEex_ReadU8(addr) == 0xE8
end

local function expected_step(addr)
    return EEex_ReadU8(addr) == 0xBF and EEex_ReadU8(addr + 1) == 0x0C
        and EEex_ReadU8(addr + 2) == 0x00 and EEex_ReadU8(addr + 3) == 0x00 and EEex_ReadU8(addr + 4) == 0x00
end

local rxCell = EEex_Malloc(4)
local ryCell = EEex_Malloc(4)
local rotCell = EEex_Malloc(4)

function CBMCON_Prepare(origPt, aimX, aimY, baseR, pulse, coneWidth)
    local origX = EEex_ReadS32(origPt)
    local origY = EEex_ReadS32(origPt + 4)
    -- Sign-extend unsigned 32-bit GPR values pushed as 64-bit stack slots if needed.
    if pulse > 0x7FFFFFFF then pulse = pulse - 0x100000000 end
    if baseR > 0x7FFFFFFF then baseR = baseR - 0x100000000 end
    if aimX > 0x7FFFFFFF then aimX = aimX - 0x100000000 end
    if aimY > 0x7FFFFFFF then aimY = aimY - 0x100000000 end
    if coneWidth > 0x7FFFFFFF then coneWidth = coneWidth - 0x100000000 end

    local rx, ry, sweepDeg, rotDeg = C.compute_arc(origX, origY, aimX, aimY, baseR, pulse, coneWidth)
    EEex_WriteU32(rxCell, C.float32_bits(rx))
    EEex_WriteU32(ryCell, C.float32_bits(ry))
    EEex_WriteU32(rotCell, rotDeg)
    return sweepDeg
end

(function()
    if C.hook.done then return end
    C.hook.done = true

    local callAddr = EEex_LabelDefault("CBMCON-RenderAOE-DrawConeCall", nil)
    local stepAddr = EEex_LabelDefault("CBMCON-DrawEllipseArc-ConeStep", nil)
    if not callAddr or not stepAddr then
        C.hook.status = "off: pattern not found"
        print("chriz-bg-magic: cone templates: " .. C.hook.status)
        return
    end
    if not expected_call(callAddr) or not expected_step(stepAddr) then
        C.hook.status = "off: unexpected engine bytes"
        print("chriz-bg-magic: cone templates: " .. C.hook.status)
        return
    end

    EEex_DisableCodeProtection()
    local ok, err = pcall(function()
        -- Smooth 2-degree cone arc steps instead of 12-degree steps in DrawEllipseArc.
        EEex_WriteU8(stepAddr + 1, 2)

        EEex_HookBeforeCallWithLabels(callAddr, {},
            EEex_FlattenTable({
                {[[
                    #MAKE_SHADOW_SPACE(24)
                    mov qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-8)], rcx
                    mov qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-16)], rdx
                    mov qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-24)], r9
                ]]},
                EEex_GenLuaCall("CBMCON_Prepare", {
                    ["args"] = {
                        function(rspOffset) return {[[
                            mov rax, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-24)]
                            mov qword ptr ss:[rsp+#$(1)], rax ]], {rspOffset}, [[ #ENDL
                        ]]} end,
                        function(rspOffset) return {[[
                            mov eax, dword ptr ds:[rbp+67h]
                            mov qword ptr ss:[rsp+#$(1)], rax ]], {rspOffset}, [[ #ENDL
                        ]]} end,
                        function(rspOffset) return {[[
                            mov eax, dword ptr ds:[rbp+6Bh]
                            mov qword ptr ss:[rsp+#$(1)], rax ]], {rspOffset}, [[ #ENDL
                        ]]} end,
                        function(rspOffset) return {[[
                            mov eax, r14d
                            mov qword ptr ss:[rsp+#$(1)], rax ]], {rspOffset}, [[ #ENDL
                        ]]} end,
                        function(rspOffset) return {[[
                            mov eax, esi
                            mov qword ptr ss:[rsp+#$(1)], rax ]], {rspOffset}, [[ #ENDL
                        ]]} end,
                        function(rspOffset) return {[[
                            mov eax, r15d
                            mov qword ptr ss:[rsp+#$(1)], rax ]], {rspOffset}, [[ #ENDL
                        ]]} end,
                    },
                    ["returnType"] = EEex_LuaCallReturnType.Number,
                }),
                {[[
                    jmp cbmcon_ok

                    call_error:
                    mov r9, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-24)]
                    mov rdx, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-16)]
                    mov rcx, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-8)]
                    #DESTROY_SHADOW_SPACE
                    jmp cbmcon_done

                    cbmcon_ok:
                    mov r8d, eax
                    mov r9, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-24)]
                    mov rdx, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-16)]
                    mov rcx, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-8)]
                    #DESTROY_SHADOW_SPACE

                    mov eax, dword ptr ds:[#$(1)] ]], {rxCell}, [[ #ENDL
                    mov dword ptr ss:[rsp+20h], eax
                    mov eax, dword ptr ds:[#$(1)] ]], {ryCell}, [[ #ENDL
                    mov dword ptr ss:[rsp+28h], eax
                    mov eax, dword ptr ds:[#$(1)] ]], {rotCell}, [[ #ENDL
                    mov dword ptr ss:[rsp+48h], eax

                    cbmcon_done:
                ]]},
            })
        )
        if EEex_HookIntegrityWatchdog_IgnoreRegisters then
            EEex_HookIntegrityWatchdog_IgnoreRegisters(callAddr, {
                EEex_HookIntegrityWatchdogRegister.RAX,
                EEex_HookIntegrityWatchdogRegister.R8,
                EEex_HookIntegrityWatchdogRegister.R10,
                EEex_HookIntegrityWatchdogRegister.R11,
            })
        end
        if EEex_HookIntegrityWatchdog_IgnoreStackSizes then
            EEex_HookIntegrityWatchdog_IgnoreStackSizes(callAddr, {{0x20, 4}, {0x28, 4}, {0x48, 4}})
        end
    end)
    EEex_EnableCodeProtection()

    C.hook.status = ok and "active" or ("off: " .. tostring(err))
    if not ok then print("chriz-bg-magic: cone templates: " .. C.hook.status) end
end)()
