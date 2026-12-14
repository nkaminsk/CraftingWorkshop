-- The same item icon can open sources, search the AH or insert a link.
-- An open chat edit box wins, including while a scan is running.
local W=dofile("tests/client.lua")
local recipe=W.byID[17574]
local active,shift,locked=true,true,false
local links,searches,loading={},0,nil
local draft={}
function IsShiftKeyDown() return shift end
ChatFrameUtil={
    GetActiveWindow=function() return active and draft end,
    InsertLink=function(link)
        assert(active and not locked)
        links[#links+1]=link
        return true
    end,
}
C_ChatInfo={InChatMessagingLockdown=function() return locked end}
function AuctionHouseFrame:SetSearchText() searches=searches+1 return true end
local function hyperlink(id)
    return "|cff1eff00|Hitem:"..id.."::::::::|h["..W.itemName(id).."]|h|r"
end
local cold
function C_Item.GetItemInfo(id)
    if cold~=id then return W.itemName(id),hyperlink(id) end
end
function C_Item.RequestLoadItemDataByID(id) loading=id end
local function press(button)
    button:GetScript("OnMouseDown")(button,"LeftButton")
end
local function check(button,id)
    local before=#links
    press(button)
    button:click()
    assert(#links==before+1 and links[#links]==hyperlink(id),W.itemName(id))
    assert(searches==0 and not opened)
end
W.db.known={[recipe.id]=true}
W.db.plan={[recipe.id]=1}
W.refreshJobs()
W.show(nil,recipe.name)
local portrait=find("Add to plan","Button").parent.name.parent.iconButton
local reagent=materialButton(13463).iconButton
check(portrait,recipe.item)
check(reagent,13463)
AuctionHouseFrame:Hide()
check(materialButton(7068).iconButton,7068)
AuctionHouseFrame:Show()
local before=#links
locked=true
portrait:click()
locked=false
cold=13463
reagent:click()
assert(loading==cold and #links==before and not opened and searches==0)
cold=nil
check(reagent,13463)
local busy=W.busy
W.busy=function() return true end
check(reagent,13463)
W.busy=busy
W.setTab(2)
check(materialButton(7068).iconButton,7068)
check(find(recipe.name,"label").parent.iconButton,recipe.item)
local order=W.createCraftOrder(UIParent)
order:draw({recipe},{})
check(order.inputs.rows[1].iconButton,7068)
check(order.list.rows[1].iconButton,recipe.item)
local guide=W.createFieldGuide(UIParent)
guide:selectMethod("Fishing","Firefin")
check(guide.iconHover,6359)
check(guide.recipes.rows[1].iconButton,6371)
check(guide.items.rows[1].iconButton,6359)
before=#links
press(guide.iconHover)
guide:selectMethod("Herbalism","")
guide.iconHover:click()
local row=guide.items.rows[1]
press(row.iconButton)
guide.items:scroll(1)
row.iconButton:click()
assert(#links==before and searches==0,"do not link a recycled icon")
W.toggleTracker()
W.frame:Hide()
local tracker=W.trackerFrame.rows[1]
check(tracker.iconButton,tracker.entry.item)
assert(not W.frame:IsShown())
active=false
tracker.iconButton:click()
assert(searches==1 and not W.frame:IsShown())
print("Verified chat links, auction search priority, uncached items, lockdown and recycled icons.")
