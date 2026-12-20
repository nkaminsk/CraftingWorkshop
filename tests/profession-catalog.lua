-- Forever's native list may omit an unlearned recipe entirely. The overlay
-- can still plan it without handing a catalog record to Blizzard's form.
function GetProfessions() return 1 end
function GetProfessionInfo() return "Alchemy",0,300,300,0,0,171 end
local W=dofile("tests/client.lua")
local api=C_TradeSkillUI
local oil,fire,frost=W.byID[7837],W.byID[17574],W.byID[17575]
local well,stone=W.byID[1230564],W.byID[17551]
local native={recipeID=9900001,name="Experimental Distillate",learned=true,categoryID=2448}
assert(not W.byID[native.recipeID])
function api.GetBaseProfessionInfo() return {professionID=171,professionName="Alchemy"} end
local water={recipeID=1277779,name="Blessed Moonwell Water",categoryID=2448,learned=false}
function api.GetAllRecipeIDs()
    return {well.id,stone.id,oil.id,fire.id,native.recipeID,native.recipeID,water.recipeID,7418,9900004}
end
function api.GetFilteredRecipeIDs() return {oil.id} end
function api.GetRecipeInfo(id)
    if id==native.recipeID then return native end
    if id==water.recipeID then return water end
    if id==7418 then return {recipeID=id,learned=true,name="Enchant Bracer - Inferior Stamina"} end
    if id==9900004 then return {recipeID=id,learned=true,name="New Enchant",categoryID=2496} end
    if id==oil.id or id==stone.id or id==fire.id or id==well.id then
        return {recipeID=id,name=W.byID[id].name,learned=id~=fire.id,categoryID=W.recipeCategoryIDs[id]}
    end
