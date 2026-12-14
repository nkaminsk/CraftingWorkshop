-- Minimal WoW host for running the packaged addon through its normal event handlers.
local methods = {}
local widgets = {}
local function noop() end
local function yes() return true end
local function no() return false end
local function widget(kind, name, parent, template)
    local obj = setmetatable({kind=kind,name=name,parent=parent,template=template,shown=true,
        scripts={}, events={},text="",enabled=true,children={}}, {__index=methods})
    widgets[#widgets+1]=obj
    if name then _G[name] = obj end
    if parent then table.insert(parent.children,obj) end
    if template=="PanelTabButtonTemplate" then
        parent.Tabs=parent.Tabs or {}
        table.insert(parent.Tabs,obj)
    end
    return obj
end
for method in ("SetAutoFocus ClearAllPoints SetMaxLetters SetFrameLevel EnableMouseWheel "..
    "SetJustifyH SetJustifyV SetWordWrap SetAllPoints SetColorTexture RegisterForClicks SetHighlightTexture "..
    "SetTexCoord SetTexture ClearLines AddDoubleLine AddLine SetItemByID SetScale SetFrameStrata "..
    "SetClampedToScreen SetMovable EnableMouse RegisterForDrag SetTitle SetPortraitToAsset ClearFocus "..
    "Raise SetFocus HighlightText StartMoving StopMovingOrSizing"):gmatch("%S+") do methods[method]=noop end
function methods:SetPoint(...) self.anchorArgs={...} end
function methods:GetFrameLevel() return 2 end
function methods:GetPoint() return "CENTER",UIParent,"CENTER",0,15 end
function methods:GetLeft() return nil end
function methods:SetScale(scale) self.scale=scale end
function methods:GetScale() return self.scale or 1 end
function methods:SetTextScale(scale) self.textScale=scale end
function methods:GetUnboundedStringWidth() return 0 end
function methods:SetOrientation(axis) self.orientation=axis end
function methods:SetValueStep(step) self.valueStep=step end
function methods:SetStepsPerPage(page) self.pageStep=page end
function methods:SetObeyStepOnDrag(enabled) self.snap=enabled end
function methods:SetThumbTexture(file) self.thumb=setmetatable({file=file},{__index=methods}) end
function methods:GetThumbTexture() return self.thumb end
function methods:GetValue() return self.value or 0 end
function methods:GetMinMaxValues() return self.low,self.high end
function methods:SetMinMaxValues(low,high)
    self.low,self.high=low,high
    self:SetValue(self:GetValue())
end
function methods:SetValue(value)
    if self.snap then value=math.floor(value/self.valueStep+.5)*self.valueStep end
    value=math.max(self.low,math.min(value,self.high))
    if self:GetValue()==value then return end
    self.value=value
    if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self,value) end
end
function methods:CreateTexture() return widget("texture",nil,self) end
function methods:CreateFontString() return widget("label",nil,self) end
function methods:GetParent() return self.parent end
function methods:GetItem() return "test","item:1" end
function methods:SetOwner(owner) self.owner=owner end
function methods:IsOwned(owner) return self.owner==owner end
function methods:SetID(id) self.id=id end
function methods:GetID() return self.id end
function methods:GetName() return self.name end
function methods:SetSize(w,h) self.width=w self.height=h end
function methods:GetWidth() return self.width end
function methods:GetHeight() return self.height end
function methods:SetText(text)
    self.text=tostring(text)
    if self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end
end
function methods:GetText() return self.text end
function methods:SetScript(key,fn) self.scripts[key]=fn end
function methods:GetScript(key) return self.scripts[key] end
function methods:HookScript(key,fn)
    local old=self.scripts[key]
    self:SetScript(key,function(...)
        if old then old(...) end
        fn(...)
    end)
end
function methods:SetEnabled(value) self.enabled=value end
function methods:RegisterEvent(event) self.events[event]=true end
function methods:IsShown() return self.shown end
function methods:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function methods:SetShown(value)
    if self.shown==value then return end
    self.shown=value
    local fn = self.scripts[value and "OnShow" or "OnHide"]
    if fn then fn(self) end
end
function methods:Hide() self:SetShown(false) end
function methods:Show() self:SetShown(true) end
function methods:SetupMenu(generator) self.gen=generator self:GenerateMenu() end
function methods:GenerateMenu()
    self.options={}
    local menu = {CreateRadio=function(_,label,check,set,data)
        self.options[label]=function() set(data) end
        if check(data) then self.text=label end
    end}
    self.gen(self,menu)
end
function methods:click(button)
    assert(self:IsVisible() and self.enabled,self.text.." hidden/disabled")
    self.scripts.OnClick(self,button or "LeftButton")
end
function find(text,kind)
    for _,o in ipairs(widgets) do
        if o.text==text and (not kind or kind==o.kind) and o:IsVisible() then return o end
    end
    error("No visible widget "..text)
