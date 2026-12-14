-- OnShow draws the destination once, even when the tracker opened it.
local W=dofile("tests/client.lua")
W.db.plan={[3928]=2}
W.db.known={[3928]=true,[3926]=true,[3922]=true,[2657]=true}
W.db.makeIntermediates=true
W.db.tracker.enabled=true
W.invalidate()
W.refreshTracker()
assert(not W.frame and W.trackerFrame:IsVisible())

local plan,calls=W.plan,0
W.plan=function(...)
    calls=calls+1
    return plan(...)
end
local function checkRefresh(label)
    assert(calls==1,label.." ran the planner "..calls.." times")
    calls=0
end
W.trackerFrame.rows[1]:click()
checkRefresh("First tracker click")
assert(W.frame:IsVisible() and not find("Tracker items","Button").enabled)
find("Shopping list","Button"):click()
checkRefresh("Visible tab switch")
W.frame:Hide()
checkRefresh("Return to tracker")
send("BAG_UPDATE_DELAYED")
advance(0.26)
checkRefresh("Bag update with just the tracker visible")
SlashCmdList.CRAFTINGWORKSHOP("plan")
checkRefresh("Reopen plan")
assert(W.frame:IsVisible() and not find("Shopping list","Button").enabled)

-- A profession scan can already supply everything needed for the post-
-- combat redraw. Keep the same single redraw with no profession open.
local controls,draws=W.refreshProfessionControls,0
W.refreshProfessionControls=function(...)
    draws=draws+1
    return controls(...)
end
local function checkDraw(label)
    checkRefresh(label)
    assert(draws==1,label.." updated profession controls "..draws.." times")
    draws=0
end
send("PLAYER_REGEN_ENABLED")
checkDraw("End combat with profession closed")
send("TRADE_SKILL_SHOW")
advance(.6)
checkDraw("Profession scan")
send("PLAYER_REGEN_ENABLED")
checkDraw("End combat with profession open")
C_TradeSkillUI.IsTradeSkillLinked=function() return true end
send("PLAYER_REGEN_ENABLED")
checkDraw("End combat on a linked profession")
assert(W.db.known[17574])
IsPlayerSpell=function() return false end
send("SKILL_LINES_CHANGED")
advance(.6)
assert(not W.db.known[17574])
checkDraw("Lost recipe and changed skills")
W.db.known[17574]=true
send("PLAYER_LOGIN")
checkRefresh("Login tracker")
advance(.6)
assert(not W.db.known[17574])
checkDraw("Delayed spellbook check")
print("Passed single refresh checks for tracker, bag, login, combat and profession events.")
