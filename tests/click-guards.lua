-- Button releases can arrive after a profession event, a bag update or a scroll.
local W=dofile("tests/client.lua")
local function press(button)
    assert(button:IsVisible() and button.enabled)
    local down=button:GetScript("OnMouseDown")
    if down then down(button,"LeftButton") end
end
local function wheel(list)
    list:GetScript("OnMouseWheel")(list,-1)
end
local function button(title) return find(title,"Button") end
local api=C_TradeSkillUI
local oil,potion=7837,17574
local requests={}
function api.GetRecipeInfo(id) return {recipeID=id,learned=true,craftable=true,canCreateMultiple=true} end
function api.GetRecipeRequirements() return {} end
function api.GetRecipeCooldown() end
function api.GetCraftableCount() return 10 end
function api.CraftRecipe(id,count) requests[#requests+1]={id,count} end
W.db.known={[oil]=true,[potion]=true}
W.db.plan={[oil]=3,[potion]=3}
bags[6359],bags[3371]=6,3
bags[7068],bags[13463],bags[8925]=3,3,3
W.openCraftOrder()
local create=button("Create 0 of 3")
assert(not create.enabled and not pcall(button,"Open Alchemy"))
-- Simulate a delayed release, even if a disabled control receives mouse down.
create:GetScript("OnMouseDown")(create,"LeftButton")
local profession=button("Profession")
press(profession)
send("TRADE_SKILL_SHOW")
advance(.31)
assert(button("Create all (3)")==create)
create:click()
assert(not opened and #requests==0,"disabled button turned into a craft")
profession:click()
assert(not opened and #requests==0,"switching professions turned into a manual handoff")

press(create)
bags[6359]=4
send("BAG_UPDATE_DELAYED")
advance(.31)
assert(button("Create 2 of 3")==create)
create:click()
assert(#requests==0,"quantity changed while the button was held")
bags[6359]=6
W.refresh()
press(create)
W.changePlan(oil,-3)
assert(button("Create all (3)")==create)
create:click()
assert(#requests==0,"same count, different selected step")
press(create)
W.refresh()
create:click()
assert(#requests==1 and requests[1][1]==potion and requests[1][2]==3,"unchanged repaint")
send("UNIT_SPELLCAST_INTERRUPTED","player","stop",potion)

-- All three queue controls act on recycled buttons. Exercise a real scroll.
W.db.plan={}
for _,id in ipairs({oil,potion,17575,17576,17577,17578,17580,17571,17551,11473,3449,3454}) do
    W.db.known[id]=true
    W.db.plan[id]=2
end
W.setTab(2)
for _,title in ipairs({"+","-","Remove"}) do
    local edit=button(title)
    local row=edit:GetParent()
    local id=row.entry.id
    press(edit)
    wheel(row:GetParent())
    assert(id~=row.entry.id)
    edit:click()
    assert(W.db.plan[id]==2 and W.db.plan[row.entry.id]==2,"recycled queue "..title)
end
local add=button("+")
local id=add:GetParent().entry.id
press(add)
W.changePlan(id,1)
add:click()
assert(W.db.plan[id]==3,"queue quantity changed before release")
press(add)
W.refresh()
add:click()
assert(W.db.plan[id]==4,"stable queue edit")

button("Tracker items"):click()
local hide=button("Hide")
local row=hide:GetParent()
local first=row.entry.item
press(hide)
wheel(row:GetParent())
assert(first~=row.entry.item)
hide:click()
assert(not next(W.db.tracker.hidden),"wrong item hidden in the manager")
button("Turn tracker on"):click()
W.frame:Hide()
local overlay=W.trackerFrame
local tracked=overlay.rows[1]
first=tracked.entry.item
press(tracked.dismiss)
wheel(overlay)
assert(first~=tracked.entry.item)
tracked.dismiss:click()
assert(not next(W.db.tracker.hidden),"wrong item dismissed on the tracker")
local item=tracked.entry.item
press(tracked.dismiss)
tracked.dismiss:click()
assert(W.db.tracker.hidden[item],"stable tracker edit")

-- The details buttons persist while the results and current recipe change.
local command=SlashCmdList.CRAFTINGWORKSHOP
local mana=17580
command(W.byID[mana].name)
local right=button("Add to plan"):GetParent()
local before=W.db.plan[potion]
for _,control in ipairs({right.add,right.open,right.name:GetParent().iconButton}) do
    command(W.byID[mana].name)
    assert(W.db.selected==mana)
    press(control)
    command(W.byID[potion].name)
    assert(W.db.selected==potion)
    control:click()
    assert(not opened and W.db.plan[potion]==before,"details reassigned to another recipe")
end
print("Passed press/release checks across redraws, scrolling and profession events.")
