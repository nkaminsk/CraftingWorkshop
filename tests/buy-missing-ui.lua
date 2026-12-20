local W=dofile("tests/client.lua")
local herb,vial,fish=13463,8925,6359
local bank={[herb]=4}
function C_Item.GetItemCount(id,includeBank)
    return (bags[id] or 0)+(includeBank and bank[id] or 0)
end
W.db.known={[17574]=true,[17580]=true,[7837]=true}
bags[herb],bags[vial],bags[fish]=1,1,1
W.db.reserved[herb]=1
W.saveBrowseSnapshot({[herb]=1000,[vial]=100,[13467]=1000,[7068]=400,
    [13457]=1000,[13444]=1700,[fish]=100,[6371]=800},8)
W.show("Alchemy")
local filter=find("All recipes","DropdownButton")
local right=find("Add to plan","Button").parent
local function choose(name)
    filter.options[name]()
    filter:GenerateMenu()
end
choose("Buy missing")
local list=find("Fire Oil","label").parent.parent
local sale,craft,other=list.rows[1],list.rows[2],list.rows[3]
assert(#list.data==3 and sale.entry.recipe.id==17580 and sale.selection:IsShown())
assert(sale.cost.text:find("Sell") and sale.profit.text=="1995c" and sale.output.text=="2×")
assert(sale.title.text:find("Dreamfoil") and sale.context.text:find("Major Mana Potion"))
assert(craft.entry.recipe.id==7837 and craft.profit.text=="1416c")
assert(other.entry.recipe.id==17574 and other.profit.text=="1045c")
assert(right:IsVisible() and not right.add:IsVisible() and W.db.selected==17580)
assert(right.icon:GetParent().iconButton.searchID==herb and sale.iconButton.searchID==herb)
assert(right.profit.text:find("1995c") and right.net.text:find("615c"))
assert(right.roi.text:find("105c") and right.mathText.text:find("2100c"))
assert(list.pageSize==9 and sale:GetHeight()==30)
assert(#right.mats.data==2 and materialButton(herb).price.text=="1900c")
assert(materialButton(herb).origin.text:find("Sell 2") and materialButton(vial).price.text=="95c")
sale.iconButton.scripts.OnEnter(sale.iconButton)
assert(find("Auction history","label").parent:IsVisible())
sale.iconButton.scripts.OnLeave(sale.iconButton)
local linked
function IsShiftKeyDown() return true end
function AuctionHouseFrame:SetSearchText(text) linked=text return true end
sale.iconButton:click()
assert(linked=="Dreamfoil")
function IsShiftKeyDown() return false end
craft:click()
assert(right.add:IsVisible() and W.db.selected==7837)
other:click()
assert(not right.add:IsVisible() and W.db.selected==17574 and not next(W.db.plan))
W.refresh()
assert(other.selection:IsShown() and not sale.selection:IsShown())
find("View recipe","Button"):click()
assert(W.db.filter=="All recipes" and W.db.selected==17574 and right.add:IsVisible())
choose("Buy missing")
local icon=sale.iconButton
icon:GetScript("OnMouseDown")(icon,"LeftButton")
W.saveBrowsePage("Alliance",{[13444]=4000})
W.refresh()
assert(right.add:IsVisible() and sale.entry.recipe.id==17580 and not sale.context:IsVisible())
assert(sale.cost.text:find("Craft") and sale.profit.text=="2800c")
function IsShiftKeyDown() return true end
linked=nil
icon:click()
assert(not linked,"same recipe changed to a different icon while pressed")
function IsShiftKeyDown() return false end
W.saveBrowsePage("Alliance",{[13444]=1700})
W.refresh()
assert(not right.add:IsVisible() and sale.iconButton.searchID==herb)
-- One craft's worth left the bags/bank, leaving enough for another.
bags[herb],bank[herb],bags[vial]=0,3,0
send("BAG_UPDATE_DELAYED")
advance(.3)
assert(right.profit.text:find("1900c") and #right.mats.data==1)
bank[herb]=2
send("PLAYERBANKSLOTS_CHANGED")
advance(.3)
assert(right.profit.text:find("950c") and right.mats.data[1].used==1)
choose("Bags + bank")
assert(list.pageSize==12 and sale:GetHeight()==23)
assert(not next(W.db.plan))
print("Passed reagent-first rows, history, shift-clicks, recipe navigation and one-craft updates.")
