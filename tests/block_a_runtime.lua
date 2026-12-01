-- Offline runtime tests for M_CBMCON.lua and M_CBMSH.lua (Lua 5.3 and LuaJIT 2.1).
return function(cone_src, shield_src)
    local checks = 0
    local function check(cond, msg)
        checks = checks + 1
        if not cond then error(msg or "check failed") end
    end

    assert(loadstring or load)(cone_src, "M_CBMCON.lua")()
    assert(loadstring or load)(shield_src, "M_CBMSH.lua")()

    -- A1: CBMCON.compute_arc continuous aiming, 4:3 isometric ground-space symmetry & CBMCON.point_in_cone
    local atan2 = math.atan2 or math.atan
    local PI = math.pi
    local ISO_Y = 4 / 3
    local function ground_angle(rx, ry, theta_deg)
        local rad = theta_deg * PI / 180
        return atan2((ry * math.sin(rad)) * ISO_Y, rx * math.cos(rad)) * 180 / PI
    end
    local function norm180(d)
        while d > 180 do d = d - 360 end
        while d <= -180 do d = d + 360 end
        return d
    end

    local cases = {
        { 0, 0,   0,  100, 192, 0,  90 }, -- South
        { 0, 0, 100,    0, 192, 0,  90 }, -- East
        { 0, 0,   0, -100, 192, 0,  90 }, -- North
        { 0, 0, -100,   0, 192, 0,  90 }, -- West
        { 100, 200, 100 + 89, 200 + 46, 225, 2, 90 },   -- NE diagonal
        { 100, 200, 100 - 89, 200 + 46, 225, 0, 90 },   -- NW diagonal
        { 100, 200, 100 + 89, 200 - 46, 225, 0, 90 },   -- SE diagonal
        { 100, 200, 100 - 73, 200 - 68, 96, -1, 120 },  -- SW diagonal, Burning Hands width
    }
    for i, c in ipairs(cases) do
        local ox, oy, ax, ay, baseR, pulse, cw = c[1], c[2], c[3], c[4], c[5], c[6], c[7]
        local rx, ry, sweep, rot = CBMCON.compute_arc(ox, oy, ax, ay, baseR, pulse, cw)
        check(rx == baseR + pulse, "rx mismatch on case " .. i)
        check(math.abs(ry - rx * 0.75) < 1e-6, "ry not 3/4 of rx on case " .. i)
        check(sweep % 2 == 0 and sweep >= 2 and sweep <= 358, "sweep step mismatch on case " .. i)
        local aimDeg = atan2((ay - oy) * ISO_Y, ax - ox) * 180 / PI
        local half = math.floor(cw / 2)
        local g1 = ground_angle(rx, ry, rot)
        local g2 = ground_angle(rx, ry, rot + sweep)
        local err1 = math.abs(norm180(g1 - (aimDeg - half)))
        local err2 = math.abs(norm180(g2 - (aimDeg + half)))
        check(err1 <= 2.0, string.format("case %d ground start ray error %.3f", i, err1))
        check(err2 <= 2.0, string.format("case %d ground end ray error %.3f", i, err2))
        local mid = ground_angle(rx, ry, rot + sweep * 0.5)
        local errMid = math.abs(norm180(mid - aimDeg))
        check(errMid <= 1.5, string.format("case %d ground midpoint error %.3f", i, errMid))
    end

    -- Verify C.point_in_cone 4:3 ground symmetry, point-blank forward grace, and behind-caster exclusion
    check(CBMCON.point_in_cone(1470, 456, 1470, 580, 1556, 531, 90, 24) == true,
        "Due South cone must hit ~40.7 deg ground target (previously missed in raw screen space)")
    check(CBMCON.point_in_cone(1470, 456, 1470, 580, 1600, 506, 90, 24) == false,
        "Due South cone must miss ~62.8 deg ground target")
    check(CBMCON.point_in_cone(1470, 456, 1650, 456, 1492, 466, 90, 24) == true,
        "Point-blank melee target inside 24 px forward grace must hit")
    check(CBMCON.point_in_cone(1470, 456, 1650, 456, 1435, 456, 90, 24) == false,
        "Behind-caster target must miss")
    check(CBMCON.point_in_cone(1470, 456, 1650, 456, 1470, 560, 220, 24) == true,
        "Reflex >180 deg cone must hit wide side target")
    check(CBMCON.point_in_cone(1470, 456, 1650, 456, 1410, 456, 220, 24) == false,
        "Reflex >180 deg cone must miss rear exclusion wedge")

    -- Verify float32 packing for exact binary values
    check(CBMCON.float32_bits(1.0) == 0x3F800000, "float32(1.0)")
    check(CBMCON.float32_bits(187.5) == 0x433B8000, "float32(187.5)")
    check(CBMCON.float32_bits(225.0) == 0x43610000, "float32(225.0)")

    -- Verify two different arbitrary diagonals close together do NOT snap to the same rotDeg
    local _, _, _, rotA = CBMCON.compute_arc(0, 0, 100, 10, 192, 0, 90)
    local _, _, _, rotB = CBMCON.compute_arc(0, 0, 100, 22, 192, 0, 90)
    check(rotA ~= rotB, "continuous aiming must not snap small angle deltas")

    -- A3: CBMSH.evaluate synchronous single-spell consume & Sequencer bypass
    local function make_sim(charges, has_op226)
        local list = { [4] = charges }
        local state = {
            charges = charges,
            done = false,
            feedback = {},
        }
        local listOps = {
            hasSecType = function(sec) return list[sec] ~= nil end,
            clearSecTypeIfEmpty = function(sec, onlyZero)
                if list[sec] and ((not onlyZero) or list[sec] <= 0) then list[sec] = nil end
            end,
            syncDecrement = function(sec, rem)
                if rem <= 0 then list[sec] = nil else list[sec] = rem end
            end,
        }
        local effectOps = {
            findAndDecrement = function(sec)
                if not has_op226 or sec ~= 4 then return nil, false end
                if state.done or state.charges <= 0 then return nil, true end
                state.charges = state.charges - 1
                if state.charges <= 0 then state.done = true end
                return { remaining = state.charges, feedbackRes = "SPWI519B" }, true
            end,
            fireFeedback = function(res)
                state.feedback[#state.feedback + 1] = res
            end,
        }
        return state, list, listOps, effectOps
    end

    -- Reset module cast state before tests
    CBMSH.absorbed = {}
    CBMSH.absorbedSecType = {}

    -- Test 1: Single 4-effect Secret Word (castId = 101) vs 1-charge Spell Shield,
    -- followed in the SAME tick by second Secret Word (castId = 102) in a Sequencer.
    local st1, list1, lops1, eops1 = make_sim(1, true)
    for _ = 1, 4 do
        check(CBMSH.evaluate(4, 1001, 101, lops1, eops1) == 1, "cast 101 effect should be absorbed")
    end
    check(st1.charges == 0 and st1.done == true, "1-charge Spell Shield depleted after cast 101")
    check(#st1.feedback == 1 and st1.feedback[1] == "SPWI519B", "feedback SPWI519B fired strictly once")
    check(list1[4] == nil, "list node cleared synchronously on depletion")
    check(CBMSH.evaluate(4, 1001, 102, lops1, eops1) == 0, "Sequencer spell #2 (cast 102) must pass immediately!")
    check(#st1.feedback == 1, "no extra feedback on passed spell #2")

    -- Test 2: Secondary type 0 (e.g. Breach) is never intercepted
    check(CBMSH.evaluate(0, 1001, 103, lops1, eops1) == 0, "secType 0 never intercepted")

    -- Test 3: 2-charge protection absorbs cast 201 and 202, passes 203
    local st2, list2, lops2, eops2 = make_sim(2, true)
    check(CBMSH.evaluate(4, 2002, 201, lops2, eops2) == 1, "2-charge absorbs cast 201")
    check(st2.charges == 1 and st2.done == false and #st2.feedback == 0 and list2[4] == 1, "1 charge remains")
    check(CBMSH.evaluate(4, 2002, 202, lops2, eops2) == 1, "2-charge absorbs cast 202")
    check(st2.charges == 0 and st2.done == true and #st2.feedback == 1, "2-charge depleted on cast 202")
    check(CBMSH.evaluate(4, 2002, 203, lops2, eops2) == 0, "3rd cast 203 passes")

    -- Test 4: Unrelated entry in list without op226 falls back to -1
    local _, _, lops3, eops3 = make_sim(1, false)
    check(CBMSH.evaluate(7, 3003, 301, lops3, eops3) == -1, "non-op226 entry falls back to native")

    return checks
end
