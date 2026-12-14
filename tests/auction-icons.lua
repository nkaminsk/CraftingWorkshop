-- The Buy tab accepts text without sending a search. A modified icon
-- click must not also select a row, open a profession, or interrupt a scan.
local W=dofile("tests/client.lua")
local ah=AuctionHouseFrame
local shifted,combat,buy=true,false,true
local text,writes,requests,notice=nil,0,0
function IsShiftKeyDown() return shifted end
function InCombatLockdown() return combat end
function ah:SetSearchText(value)
    if not buy then return false end
    text,writes=value,writes+1
    return true
end
function C_Item.GetItemInfo(id)
    if id==13463 then return "Localized Dreamfoil" end
end
function C_AuctionHouse.ReplicateItems() requests=requests+1 end
W.note=function(message) notice=message end
local function down(button)
    local handler=button:GetScript("OnMouseDown")
    if handler then handler(button,"LeftButton") end
end
local function search(button,name)
    local before=writes
    down(button)
    button:click()
    assert(text==name and writes==before+1,"missing or incorrect item search for "..name)
end

local recipe=W.byID[17574]
W.db.known={[17574]=true,[7837]=true}
W.db.plan={[17574]=2}
W.refreshJobs()
SlashCmdList.CRAFTINGWORKSHOP(recipe.name)
send("AUCTION_HOUSE_SHOW")
local portrait=find("Add to plan","Button").parent.name.parent.iconButton
search(portrait,"Greater Fire Protection Potion")
assert(not opened,"modified portrait opened the profession")
search(materialButton(13463).iconButton,"Localized Dreamfoil")
search(materialButton(7068).iconButton,"Elemental Fire")
assert(requests==0)

-- Buy tab unavailable, combat, a closing frame or a running scan.
local before=writes
buy=false
portrait:click()
buy=true
combat=true
portrait:click()
combat=false
local setter=ah.SetSearchText
function ah:SetSearchText() error("frame closed") end
portrait:click()
ah.SetSearchText=setter
W.scan()
assert(W.busy() and requests==1)
notice=nil
portrait:click()
assert(not opened and W.busy() and notice and writes==before)
assert(requests==1,"an icon click sent another auction request")
send("AUCTION_HOUSE_CLOSED")
ah:Hide()
portrait:click()
assert(opened==recipe.id and writes==before,"closed AH must preserve regular icon behavior")
ah:Show()
send("AUCTION_HOUSE_SHOW")

W.setTab(2)
search(materialButton(7068).iconButton,"Elemental Fire")
search(find(recipe.name,"label").parent.iconButton,"Greater Fire Protection Potion")
local selected
local guide=W.createFieldGuide(UIParent,function(r) selected=r end)
guide:selectMethod("Fishing","Firefin")
local oil=guide.recipes.rows[1]
search(oil.iconButton,"Fire Oil")
search(guide.items.rows[1].iconButton,"Firefin Snapper")
search(guide.iconHover,"Firefin Snapper")
assert(not selected,"only an unmodified click should navigate")
shifted=false
before=writes
oil.iconButton:click()
assert(selected==W.byID[7837] and writes==before)
shifted=true

-- Repainting a header or scrolling a row during a press must never
-- send the replacement item's name to the AH.
down(guide.iconHover)
guide:selectMethod("Herbalism","")
guide.iconHover:click()
local row=guide.items.rows[1]
local first=row.entry
down(row.iconButton)
guide.items:scroll(1)
assert(row.entry~=first)
row.iconButton:click()
assert(writes==before,"recycled icon changed the search text")
search(row.iconButton,W.itemName(row.entry.item))
guide:selectMethod("Vendors","Crystal Vial")
search(guide.iconHover,"Crystal Vial")
local order=W.createCraftOrder(UIParent)
order:draw({recipe},{})
search(order.list.rows[1].iconButton,"Greater Fire Protection Potion")
search(order.inputs.rows[1].iconButton,"Elemental Fire")
W.toggleTracker()
W.frame:Hide()
local tracker=W.trackerFrame.rows[1]
search(tracker.iconButton,W.itemName(tracker.entry.item))
assert(not W.frame:IsShown() and requests==1)
print("Passed Shift-click Auction House search, item names, native actions, redraws and scan isolation.")
