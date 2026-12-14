-- Item IDs, recipe spell IDs and texture file IDs are different namespaces.
local W=dofile("tests/client.lua")
local methods=getmetatable(UIParent).__index
local function file(id) return id+8000000 end
function methods:SetTexture(id) self.texture=id end
local shown
function GameTooltip:SetItemByID(id) shown=id end
function GameTooltip:GetItem() return W.itemName(shown),"item:"..shown,shown end
C_Item.GetItemIconByID=function(id)
    assert(W.names[id],"expected a catalog item ID")
    return file(id)
end
local checks=0
local function hover(button,id)
    assert(button:IsVisible())
    shown=nil
    button.scripts.OnEnter(button)
    assert(shown==id,"expected tooltip for "..id..", got "..tostring(shown))
    button.scripts.OnLeave(button)
    checks=checks+1
end
local function check(row,id)
    assert(row.icon.texture==file(id),"wrong texture for "..W.itemName(id))
    hover(row.iconButton,id)
end
local potion=W.byID[17574]
W.db.known={[17574]=true,[7837]=true}
W.db.plan={[17574]=2}
W.refreshJobs()
SlashCmdList.CRAFTINGWORKSHOP(potion.name)
check(find(potion.name,"label").parent,13457)
check(find("Add to plan","Button").parent.name.parent,13457)
check(materialButton(13463),13463)
W.setTab(2)
check(find(potion.name,"label").parent,13457)
check(materialButton(7068),7068)
W.openTrackerItems()
check(materialButton(8925),8925)
W.toggleTracker()
W.frame:Hide()
local first=W.trackerFrame.rows[1]
assert(first.icon.texture==file(first.entry.item))
first.iconButton.scripts.OnEnter(first.iconButton)
assert(GameTooltip:GetText()==W.itemName(first.entry.item),"tracker keeps compact source tooltip")
first.iconButton.scripts.OnLeave(first.iconButton)
local steps=W.createCraftOrder(UIParent)
steps:draw({potion},{})
check(steps.list.rows[1],13457)
check(steps.inputs.rows[1],7068)
local guide=W.createFieldGuide(UIParent)
guide:selectMethod("Fishing","Firefin")
check(guide.items.rows[1],6359)
check(guide.recipes.rows[1],6371)
assert(guide.icon.texture==file(6359))
hover(guide.iconHover,6359)
guide.search:SetText("missing material")
assert(not guide.iconHover:IsVisible(),"empty details must hide the hover area")
guide:selectMethod("Vendors","Crystal Vial")
check(guide.items.rows[1],8925)
assert(guide.icon.texture==file(8925))
hover(guide.iconHover,8925)

-- A cold cache must never show the last item in a reused row.
local icon=UIParent:CreateTexture()
local cached={}
C_Item.GetItemIconByID=nil
C_Item.GetItemInfoInstant=function(id)
    if id==13463 then return id,"Trade Goods","Herb","",file(id),7,9 end
end
W.ui.itemIcon(icon,13463)
assert(icon.texture==file(13463),"instant data supplies the fifth return, not the item ID")
C_Item.GetItemIconByID=function(id) return cached[id] end
local callbacks={}
Item={CreateFromItemID=function(_,id)
    return {
        IsItemEmpty=function() return false end,
        IsItemDataCached=function() return false end,
        ContinueOnItemLoad=function(_,callback)
            assert(not callbacks[id],"duplicate request for a pending icon")
            callbacks[id]=callback
        end
    }
end}
cached[7068]=0
W.ui.itemIcon(icon,7068)
W.ui.itemIcon(icon,7068)
local second=UIParent:CreateTexture()
W.ui.itemIcon(second,7068)
assert(icon.texture==134400,"fallback replaces stale texture")
W.ui.itemIcon(icon,8925)
W.ui.itemIcon(icon,7068)
W.ui.itemIcon(icon,8925)
cached[7068]=file(7068)
callbacks[7068]()
assert(icon.texture==134400,"late response cannot repaint a recycled icon")
assert(second.texture==file(7068),"one cold load serves every icon still showing that item")
cached[8925]=file(8925)
callbacks[8925]()
assert(icon.texture==file(8925),"correct response updates texture without a full redraw")
function GameTooltip:GetItem() return nil end
W.ui.itemTip(8925)
assert(GameTooltip:GetText()==W.itemName(8925),"uncached tooltip uses the catalog name")
print("Verified "..checks.." distinct item tooltip targets, compact tracker and asynchronous icon fallback.")
