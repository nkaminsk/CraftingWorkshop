local W=dofile("tests/client.lua")
local bank={[13463]=1,[6359]=1}
function C_Item.GetItemCount(id,includeBank)
    return (bags[id] or 0)+(includeBank and bank[id] or 0)
end
W.db.known={[17574]=true,[7837]=true,[17580]=true}
bags[7068],bags[8925],bags[6359],bags[3371]=1,1,1,1
W.saveBrowseSnapshot({[13457]=2000,[13444]=4000,[6371]=1101,[6359]=1800,
    [7068]=100,[13463]=90,[13467]=500,[3371]=5,[8925]=510},9)
W.show("Alchemy")
local filter=find("All recipes","DropdownButton")
local function choose(name)
    filter.options[name]()
    filter:GenerateMenu()
end
local function visible(text,kind) return pcall(find,text,kind) end
local function row(name) return find(name,"label").parent end
find("Collapse all","Button"):click()
choose("Bags + bank")
assert(W.db.byCategory and not visible("Flat list","Button"),"rank across the folded categories")
local list=row("Fire Oil").parent
assert(#list.data==2 and list.data[1].recipe.id==7837 and W.db.selected==7837)
assert(visible("2092c","label") and list.rows[1].cost.text:find("Sell",1,true)
    and list.rows[1].cost.text:find("1333c",1,true),"show the winning action and the difference")
assert(list.rows[2].cost.text:find("Craft",1,true) and list.rows[2].cost.text:find("1234c",1,true))
assert(not visible("Profit","label"))
assert(materialButton(6359).origin.text:find("Withdraw 1",1,true))
local compare=row("Better by")
compare:click()
assert(list.data[1].recipe.id==17574,"sort craft wins first")
compare:click()
assert(list.data[1].recipe.id==7837,"sort material sales first")
choose("Buy missing")
assert(#list.data==1 and W.db.selected==17580)
local right=find("Add to plan","Button").parent
assert(right.mats.rows[1].entry.item==13463 and right.mats.rows[2].entry.item==13467,"show purchases before owned materials")
assert(materialButton(13463).origin.text:find("Buy 1",1,true))
assert(materialButton(13463).price.text=="90c" and materialButton(13467).price.text=="500c")
assert(list.rows[1].sell.text=="590c" and list.rows[1].profit.text=="3210c")
assert(list.rows[1].cost.text:find("Craft",1,true) and list.rows[1].cost.text:find("2639c",1,true))
assert(right.net.text:find("571c",1,true) and right.source.text:find("2639c",1,true))
local tips={}
function GameTooltip:AddDoubleLine(name,value) tips[name]=value end
list.rows[1].iconButton.scripts.OnEnter(list.rows[1].iconButton)
assert(not tips["Estimated profit per item"] and tips["Sell owned materials"]=="571c")
list.rows[1].iconButton.scripts.OnLeave(list.rows[1].iconButton)
materialButton(13467):click()
assert(materialButton(13467).selection:IsShown())
find("Add to plan","Button"):click()
assert(W.db.plan[17580]==1,"only queue one craft")
local _,shopping=W.plan()
assert(#shopping==2 and shopping[1].route.total+shopping[2].route.total==590)
bags[13467]=1
send("BAG_UPDATE_DELAYED")
advance(.3)
assert(list.rows[1].profit.text=="3710c" and list.rows[1].sell.text=="90c")
assert(list.rows[1].cost.text:find("2664c",1,true),"compare newly owned Icecap after fees")
bank[13463]=2
send("PLAYERBANKSLOTS_CHANGED")
advance(.3)
assert(#list.data==0 and not right:IsVisible(),"move completed recipes out of the buy list")
choose("Bags + bank")
assert(#list.data==3 and list.rows[1].entry.recipe.id==17580 and list.rows[1].profit.text=="3800c")
choose("Learned")
assert(find("Expand all","Button") and list.data[1].category and list.data[1].collapsed)
assert(visible("Cost / craft","label") and visible("In bags","label"),"restore regular panel")

-- The selected craft should show its actual shortfall, even if the buy
-- is for an input several steps below the recipe, and track bank changes.
W.db.known={[3928]=true,[3926]=true,[3922]=true,[2657]=true}
W.db.makeIntermediates=true
W.db.tracker.bagsOnly=true
bags[2589],bags[774],bank[2770]=2,2,4
W.saveCheck(4401,{15000,1})
W.saveCheck(2770,{200,1})
W.show("Engineering")
choose("Buy missing")
assert(not list.rows[1].cost.text:find("Craft",1,true) and not list.rows[1].cost.text:find("Sell",1,true),
    "avoid recommendations with incomplete material prices")
assert(right.mats.rows[1].entry.item==2770 and materialButton(2770).price.text=="200c")
assert(materialButton(2770).selection:IsShown() and materialButton(2770).origin.text:find("Buy 1",1,true))
assert(materialButton(2840).origin.text:find("Craft",1,true))
for _,button in ipairs(right.mats.rows) do
    if button.entry then
        button.iconButton.scripts.OnEnter(button.iconButton)
        button:click()
    end
end
assert(W.db.tracker.bagsOnly,"preview must preserve tracker settings")

-- Fire Oil can occur twice, as a unit on hand and as a craft step.
W.db.known={[7837]=true,[7845]=true}
bags,bank={[6371]=1,[6359]=2,[3371]=1,[3356]=1,[3372]=1},{}
W.saveCheck(6373,{1000,1})
W.show("Alchemy")
choose("Bags + bank")
row("Elixir of Fire Power"):click()
local held,step
for _,button in ipairs(right.mats.rows) do
    if button.entry and button.entry.item==6371 then
        if button.entry.craft then step=button else held=button end
    end
end
step:click()
assert(step.selection:IsVisible() and not held.selection:IsVisible(),"select only the craft step")
assert(not visible("Goal met in bags.\nNeed 0","label"))
held:click()
assert(held.selection:IsVisible() and not step.selection:IsVisible())

-- Large prices need enough space for the action, amount and coin icons.
-- The unknown comparison must remain last in either sort direction.
W.db.known={[7837]=true,[17574]=true,[17580]=true}
bags,bank={[6359]=2,[3371]=1,[7068]=1,[13463]=2,[8925]=1,[13467]=1},{}
W.saveBrowseSnapshot({[6371]=100,[6359]=98,[3371]=2,[7068]=99999999,
    [13463]=90,[8925]=500,[13457]=2000,[13444]=4000},8)
W.refresh()
compare:click()
assert(list.data[1].recipe.id==7837 and list.rows[1].cost.text=="Tie")
assert(not list.data[3].offer.advantage and not list.data[3].offer.resale)
compare:click()
assert(list.data[1].recipe.id==17574 and list.data[3].recipe.id==17580)
assert(list.rows[1].cost.text:find("Sell",1,true) and right.source.text:find("Sell materials",1,true))
local width=list.rows[1].cost:GetWidth()
assert(width>=110,"make room for the action and a full coin amount")
choose("Learned")
assert(list.rows[1].cost:GetWidth()<width and visible("Cost / craft","label"),
    "restore normal column widths outside inventory modes")
print("Passed ranked filters, checkout details, nested stock, automatic refresh and saved category layout.")
