-- Inspect intermediate and finished recipes without leaving the shopping list.
local W=dofile("tests/ui-sample.lua").W
local function click(s) find(s,"Button"):click() end
local function inShopping()
    assert(W.frame.selectedTab==2 and not find("Shopping list","Button").enabled,"left the Shopping list")
end
local function has(s) return pcall(find,s,"label") end
W.db.studied={Mining=true,Engineering=true}
W.db.known={[3928]=true,[3926]=true,[3922]=true,[2657]=true}
W.db.plan={[3928]=2}
W.db.makeIntermediates=true
bags[2770],bags[2589],bags[774]=7,4,4
W.invalidate()
W.frame:Hide()
local lists=0
local list=W.list
W.list=function(...) lists=lists+1 return list(...) end
SlashCmdList.CRAFTINGWORKSHOP("plan")
inShopping()
local selected=W.db.selected
local bolts=materialButton(4359)
bolts:click()
inShopping()
assert(bolts.selection:IsVisible() and has("Inputs for this step"))
assert(has("Makes 6") and has("Step 1  ·  Smelt Copper"))
assert(W.db.selected==selected,"inspection must leave the recipe browser alone")
local function input(id)
    local label=find("Inputs for this step","label")
    for _,r in ipairs(label.parent.inputs.rows) do
        if r.entry and r.entry.item==id then return r end
    end
    error("missing input "..id)
end
assert(input(2840).need:GetText()=="6")
input(2840).iconButton:click()
inShopping()
assert(materialButton(2840).selection:IsVisible() and has("Makes 10"))
assert(W.portraitJob=="Mining")
input(2770):click()
inShopping()
assert(materialButton(2770).selection:IsVisible() and not has("Inputs for this step"))
assert(has("Location or source"))
local queue=find("Mechanical Squirrel","label").parent
queue.iconButton:click()
inShopping()
assert(queue.selection:IsVisible() and has("Makes 2"))
local total="Materials  "..W.money(select(4,W.plan(true))[3928].materialCost)
assert(has(total),"the queued recipe shows its full material cost")
assert(not materialButton(2770).selection:IsVisible())
W.changePlan(3928,1)
assert(has("Makes 3") and queue.selection:IsVisible())
W.changePlan(3928,-1)
materialButton(2840).iconButton:click()
inShopping()
assert(has("Makes 10"))
assert(not has(total),"a component must not retain its parent recipe's cost")
bags[2840]=10
W.refresh()
inShopping()
assert(materialButton(2840).selection:IsVisible() and not has("Inputs for this step"))
bags[2840]=2
W.refresh()
local inBags=materialButton(2840)
local craft
for _,row in ipairs(inBags.parent.rows) do
    if row.entry and row.entry.item==2840 and row.entry.craft then craft=row end
end
assert(craft and craft~=inBags)
craft:click()
assert(craft.selection:IsVisible() and not inBags.selection:IsVisible())
assert(has("Makes 8"))
inBags:click()
assert(inBags.selection:IsVisible() and not craft.selection:IsVisible())
craft.iconButton:click()
assert(lists==0,"the catalog should not redraw while viewing the plan")
click("View recipe")
assert(W.frame.selectedTab==1 and W.db.selected==2657)
SlashCmdList.CRAFTINGWORKSHOP("plan")
W.db.known[3928]=nil
W.refresh()
assert(find("+","Button").enabled,"an unlearned recipe can still be increased for tracking")
assert(find("-","Button").enabled and find("Remove","Button").enabled)
click("Remove")
assert(not has("Inputs for this step") and has("Location or source"))
print("Passed in-place Shopping list inspection, linked inputs, availability and selection checks.")