end
local writes={}
for _,name in ipairs({"SetShowLearned","SetShowUnlearned","SetRecipeItemNameFilter",
    "SetOnlyShowMakeableRecipes","SetOnlyShowSkillUpRecipes","OpenRecipe","CraftRecipe"}) do
    api[name]=function() writes[#writes+1]=name end
end
local page=CreateFrame("Frame",nil,ProfessionsFrame)
ProfessionsFrame.CraftingPage=page
page:SetSize(673,594)
page.RecipeList=CreateFrame("Frame",nil,page)
page.RecipeList:SetSize(304,517)
local dropdown=CreateFrame("DropdownButton",nil,page.RecipeList)
page.RecipeList.FilterDropdown=dropdown
local searchBox=CreateFrame("EditBox",nil,page.RecipeList)
page.RecipeList.SearchBox=searchBox
local resets,searchUpdates=0,0
dropdown.ResetButton=CreateFrame("Button",nil,dropdown)
dropdown.ResetButton:SetScript("OnClick",function() resets=resets+1 end)
searchBox:SetScript("OnTextChanged",function() searchUpdates=searchUpdates+1 end)
local modifyFilter
Menu={ModifyMenu=function(tag,modify)
    assert(tag=="MENU_PROFESSIONS_FILTER" and not modifyFilter,"register one native recipe filter")
    modifyFilter=modify
end}
local function menu(owner)
    local choices={}
    local root={}
    function root:CreateTitle(text) assert(owner==dropdown and text~="") end
    function root:CreateDivider() assert(owner==dropdown) end
    function root:CreateRadio(label,check,change,data)
        assert(owner==dropdown and not choices[label],"unexpected native filter entry")
        choices[label]={checked=function() return check(data) end,click=function() change(data) end}
    end
    modifyFilter(owner,root)
    return choices
end
local function checkMode(mode)
    local choices=menu(dropdown)
    for _,label in ipairs({"Learned","All","Unlearned"}) do
        assert(choices[label] and (not not choices[label].checked())==(label==mode),
            "wrong checked option for "..mode.." on "..label)
    end
end
local function choose(mode)
    local choice=assert(menu(dropdown)[mode],"no native recipe filter for "..mode)
    choice.click()
    checkMode(mode)
end
local box=CreateFrame("Frame",nil,page.RecipeList)
page.RecipeList.ScrollBox=box
function box:ForEachFrame() end
ScrollUtil={AddInitializedFrameCallback=function() end}
-- Render one viewport and recycle matching templates across data changes.
local widget=getmetatable(box).__index
function widget:SetWidth(width) self.width=width end
function widget:GetStringWidth() return #self:GetText()*6 end
function widget:SetAtlas(atlas) self.atlas=atlas end
ScrollBoxConstants={DiscardScrollPosition=false,RetainScrollPosition=true,AlignNearest=-1}
function CreateDataProvider(rows) return rows end
function CreateScrollBoxListLinearView()
    local view={}
    function view:SetElementFactory(factory) self.factory=factory end
    function view:SetElementExtentCalculator(extent) self.extent=extent end
    return view
end
-- Model the client's click dispatch. A normal action button is clicked
-- by WoW between PreClick and PostClick. Only the delegate opens the form.
local createFrame=CreateFrame
function CreateFrame(kind,name,parent,template)
    local button=createFrame(kind,name,parent,template)
    if template=="ProfessionsOutputButtonTemplate" then
        button.Icon=button:CreateTexture()
        button.Count=button:CreateFontString()
        button.CountShadow=button:CreateTexture()
    elseif template=="InsecureActionButtonTemplate" then
        local attrs={}
        function button:SetAttribute(key,value) attrs[key]=value end
        function button:press(mouse) self.scripts.OnMouseDown(self,mouse or "LeftButton") end
        function button:release(mouse)
            mouse=mouse or "LeftButton"
            assert(not self.scripts.OnClick,"keep Blizzard's dispatch script")
            self.scripts.PreClick(self,mouse)
            if mouse=="LeftButton" and attrs.type1=="click" and attrs.clickbutton1 then
                assert(attrs.useOnKeyDown==false and not InCombatLockdown())
                attrs.clickbutton1:click(mouse)
            end
            self.scripts.PostClick(self,mouse)
            assert(not attrs.clickbutton1,"never retain a recycled target")
        end
        function button:click(mouse) self:press(mouse) self:release(mouse) end
    end
    return button
end
local function nativeRow(parent,template)
    local row=CreateFrame("Button",nil,parent,template)
    row.Click=row.click
    function row:GetElementData() return self.data end
    if template=="ProfessionsRecipeListCategoryTemplate" then
        row.RankBar=CreateFrame("Frame",nil,row)
        function row:SetHeaderText(text) self.header=text end
        function row:UpdateCollapsedState(value) self.collapsed=value end
    else
        assert(template=="ProfessionsRecipeListRecipeTemplate",template)
        row.Label,row.Count=row:CreateFontString(),row:CreateFontString()
        row.SkillUps=CreateFrame("Button",nil,row)
        row.SkillUps:SetSize(26,15)
        row.SkillUps.Icon=row.SkillUps:CreateTexture()
        row.SkillUps.Text=row.SkillUps:CreateFontString()
        row.LockedIcon=CreateFrame("Button",nil,row)
        row.LockedIcon:SetSize(17,16)
        function row.Label:GetPoint() return "LEFT",row.SkillUps,"RIGHT",4,0 end
        function row:GetLabelColor() return self.learned and "normal" or "disabled" end
        function row:SetLabelFontColors(color) self.color=color end
        function row:SetSelected(value) self.selected=value end
        function row:SetCraftableCount()
            self.Count:SetShown(self.craftCount~=nil)
            self.Count:SetText(self.craftCount and (" ["..self.craftCount.."] ") or "")
        end
        function row:Init(entry)
            assert(entry.learned,"only initialize Blizzard rows with learned recipes")
            self.learned=true
            self.Label:SetText(entry.name)
            self.Label:SetWidth(math.min(self:GetWidth()-36,self.Label:GetStringWidth()))
            self:SetCraftableCount()
            self.LockedIcon:Hide()
            self.SkillUps:Hide()
        end
    end
    return row
end
function ScrollUtil.InitScrollBoxListWithScrollBar(scroll,bar,view)
    scroll.rows,scroll.data={},{}
    local function render(offset)
        for _,row in ipairs(scroll.rows) do row:Hide() end
        local prior=scroll.rows
        scroll.rows,scroll.offset={},offset
        for i=1,math.min(22,#scroll.data-offset) do
            local entry=scroll.data[offset+i]
            view.factory(function(template,init)
                local row=prior[i]
                if not row or row.template~=template then row=nativeRow(scroll,template) end
                row:SetSize(271,view.extent(offset+i,entry))
                scroll.rows[i],row.data=row,entry
                init(row,entry)
                row:Show()
            end,entry)
        end
    end
    function scroll:SetDataProvider(rows,retain)
        self.data=rows
        render(retain and math.min(self.offset or 0,math.max(0,#rows-22)) or 0)
    end
    function scroll:ScrollToElementData(entry)
        for i,v in ipairs(self.data) do
            if v==entry and (i<=self.offset or i>self.offset+22) then render(i-1) return end
        end
    end
    function scroll:ForEachFrame(fn)
        for _,row in ipairs(self.rows) do fn(row,row.data) end
    end
end
Professions={InLocalCraftingMode=function() return true end}
local form=CreateFrame("Frame",nil,page)
page.SchematicForm=form
function form:GetRecipeInfo() return self.currentRecipeInfo end
function form:Init(info)
    if info and not info.learned then writes[#writes+1]="unlearned schematic" end
    self.currentRecipeInfo=info
end
function hooksecurefunc(object,name,hook)
    local original=object[name]
    object[name]=function(...) original(...) hook(...) end
end
form:Init(api.GetRecipeInfo(oil.id))
send("ADDON_LOADED","Blizzard_Professions")
-- Reopening an already selected profession need not fire TRADE_SKILL_SHOW.
advance(.4)
assert(W.atProfession and W.activeJob=="Alchemy","recognize an already open local crafting page")
checkMode("All")
send("TRADE_SKILL_CLOSE")
box:Hide()
box:Show()
box:Hide()
advance(.5)
assert(not W.atProfession and not W.activeJob,"do not revive the closed page")
box:Show()
local ready=false
api.IsTradeSkillReady=function() return ready end
advance(.4)
assert(not W.atProfession)
ready=true
advance(.6)
assert(W.atProfession and W.activeJob=="Alchemy","page shown without casting a profession spell")
send("TRADE_SKILL_CLOSE")
send("TRADE_SKILL_LIST_UPDATE")
send("TRADE_SKILL_CLOSE")
advance(.5)
assert(not W.atProfession,"pending update revived a closed profession")
send("TRADE_SKILL_SHOW")
advance(.4)
assert(W.activeJob=="Alchemy" and W.learned(oil) and W.status(frost)=="Unlearned")
assert(modifyFilter and not next(menu(CreateFrame("DropdownButton"))),"ignore unrelated profession menus")
for _,child in ipairs(page.children) do
    if child.kind=="Button" then
        local text=child:GetText()
        assert(text~="All" and text~="Learned" and text~="Unlearned","no extra mode buttons")
    end
end
checkMode("All")
assert(box:IsVisible() and W.professionCatalog:IsVisible())
local catalog=assert(W.professionCatalog)
assert(catalog:GetParent()==page and catalog:IsVisible())
assert(catalog.detail:GetWidth()+306+10<=page:GetWidth(),"keep the catalog inside the native window")
local function entries()
    local byID={}
    for _,entry in ipairs(catalog.list.data) do
        if entry.id then
            assert(not byID[entry.id],"duplicate recipe "..entry.id)
            byID[entry.id]=entry
        end
    end
    return byID
end
local function search(text)
    local before=searchUpdates
    searchBox:SetText(text)
    advance(.3)
    assert(searchUpdates==before+1 and searchBox:GetText()==text,"keep Blizzard's search handler")
    return entries()
end
local function selectRow(id)
    for _,row in ipairs(catalog.list.rows) do
        if row.entry and row.entry.id==id then row:click() return end
    end
    error("missing visible recipe "..id)
end
local function recipeRow(id)
    for _,row in ipairs(catalog.list.rows) do
        if row.entry and row.entry.id==id then return row end
    end
end
-- Reproduce a session in which OpenRecipe silently does nothing and the
-- learned row is outside the native viewport. Only the matching click works.
do
    local calls,opens,scrolls=0,0,0
    local original=api.OpenRecipe
    api.OpenRecipe=function() opens=opens+1 end
    local function nodeFor(id)
        return {GetData=function() return {recipeInfo=api.GetRecipeInfo(id)} end}
    end
    local button=CreateFrame("Button",nil,box)
    button.node=nodeFor(oil.id)
    function button:GetElementData() return self.node end
    button:SetScript("OnClick",function(self,mouse)
        calls=calls+1
        assert(mouse=="LeftButton" and self.node:GetData().recipeInfo.recipeID==stone.id)
        form:Init(self.node:GetData().recipeInfo)
    end)
    function box:ForEachFrame(fn) return fn(button,button.node) end
    function box:ScrollToElementDataByPredicate(predicate,align,offset,instant)
        assert(instant and align==ScrollBoxConstants.AlignNearest and offset==0)
        scrolls=scrolls+1
        local node=nodeFor(stone.id)
        if predicate(node) then button.node=node end
    end
    search(stone.name)
    local proxy=assert(recipeRow(stone.id).action,"no native click for Stonescale Oil")
    proxy:press()
    assert(scrolls==1 and calls==0 and button.node:GetData().recipeInfo.recipeID==stone.id)
    proxy:release()
    assert(calls==1 and opens==0 and scrolls==1 and not catalog.cover:IsVisible())
    assert(catalog.selected.id==stone.id and find("Track in plan","Button").recipe==stone.id)
    proxy:press()
    search(well.name)
    proxy:release()
    assert(calls==1 and opens==0 and not catalog.selected,"discard a recycled row press")
    search(oil.name)
    recipeRow(oil.id).action:click()
    local d=catalog.detail
    assert(opens==1 and calls==1 and d:IsVisible() and d.title:GetText()==oil.name)
    assert(d.output.Count:GetText()=="2" and d.output.Count:IsShown() and d.iconButton.searchID==oil.item)
    assert(d.ingredients[1].iconButton.searchID==oil.mats[1][1])
    assert(not catalog.notice:IsVisible() and not pcall(find,"Track in plan","Button"))
    advance(5)
    assert(d:IsVisible() and not catalog.notice:IsVisible() and opens==1,"no retry loop or waiting label")
    search(stone.name)
    local stale=recipeRow(stone.id).action
    stale:press()
    button.node=nodeFor(oil.id)
    stale:release()
    assert(calls==1 and opens==1 and not catalog.cover:IsVisible(),"revalidate the native row on release")
    button.node=nodeFor(stone.id)
    search(fire.name)
    selectRow(fire.id)
    assert(catalog.detail==d and d:IsVisible() and not d.output.Count:IsShown())
    assert(d.title:GetText()==fire.name and d.iconButton.searchID==fire.item)
    assert(d.ingredients[1].iconButton.searchID==fire.mats[1][1])
    assert(not d.ingredients[#fire.mats+1]:IsVisible() and not d.native:IsVisible())
    assert(calls==1 and opens==1,"locked recipes never activate a native button")
    search(oil.name)
    recipeRow(oil.id).action:click()
    assert(d.native:IsVisible())
    search("no matching name")
    assert(not d.native:IsVisible(),"do not leave a fallback button on an empty search")
    search(oil.name)
    recipeRow(oil.id).action:click()
    function form:GetTransaction() return {GetRecipeID=function() return oil.id end} end
    d.native:click()
    assert(not catalog:IsVisible() and not pcall(find,"Track in plan","Button"))
    form.GetTransaction=nil
    W.refreshProfessionControls()
    assert(not catalog:IsVisible() and find("Track in plan","Button").recipe==stone.id)
    SlashCmdList.CRAFTINGWORKSHOP("rows on")
    assert(catalog:IsVisible(),"explicitly restore the list without reopening the profession")
    recipeRow(oil.id).action:click()
    d.native:click()
    send("TRADE_SKILL_CLOSE")
    send("TRADE_SKILL_SHOW")
    advance(.4)
    assert(catalog:IsVisible(),"the native list bypass only lasts for this visit")
    function box:ForEachFrame() end
    box.ScrollToElementDataByPredicate=nil
    api.OpenRecipe=original
    search("")
end
local mixed=entries()
-- The first visible row may be a locked Camping recipe. Opening the
-- profession, changing a filter and typing must not click a learned row.
form:Init(nil)
send("TRADE_SKILL_SHOW")
advance(.4)
form:Init(api.GetRecipeInfo(well.id))
assert(catalog.selected and catalog.selected.id==well.id and not catalog.cover:IsVisible(),
    "late Mana Well form must win over the first unlearned row")
choose("Unlearned")
assert(catalog.cover:IsVisible() and catalog.detail:IsVisible())
choose("All")
assert(catalog.selected.id==well.id and not catalog.cover:IsVisible(),"recover Mana Well after filtering")
search(oil.name)
assert(catalog.cover:IsVisible() and not catalog.detail:IsVisible() and not catalog.selected,
    "typing a learned name cannot keep the previous crafting form or invent a learned selection")
search("")
assert(catalog.selected.id==well.id and not catalog.cover:IsVisible())
local defaultOpen=api.OpenRecipe
local requested={}
function api.OpenRecipe(id) requested[#requested+1]=id end
search(oil.name)
selectRow(oil.id)
assert(requested[1]==oil.id and catalog.cover:IsVisible())
search(well.name)
selectRow(well.id)
-- A late response for the first click must not overwrite the newer one.
form:Init(api.GetRecipeInfo(oil.id))
send("OPEN_RECIPE_RESPONSE",oil.id)
assert(catalog.cover:IsVisible() and catalog.selected.id==well.id)
form:Init(api.GetRecipeInfo(well.id))
assert(not catalog.cover:IsVisible())
search("")
selectRow(1263005)
form:Init(api.GetRecipeInfo(well.id))
assert(catalog.selected.id==1263005 and catalog.detail:IsVisible(),"preserve an explicit locked preview")
choose("Learned")
assert(catalog.selected.id==well.id and not catalog.cover:IsVisible())
search(well.name)
form:Init(api.GetRecipeInfo(oil.id))
selectRow(well.id)
assert(requested[#requested]==well.id and catalog.cover:IsVisible())
send("OPEN_RECIPE_RESPONSE",well.id)
assert(catalog.cover:IsVisible(),"an API response alone must never expose an unrelated recipe")
form:Init(api.GetRecipeInfo(well.id))
assert(catalog:IsVisible() and not catalog.cover:IsVisible())
-- If Workshop asks for a recipe outside the current search, never
-- attribute the previous form, Create button or tracker to that request.
form:Init(api.GetRecipeInfo(oil.id))
search(oil.name)
choose("Unlearned")
W.openRecipe(well)
send("OPEN_RECIPE_RESPONSE",well.id)
assert(catalog.cover:IsVisible() and not catalog.selected and not pcall(find,"Track in plan","Button"))
assert(catalog.notice:GetText():find("filter",1,true))
send("TRADE_SKILL_LIST_UPDATE")
advance(.4)
assert(catalog.cover:IsVisible() and not catalog.selected)
search("")
W.openRecipe(oil)
choose("Unlearned")
selectRow(1263005)
form:Init(api.GetRecipeInfo(oil.id))
send("OPEN_RECIPE_RESPONSE",oil.id)
assert(catalog.selected.id==1263005 and catalog.detail:IsVisible() and not W.pendingRecipe)
checkMode("Unlearned")
choose("All")
-- A freshly initialized form can still have the previous transaction.
function form:GetTransaction() return {GetRecipeID=function() return well.id end} end
form:Init(api.GetRecipeInfo(oil.id))
assert(catalog.cover:IsVisible() and not pcall(find,"Track in plan","Button"))
form.GetTransaction=nil
api.OpenRecipe=defaultOpen
form:Init(api.GetRecipeInfo(oil.id))
search("")
choose("All")
assert(#writes==0)
assert(catalog.search==searchBox and catalog.selected.id==oil.id and not catalog.cover:IsVisible(),
    "keep the native search and active learned form")
assert(catalog.list.rows[1].template=="ProfessionsRecipeListCategoryTemplate" or
    catalog.list.rows[1].template=="ProfessionsRecipeListRecipeTemplate")
search(oil.name)
local row=assert(recipeRow(oil.id))
assert(not row.chance:IsShown() and not row.SkillUps:IsShown(),"no chance or placeholder at 300")
assert(row.Label.anchorArgs[4]<10,"reclaim icon space at max skill")
function GetProfessionInfo() return "Alchemy",0,80,300,0,0,171 end
send("SKILL_LINES_CHANGED")
advance(.6)
choose("Learned")
row=assert(recipeRow(oil.id))
assert(row.chance:IsShown() and row.chance:GetText():find("100%",1,true) and not row.SkillUps:IsShown())
assert(row.Label.anchorArgs[4]>=32 and row.Label.anchorArgs[4]<=40)
-- Forever can mark every learned recipe as unable to skill up.
local filtered=api.GetFilteredRecipeIDs
function api.GetFilteredRecipeIDs() return {} end
function api.GetOnlyShowSkillUpRecipes() return true end
send("TRADE_SKILL_LIST_UPDATE")
advance(.5)
assert(entries()[oil.id],"skill-up filter should use the same chance as the row")
api.GetFilteredRecipeIDs,api.GetOnlyShowSkillUpRecipes=filtered,nil
row=assert(recipeRow(oil.id))
W.saveBrowseSnapshot({[oil.item]=99999999},1)
W.refresh()
assert(row.sale:GetText()=="99999999c" and row.sale:IsShown(),"sale price is the unit AH ask")
local _,_,_,estimate=W.plan(true,{[oil.id]=1})
assert(estimate[oil.id].totalSell==199999998 and W.yield(oil)==2,"plan values both finished items")
assert(row.Label:GetWidth()+row.sale:GetStringWidth()+row.Label.anchorArgs[4]<row:GetWidth())
row.craftCount=999
send("BAG_UPDATE_DELAYED")
advance(.3)
assert(row.Count:IsShown() and row.Label:GetWidth()+row.sale:GetStringWidth()+row.Count:GetStringWidth()
    +row.Label.anchorArgs[4]<row:GetWidth())
row.craftCount=nil
advance(86401)
assert(row.sale:IsShown() and row.sale:GetText():find("~",1,true) and row.sale:GetText():find("99999999c",1,true),
    "mark yesterday's ask as an estimate even with Workshop closed")
advance(13*86400)
assert(not row.sale:IsShown(),"hidden Workshop must not leave stale prices on screen")
choose("All")
search("")
api.GetOnlyShowMakeableRecipes=function() return true end
send("TRADE_SKILL_LIST_UPDATE")
advance(.4)
assert(entries()[oil.id] and not entries()[fire.id] and not entries()[native.recipeID])
local makeable=api.GetFilteredRecipeIDs
api.GetFilteredRecipeIDs=function() return {} end
send("BAG_UPDATE_DELAYED")
advance(.35)
assert(not next(entries()),"bag changes must refilter makeable rows")
api.GetFilteredRecipeIDs=makeable
choose("Unlearned")
assert(not next(entries()) and catalog.cover:IsVisible(),"no craft from the previous selection")
api.GetOnlyShowMakeableRecipes=nil
choose("All")
local endRow=catalog.list.data[#catalog.list.data]
catalog.list:ScrollToElementData(endRow)
assert(catalog.list.offset>0)
search("potion")
assert(catalog.list.offset==0,"reset the scrolled list when a search removes the prior selection")
search("")
local category=catalog.list.rows[1]
assert(category.entry.category)
local key=category.entry.key
category:click()
assert(catalog.closed[key] and catalog.list.rows[1].collapsed)
catalog.list.rows[1]:click()
assert(not catalog.closed[key])
assert(mixed[oil.id].learned and mixed[native.recipeID].learned)
assert(mixed[native.recipeID].name==native.name and not mixed[fire.id].learned)
assert(not mixed[water.recipeID],"client-only quest recipes cannot re-enter the unlearned list")
assert(not mixed[7418] and not mixed[9900004],"do not mix foreign enchants into an active Alchemy list")
assert(mixed[frost.id].learned==false and not mixed[2963],"show only this profession")
local nativeSearch=search(native.name)
assert(nativeSearch[native.recipeID] and not nativeSearch[oil.id])
function page.RecipeList:SelectRecipe() error("never drive protected Blizzard selection code directly") end
local originalOpen=api.OpenRecipe
local opened
function api.OpenRecipe(id) opened=id end
local modified,favorite
function IsModifiedClick() return true end
function api.GetRecipeLink(id) return "spell:"..id end
function HandleModifiedItemClick(link) modified=link return true end
recipeRow(native.recipeID).action:click()
assert(modified=="spell:"..native.recipeID and not opened)
IsModifiedClick=nil
function api.IsRecipeFavorite() return false end
function api.SetRecipeFavorite(id,value) if value then favorite=id end end
MenuUtil={CreateContextMenu=function(owner,fn)
    fn(owner,{CreateButton=function(_,_,callback) callback() end})
end}
recipeRow(native.recipeID).action:click("RightButton")
assert(favorite==native.recipeID and not opened)
selectRow(native.recipeID)
assert(opened==native.recipeID and catalog.cover:IsVisible(),"wait for the client to confirm the schematic")
form:Init(api.GetRecipeInfo(opened))
assert(not catalog.cover:IsVisible() and form:GetRecipeInfo()==native,"learned selections use the real form")
form:Hide()
assert(catalog.cover:IsVisible())
form:Show()
assert(not catalog.cover:IsVisible())
form:Init(api.GetRecipeInfo(oil.id))
assert(catalog.cover:IsVisible(),"cover a different active recipe")
selectRow(native.recipeID)
assert(catalog.detail:IsVisible() and not pcall(find,"Track in plan","Button"))
advance(4.1)
assert(catalog.cover:IsVisible() and catalog.detail.title:GetText()==native.name and catalog.detail.native:IsVisible())
local openID
api.OpenRecipe=function(id) openID=id end
W.openRecipe({id=native.recipeID,job="Alchemy",name=native.name})
assert(openID==native.recipeID and catalog.cover:IsVisible() and not W.frame)
form:Init(api.GetRecipeInfo(openID))
send("OPEN_RECIPE_RESPONSE",openID)
advance(.3)
assert(catalog:IsVisible() and not catalog.cover:IsVisible(),"opening a recipe must preserve the list")
form:Init(api.GetRecipeInfo(oil.id))
api.OpenRecipe=originalOpen
checkMode("All")
assert(searchBox:GetText()==native.name,"opening a learned recipe leaves the search intact")
choose("Unlearned")
assert(not next(entries()),"the active search still applies in Unlearned")
search("")
local missing=entries()
assert(not missing[water.recipeID],"hide client-only spells even when filtering by Unlearned")
assert(not missing[oil.id] and not missing[native.recipeID] and missing[fire.id] and missing[frost.id])
local result=search(frost.name:lower())
assert(result[frost.id] and not result[fire.id],"find a catalog-only recipe by name")
function IsModifiedClick() return true end
function api.GetRecipeLink() error("absent from live list") end
C_Spell={GetSpellLink=function(id) return "fallback:"..id end}
selectRow(frost.id)
assert(modified=="fallback:"..frost.id)
IsModifiedClick=nil
local locked=catalog.list.rows[2].LockedIcon
locked:GetScript("OnMouseDown")(locked,"LeftButton")
search(fire.name)
assert(catalog.list.rows[2].LockedIcon==locked,"reuse locked row")
catalog.selected=nil
locked:click()
assert(not catalog.selected,"release on a recycled lock must not select another recipe")
locked:click()
assert(catalog.selected.id==fire.id)
result=search("Elemental Water")
assert(result[frost.id] and not result[fire.id] and not result[21913],"search Alchemy reagents")
selectRow(frost.id)
local track=find("Track in plan","Button")
local id=frost.mats[1][1]
local link
ChatFrameUtil={GetActiveWindow=function() return true end,InsertLink=function(text) link=text end}
function C_Item.GetItemInfo(item) return W.itemName(item),"item:"..item end
function IsShiftKeyDown() return true end
local icon=catalog.detail.ingredients[1].iconButton
icon:GetScript("OnMouseDown")(icon,"LeftButton")
icon:click()
assert(link=="item:"..id and not next(W.db.plan),"link the displayed reagent without tracking it")
catalog.detail.iconButton:click()
assert(link=="item:"..frost.item,"link the unlearned recipe output")
function IsShiftKeyDown() return false end
bags[id]=15
send("BAG_UPDATE_DELAYED")
advance(.3)
assert(catalog.detail.ingredients[1].count:GetText():find("15"),"newly acquired material")
W.saveBrowseSnapshot({[frost.item]=99999999},1)
W.refresh()
assert(catalog.detail.ask:GetText():find("99999999c",1,true))
local frostRow=assert(recipeRow(frost.id))
assert(frostRow.sale:GetText()=="99999999c" and frostRow.sale:IsShown() and frostRow.LockedIcon:IsShown())
assert(frostRow.chance:GetText():find(tostring(frost.skill),1,true),"show red skill needed")
assert(catalog.cover:IsVisible() and catalog.detail:IsVisible(),"cover Create for a missing recipe")
track:GetScript("OnMouseDown")(track,"LeftButton")
search(fire.name)
selectRow(fire.id)
track:click()
assert(not next(W.db.plan),"selection changed between press and release")
search(frost.name)
selectRow(frost.id)
track:click()
assert(W.db.plan[frost.id]==1 and not W.db.plan[oil.id] and not W.learned(frost))
assert(track:GetText()=="Remove from plan" and W.db.tracker.enabled)
choose("Learned")
assert(catalog:IsVisible() and not next(entries()) and not track:IsVisible())
assert(catalog.cover:IsVisible() and form:GetRecipeInfo().recipeID==oil.id)
assert(searchBox:GetText()==frost.name,"Learned retains the native search")
choose("All")
assert(catalog:IsVisible() and entries()[frost.id] and not entries()[oil.id])
dropdown.ResetButton:click()
assert(resets==1 and catalog:IsVisible(),"preserve Blizzard's Reset and return to All")
checkMode("All")
assert(searchBox:GetText()==frost.name,"resetting the recipe mode must not edit the search")
choose("All")
box:Hide()
assert(not catalog:IsVisible() and not next(menu(dropdown)) and not track:IsVisible())
box:Show()
assert(catalog:IsVisible(),"reopen on All")
checkMode("All")
-- An externally linked list can reuse the learned frame in place.
api.IsTradeSkillLinked=function() return true end
Professions.InLocalCraftingMode=function() return false end
send("TRADE_SKILL_DATA_SOURCE_CHANGED")
advance(.4)
assert(not track:IsVisible() and not next(menu(dropdown)))
api.IsTradeSkillLinked=function() return false end
Professions.InLocalCraftingMode=function() return true end
send("TRADE_SKILL_DATA_SOURCE_CHANGED")
advance(.4)
choose("All")
InputUtil={IsGamepadUIEnabled=function() return true end}
send("INPUT_DEVICE_INTERFACE_TRANSITION")
assert(not catalog:IsVisible() and not next(menu(dropdown)) and not track:IsVisible())
InputUtil=nil
send("INPUT_DEVICE_INTERFACE_TRANSITION")
choose("All")
local combat=true
InCombatLockdown=function() return combat end
send("PLAYER_REGEN_DISABLED")
assert(not catalog:IsVisible() and not next(menu(dropdown)) and not track:IsVisible())
combat=false
send("PLAYER_REGEN_ENABLED")
-- A profession change may return the new spell list under the old header.
local alchemyIDs,alchemyInfo=api.GetAllRecipeIDs,api.GetRecipeInfo
function api.GetAllRecipeIDs() return {7418} end
function api.GetRecipeInfo(id)
    if id==7418 then return {recipeID=id,name="Enchant Bracer - Inferior Stamina",learned=true,categoryID=2496} end
end
send("TRADE_SKILL_DATA_SOURCE_CHANGED")
advance(.4)
choose("All")
assert(not search("")[7418],"never inject an enchant into Alchemy during a profession change")
api.GetAllRecipeIDs,api.GetRecipeInfo=alchemyIDs,alchemyInfo
water.learned=true
advance(.6)
assert(entries()[native.recipeID],"a confirmed profession still includes new learned spells")
assert(entries()[water.recipeID].learned and not W.byID[water.recipeID],"let a learned quest craft open in WoW")
search(frost.name)
-- Read each supported profession with only one learned recipe in the API.
-- Every bundled recipe must be reachable, independent of Workshop filters.
W.db.filter="Profitable"
local lines={Alchemy=171,Blacksmithing=164,Cooking=185,Enchanting=333,Engineering=202,
    ["First Aid"]=129,Leatherworking=165,Mining=186,Tailoring=197}
local planned=0
local previous=assert(menu(dropdown).Unlearned)
for i,job in ipairs({"Blacksmithing","Alchemy","Cooking","Enchanting","Engineering",
    "First Aid","Leatherworking","Mining","Tailoring"}) do
    local line=assert(lines[job])
    local pool=W.byJob[job]
    local first=pool[1]
    function GetProfessionInfo() return job,0,150,300,0,0,line end
    function api.GetBaseProfessionInfo() return {professionID=line} end
    function api.GetAllRecipeIDs() return {first.id} end
    function api.GetRecipeInfo(spell)
        if spell==first.id then return {recipeID=spell,name=first.name,learned=true} end
    end
    send("TRADE_SKILL_DATA_SOURCE_CHANGED")
    assert(not track:IsVisible(),"never track the last profession during a source change")
    advance(.4)
    if i==1 then
        assert(searchBox:GetText()==frost.name,"a profession switch must not clear Blizzard's search")
        previous.click()
        checkMode("All")
        assert(catalog:IsVisible(),"ignore a choice held over from a different profession")
        searchBox:SetText("")
    end
    W.db.job="Blacksmithing"
    choose("All")
    local full=entries()
    choose("Unlearned")
    local rest=entries()
    for _,recipe in ipairs(pool) do
        assert(full[recipe.id] and full[recipe.id].recipe==recipe)
        assert((rest[recipe.id]==nil)==(W.db.known[recipe.id]==true),"learned filter for "..recipe.name)
        planned=planned+1
    end
    choose("Learned")
    assert(W.db.job=="Blacksmithing" and W.db.filter=="Profitable")
end
assert(planned==#W.recipes)
-- Switching professions must not expose the underlying selection or send
-- reference-only enchants to the plan, even before an item recipe is known.
choose("All")
function GetProfessionInfo() return "Enchanting",0,5,75,0,0,333 end
function api.GetBaseProfessionInfo() return {professionID=333} end
local learnedEnchant=false
function api.GetAllRecipeIDs() return {7418,9900002,9900004} end
function api.GetRecipeInfo(id)
    if id==7418 then return {recipeID=id,learned=learnedEnchant,name="Enchant Bracer - Inferior Stamina"} end
    if id==9900002 then return {recipeID=id,learned=true,name="Excluded",categoryID=2593} end
    if id==9900004 then return {recipeID=id,learned=true,name="New Enchant",categoryID=2496} end
end
form:Init(nil)
send("TRADE_SKILL_DATA_SOURCE_CHANGED")
assert(not catalog:IsVisible())
advance(.4)
choose("All")
assert(not entries()[9900002] and not entries()[oil.id] and entries()[7418])
assert(entries()[9900004].learned,"new enchanters may have no item recipes at all")
local extra,slots={},0
for _,r in ipairs(W.catalogExtras.Enchanting) do
    assert(not W.byID[r.id] and not extra[r.id] and not r.item and W.recipeCategory(r).id==r.categoryID)
    assert(W.skillBands[r.id],r.name)
    extra[r.id]=true
    for _,m in ipairs(r.mats) do
        assert(m[2]>0 and not W.itemName(m[1]):match("^Item %d+$"))
        slots=slots+1
    end
end
assert(#W.catalogExtras.Enchanting==170 and slots==394)
-- A native slot filter may only return learned recipes. Keep matching
-- catalog enchants even though they have no item output to inspect.
WRISTSLOT,INVTYPE_CHEST="Wrist","Chest"
INVTYPE_SHIELD,INVTYPE_HOLDABLE,SHIELDSLOT="Off Hand","Off Hand","Shield"
local slotNames={"Wrist","Chest","Shield","Off Hand"}
function C_Item.GetItemInfoInstant(item) return item,nil,nil,"" end
local selectedSlot=1
function api.AreAnyInventorySlotsFiltered() return true end
function api.GetFilteredRecipeIDs() return {} end
function api.GetAllFilterableInventorySlotsCount() return #slotNames end
function api.IsInventorySlotFiltered(index) return index~=selectedSlot end
function api.GetFilterableInventorySlotName(index) return slotNames[index] end
choose("Unlearned")
assert(entries()[7418] and not entries()[7420],"show only matching bracer enchants")
for index,category in ipairs({2496,2495,2503,2504}) do
    selectedSlot=index
    choose("Unlearned")
    local matching=entries()
    for _,r in ipairs(W.catalogExtras.Enchanting) do
        assert((matching[r.id]~=nil)==(r.categoryID==category),"wrong equipment slot for "..r.name)
    end
end
api.AreAnyInventorySlotsFiltered=nil
choose("All")
search("Enchant Bracer - Inferior Stamina")
selectRow(7418)
assert(recipeRow(7418).chance:GetText():find("100%",1,true) and not recipeRow(7418).sale:IsShown())
assert(not track:IsVisible() and catalog.detail:IsVisible() and catalog.detail.ingredients[1].iconButton.searchID==247786)
learnedEnchant=true
send("TRADE_SKILL_LIST_UPDATE")
advance(.6)
assert(entries()[7418].learned and catalog.detail:IsVisible() and not track:IsVisible())
function api.AreAnyInventorySlotsFiltered() return true end
function api.GetFilteredRecipeIDs() return {7418} end
function api.GetAllFilterableInventorySlotsCount() return 0 end
choose("Learned")
assert(entries()[7418],"keep a direct enchant returned by Blizzard's slot filter")
api.AreAnyInventorySlotsFiltered=nil
choose("Unlearned")
assert(catalog:IsVisible() and not entries()[7418] and not track:IsVisible())
SlashCmdList.CRAFTINGWORKSHOP("rows off")
assert(not catalog:IsVisible() and not next(menu(dropdown)) and box:IsVisible())
SlashCmdList.CRAFTINGWORKSHOP("rows on")
assert(catalog:IsVisible())
checkMode("All")
ForeverRecipes={}
send("ADDON_LOADED","ForeverRecipes")
assert(box:IsVisible() and not catalog:IsVisible() and not next(menu(dropdown)) and not track:IsVisible())
assert(W.db.plan[frost.id]==1 and #writes==0,"unexpected client calls: "..table.concat(writes,", "))
print("Passed native recipe catalog, search, tracking and cleanup checks.")
