-- Offline runtime tests for M_CBMSND.lua (Lua 5.3 and LuaJIT 2.1).
return function(sound_src)
    local checks = 0
    local function check(cond, msg)
        checks = checks + 1
        if not cond then error(msg or "check failed") end
    end

    assert(loadstring or load)(sound_src, "M_CBMSND.lua")()

    -- 1. Rest / travel large m_gameTime jump with 15 mixed expiry sounds -> strictly 1 plays
    CBMSND.reset()
    local expiry_burst = {
        "EFF_E01", "EFF_E02", "EFF_E03", "EFF_E04", "EFF_E05",
        "EFF_E06", "EFF_E07", "EFF_E08", "EFF_M29", "EFF_M10",
        "EFF_M11A", "EFF_M11B", "EFF_M12B", "EFF_M22A", "EFF_P05",
    }
    local played = 0
    for i, res in ipairs(expiry_burst) do
        -- Simulate delayed/absolute expiry after resting 8 hours (now=7200, dur=3600, timing=0x1000)
        local r = CBMSND.should_play(res, 7200 + (i <= 5 and 0 or 1), 0x1000, 3600)
        played = played + r
    end
    -- Also an arbitrary custom overdue delayed sound on the same burst
    played = played + CBMSND.should_play("CUSTOMXP", 7201, 0x1000, 1200)
    check(played == 1, "rest/travel burst must collapse to 1 chime, got " .. played)

    -- 2. Real-time simultaneous multi-buff expiry (timing=4, exact same tick) -> 1 plays
    CBMSND.reset()
    local rt_played = 0
    for _, res in ipairs({ "EFF_E03", "EFF_E04", "EFF_E07", "EFF_M29" }) do
        rt_played = rt_played + CBMSND.should_play(res, 500, 4, 60)
    end
    check(rt_played == 1, "simultaneous real-time expiry must collapse to 1 chime, got " .. rt_played)

    -- 3. Multi-victim Web / Grease same-tick op174 -> 1 plays
    CBMSND.reset()
    local web_played = 0
    for _ = 1, 6 do
        web_played = web_played + CBMSND.should_play("CBMWEBST", 900, 1, 0)
    end
    check(web_played == 1, "same-tick multi-victim CBMWEBST must collapse to 1, got " .. web_played)

    local gr_played = 0
    for _ = 1, 5 do
        gr_played = gr_played + CBMSND.should_play("CBMGRSLP", 900, 1, 0)
    end
    check(gr_played == 1, "same-tick multi-victim CBMGRSLP must collapse to 1, got " .. gr_played)

    -- 4. Different non-expiry combat sound on the exact same tick as an expiry sound -> BOTH play
    CBMSND.reset()
    check(CBMSND.should_play("EFF_E03", 1200, 4, 30) == 1, "expiry chime should play")
    check(CBMSND.should_play("CBMWEBST", 1200, 1, 0) == 1, "non-expiry sound on same tick must still play")

    -- 5. > 2 ticks later -> expiry and regular sounds play again
    check(CBMSND.should_play("EFF_E03", 1201, 4, 30) == 0, "1 tick later expiry still suppressed")
    check(CBMSND.should_play("EFF_E03", 1202, 4, 30) == 0, "2 ticks later expiry still suppressed")
    check(CBMSND.should_play("EFF_E03", 1203, 4, 30) == 1, "3 ticks later expiry should play again")
    check(CBMSND.should_play("CBMWEBST", 1202, 1, 0) == 1, "2 ticks later same non-expiry sound should play again")

    -- 6. Save reload / new game (now < lastNow) resets cleanly and plays
    check(CBMSND.should_play("EFF_E03", 100, 4, 30) == 1, "backward m_gameTime reload must reset and play")

    return checks
end
