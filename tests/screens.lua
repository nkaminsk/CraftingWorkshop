-- Run with lua tests/screens.lua ./ from the addon folder.
-- Add --json as the second argument to export the simulated frames.
-- WoW sizes and anchors the bottom tabs based on game fonts. The tab
-- widths below are for the preview. Only content bounds are asserted.
local ctx = dofile("tests/ui-sample.lua")
local W=ctx.W
local function encode(t)
    if type(t)=="string" then
        return '"'..t:gsub("\\","\\\\"):gsub('"','\\"'):gsub("\n","\\n"):gsub("\r","\\r"):gsub("\t","\\t")..'"'
    end
    if type(t)~="table" then return tostring(t) end
    local result={}
    if #t>0 then
        for i=1,#t do result[#result+1]=encode(t[i]) end
        return "["..table.concat(result,",").."]"
    end
    for k,v in pairs(t) do result[#result+1]=encode(k)..":"..encode(v) end
    table.sort(result)
    return "{"..table.concat(result,",").."}"
end
local states,parts,pool={},{},{}
local seen=0
local function put(name,overlay)
    local root=overlay or W.frame
    local screen={nodes={},tab=W.frame.selectedTab}
    if overlay then screen.tracker=true screen.width,screen.height=root.width,root.height end
    if screen.tab==1 then screen.recipe=W.db.selected end
    assert(screen.tab>=1 and screen.tab<=3)
    assert(W.frame.scan==nil and W.frame.house==nil and root:IsVisible())
    if overlay then assert(not W.frame:IsVisible()) else assert(W.frame.cached:IsVisible()) end
    assert(not pcall(find,"Search in AH","Button"))
    assert(not pcall(find,"Refresh recipe","Button"))
    assert(#AuctionHouseFrame.children==(name:sub(1,3)=="ah-" and 1 or 0))
    local function walk(frame,ox,oy,width,height)
        if not frame:IsVisible() then return end
        local x,y,w,h=frame.px or 0,frame.py or 0,frame.width,frame.height
        if frame.fill then w,h=width,height end
        if frame.center then x,y=(width-w)/2,(height-h)/2 end
        local tpl=frame.template
        if tpl=="PanelTabButtonTemplate" then
            local ww={141,131,117}
            x,y,w,h=12,588,ww[frame.id],32
            for i=1,frame.id-1 do x=x+ww[i]+4 end
        else
            assert(w and h,frame.kind..frame.text)
            assert(x>=0 and y>=0 and x+w<=width and y+h<=height, name.." outside parent "..frame.kind.." "..frame.text.." "..x..","..y..","..w..","..h.." in "..width.."x"..height)
        end
        x,y=ox+x,oy+y
        local node={x=x,y=y,w=w,h=h,k=tpl or frame.kind}
        node.txt=frame.text~="" and frame.text or nil
        if frame.enabled==false then node.off=true end
        if frame.id then node.tab=frame.id end
        node.font=frame.font
        if frame.align~="LEFT" then node.align=frame.align end
        if frame.wrap then node.wrap=true end
        node.color=frame.tint
        node.icon=frame.tex
        local parent=frame:GetParent()
        if parent.entry and parent.entry.goal then
            if frame==parent.dismiss then node.dismiss=parent.entry.item end
            if frame==parent.toggle then node.toggle=parent.entry.item end
            if frame==parent.name then node.material=parent.entry.item end
        end
        if frame.entry then
            local e=frame.entry
            if e.recipe then node.rid=e.recipe.id elseif e.job then node.rid=e.id end
            node.item=e.item or (type(e[1])=="number" and e[1] or nil)
            if e.kind then node.entry=e.kind end
        end
        if frame.scripts.OnEnter then
            frame.scripts.OnEnter(frame)
            if #ctx.tooltip()>0 then node.tip=ctx.tooltip() end
            if frame.scripts.OnLeave then frame.scripts.OnLeave(frame) end
        end
        if node.k~="Frame" and not (node.k=="label" and not node.txt) then
            local fingerprint=encode(node)
            if not pool[fingerprint] then
                parts[#parts+1]=node
                pool[fingerprint]=#parts
            end
            screen.nodes[#screen.nodes+1]=pool[fingerprint]
        end
        for _,child in ipairs(frame.children) do walk(child,x,y,w,h) end
    end
    for _,frame in ipairs(root.children) do walk(frame,0,0,root.width,root.height) end
    assert(not states[name] and #screen.nodes>0)
    seen=seen+1
    states[name]=screen
end
local ids={17574,17580,17571,17575,17576,17577,2335,1251734}
local function selectRecipe(id)
    find(W.byID[id].name,"label").parent:click()
    assert(W.db.selected==id)
end
local function recipes(prefix)
    for _,id in ipairs(ids) do
        selectRecipe(id)
        if id==17575 then
            assert(find("All recipes","DropdownButton"):IsVisible())
            assert(find(W.byID[17574].name,"label").parent.status.text=="")
            assert(find(W.byID[17575].name,"label").parent.status.text:find("%*"))
            assert(find(W.source(W.byID[17575]),"label"):IsVisible())
            assert(find("Add to plan","Button").enabled)
        end
        local name=prefix.."recipe-"..id
        put(name)
        for _,mat in ipairs(W.byID[id].mats) do
            materialButton(mat[1]):click()
            put(name.."-"..mat[1])
        end
    end
    selectRecipe(17574)
    local filter=find("All recipes","DropdownButton")
    for _,name in ipairs({"Unlearned","Known & profitable","Bags + bank","Buy missing","All recipes"}) do
        filter.options[name]()
        filter:GenerateMenu()
        put(prefix..name)
    end
    assert(W.db.selected==17580,"Major Mana Potion leads the flat profit ranking")
    CraftingWorkshopFrameTab2:click()
    materialButton(13463):click()
    put(prefix.."plan")
    for _,id in ipairs({8925,7067,7068,13467,13465,13466}) do
        materialButton(id):click()
        put(prefix.."plan-"..id)
    end
    materialButton(13463):click()
    CraftingWorkshopFrameTab1:click()
end
-- Test the tracker separately so a hidden completed row can be recovered
-- through the exact same menu used by a player.
local originalCount=C_Item.GetItemCount
local bank={[13463]=8,[7068]=6}
local originalIcecap=bags[13467]
bags[13467]=8
C_Item.GetItemCount=function(id,includeBank)
    return (bags[id] or 0)+(includeBank and bank[id] or 0)
end
local function click(text) find(text,"Button"):click() end
local function materials(view)
    local _,_,_,_,targets=W.plan()
    for _,target in ipairs(targets) do
        local id=target.item
        local row=materialButton(id)
        assert(row.count:GetText()==tostring(target.missing))
        assert(row.price:GetText()==W.money(W.planQuote(target).price))
        row:click()
        if id==13467 then
            assert(find("Gathering saves  @3000@ each","label"):IsVisible())
            assert(find("Goal met in bags.\nNeed 0  ·  4 extra","label"):IsVisible())
        end
        put(id==13463 and view or view.."-"..id)
    end
    materialButton(13463):click()
end
CraftingWorkshopFrameTab2:click()
click("Turn tracker on")
materials("stock")
click("Tracker items")
put("all-items")
W.frame:Hide()
local overlay=W.trackerFrame
put("all-tracked",overlay)
for _,id in ipairs({8925,13465}) do
    for _,row in ipairs(overlay.rows) do
        if row.entry and row.entry.item==id then row.dismiss:click() break end
    end
end
put("tracker",overlay)
overlay.fold:click()
put("folded",overlay)
overlay.fold:click()
overlay.rows[1]:click()
materials("items")
click("Bags + bank")
materials("bag-items")
click("Shopping list")
materials("bag-stock")
click("Tracker items")
click("Show all")
W.frame:Hide()
put("bag-tracker",overlay)
overlay.title:click()
click("Bags only")
click("Shopping list")
click("Turn tracker off")
CraftingWorkshopFrameTab1:click()
bags[13467]=originalIcecap
C_Item.GetItemCount=originalCount
local command=SlashCmdList.CRAFTINGWORKSHOP
command("fishing firefin")
put("fishing")
assert(find("Firefin Snapper","label"):IsVisible())
find("Fire Oil","label").parent:click()
assert(W.frame.selectedTab==1 and W.db.selected==7837)
command("herbs Dreamfoil")
put("herbalism")
command("gather")
put("gathering")
command("Greater Fire Protection Potion")
assert(not pcall(find,"Set target","Button"))
put("selected-recipe")
command("plan")
assert(W.frame.selectedTab==2 and find("Greater Fire Protection Potion","label"):IsVisible())
assert(not pcall(find,"Stock targets","Button"))
assert(find("Queued recipes  ·  Sale and profit totals","label"):IsVisible())
assert(find("Materials","label"):IsVisible())
put("manual-plan")
click("Craft order")
CraftingWorkshopFrameTab3:click()
CraftingWorkshopFrameTab2:click()
assert(find("Materials","label"):IsVisible())
command("steps")
put("steps")
click("Make my own")
put("steps-make")
click("Compare costs")
click("Shopping list")
command("Greater Fire Protection Potion")
find("Greater Fire Protection Potion","label").parent:click()
local search=find("Greater Fire Protection Potion","EditBox")
click("Flat list")
search:SetText("")
local initial=seen
recipes("")
local offsite=seen-initial
send("AUCTION_HOUSE_SHOW")
recipes("ah-")
-- The same Workshop state should be identical with the native AH open.
local paired={}
for key in pairs(states) do
    if key:sub(1,3)=="ah-" then
        assert(encode(states[key])==encode(states[key:sub(4)]),"unexpected live UI difference in "..key)
        paired[#paired+1]=key
    end
end
assert(#paired==offsite)
for _,key in ipairs(paired) do states[key]=nil end
local scan=find("Workshop 13:00","Button")
assert(scan.parent==AuctionHouseFrame and not scan.enabled)
send("AUCTION_HOUSE_CLOSED")
assert(not scan:IsVisible())
assert(W.evaluate(W.byID[17574]).profit==9900)
assert(W.evaluate(W.byID[17575]).profit==6300)
assert(seen==2*offsite+initial and seen>=90)
if arg[2]=="--json" then
    io.write(encode({states=states,parts=parts,title=W.frame.title,width=W.frame.width,height=W.frame.height}))
else
    print("Verified "..seen.." screen checks, including the tracker, bank counts and matching Workshop views at and away from an auctioneer.")
end