end
-- A selected material can also appear in the heading and in another
-- material's location row. Select a list entry by ID instead of by text.
function materialButton(id)
    for _,obj in ipairs(widgets) do
        if obj.kind=="Button" and obj:IsVisible() and obj.entry and obj.price and
           (obj.entry.item==id or obj.entry[1]==id) then return obj end
    end
    error("No visible reagent "..id)
end
function send(event,...)
    for _,o in ipairs(widgets) do
        if o.events[event] then o.scripts.OnEvent(o,event,...) end
    end
end
local timers = {}
clock = 1780000000
function advance(t)
    clock=clock+t
    local again=true
    while again do
        again=false
        for i=#timers,1,-1 do
            if timers[i].at <= clock then
                local job=table.remove(timers,i)
                job.fn()
                again=true
            end
        end
    end
end
C_Timer={After=function(t,f) table.insert(timers,{at=clock+t,fn=f}) end}
function GetTime() return clock end
GetServerTime=GetTime
date=os.date
function UnitName() return "Alchemist" end
if not UnitFactionGroup then function UnitFactionGroup() return "Alliance" end end
function GetZoneText() return "Azshara" end
auctionRows, bags={},{}
function GetMerchantItemID(i) return 8925 end
function GetMerchantNumItems() return 1 end
C_MerchantFrame={GetItemInfo=function() return {price=2000,stackCount=5,numAvailable=-1,isPurchasable=true} end}
C_AuctionHouse={ReplicateItems=noop, IsThrottledMessageSystemReady=yes,
    GetNumReplicateItems=function() return #auctionRows end,
    GetReplicateItemInfo=function(index)
        local row=auctionRows[index+1]
        return nil,nil,row[2],1,nil,1,nil,0,0,row[3],0,nil,nil,nil,nil,0,row[1],true
    end}
C_Item={GetItemCount=function(id) return bags[id] or 0 end, GetItemIconByID=function() return 101 end}
C_CurrencyInfo={GetCoinTextureString=function(n) return tostring(n).."c" end}
mapID=1447
C_Map={GetBestMapForUnit=function() return mapID end,GetMapInfo=function() return {name="Azshara", mapType=3} end,
      GetPlayerMapPosition=function() return {GetXY=function() return 0.2,0.3 end} end,
      CanSetUserWaypointOnMap=yes, SetUserWaypoint=function(point) lastPin=point end}
UiMapPoint={CreateFromCoordinates=function(id,x,y) return {map=id,x=x,y=y} end}
C_SuperTrack={SetSuperTrackedUserWaypoint=noop}
C_TradeSkillUI={GetBaseProfessionInfo=function() return {professionName="Alchemy"} end,
    IsTradeSkillLinked=no,IsTradeSkillGuild=no,IsDataSourceChanging=no,IsNPCCrafting=no,
    GetAllRecipeIDs=function() return {17574,17575,7837} end,
    GetRecipeInfo=function(id) return {learned=id~=17575} end,
    OpenRecipe=function(id) opened=id end}
IsShiftKeyDown,IsInInstance,InCombatLockdown=no,no,no
function PanelTemplates_SetNumTabs(f,n) assert(#f.Tabs==n) end
function PanelTemplates_SetTab(f,n) f.selectedTab=n end
CreateFrame=widget
UIParent=widget("Frame")
UIParent:SetSize(1920,1080)
GameTooltip=widget("Frame")
MerchantFrame=widget("Frame")
ProfessionsFrame=widget("Frame")
AuctionHouseFrame=widget("Frame")
UISpecialFrames,SlashCmdList={},{}
local base = arg[1] or "build/CraftingWorkshop/"
local ns = {}
for line in io.lines(base.."CraftingWorkshop.toc") do
    if line:match("%.lua$") then
        local file = line:gsub("\\","/")
        local chunk = assert(loadfile(base..file))
        chunk("CraftingWorkshop",ns)
    end
end
send("ADDON_LOADED","CraftingWorkshop")
send("PLAYER_LOGIN")
function sampleSchematic(id,quantity)
    local recipe=ns.byID[id]
    local slots={}
    for i,mat in ipairs(recipe.mats) do
        slots[i]={required=true,quantityRequired=mat[2],reagentType=1,dataSlotType=1,
            reagents={{itemID=mat[1]}},variableQuantities={}}
    end
    quantity=quantity or recipe.yield
    return {recipeID=id,recipeType=1,outputItemID=recipe.item,quantityMin=quantity,quantityMax=quantity,
        reagentSlotSchematics=slots}
end
function C_TradeSkillUI.GetRecipeSchematic(id)
    return sampleSchematic(id)
end
-- Seed legacy per-item fixtures without adding any single-item read API
-- to the addon. All user-triggered reads are whole snapshots.
function ns.saveCheck(id,book,ask,owned)
    local m = ns.market
    m.checked[id],m.books[id],m.prices[id],m.owned[id]=clock,book,ask or book[1],owned
    ns.invalidate()
end
return ns
