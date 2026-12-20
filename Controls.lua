local _, W = ...
local UI = {}
W.ui = UI

function UI.place(widget, x, y, width, height)
    widget:SetPoint("TOPLEFT", widget:GetParent(), "TOPLEFT", x, -y)
    widget:SetSize(width, height)
    return widget
end

function UI.box(parent, x, y, width, height)
    return UI.place(CreateFrame("Frame", nil, parent, "InsetFrameTemplate"), x, y, width, height)
end

function UI.label(parent, x, y, width, height, font, value, align)
    local label = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    UI.place(label, x, y, width, height)
    label:SetJustifyH(align or "LEFT")
    label:SetJustifyV("MIDDLE")
    label:SetWordWrap(false)
    label:SetText(value or "")
    return label
end

-- A redraw can reuse a pressed button before WoW delivers its click.
-- Compare stable values, since even unchanged rows may be rebuilt.
function UI.guardClick(button, target, forwarder)
    local pressed
    local function press(_, mouse)
        if mouse=="LeftButton" then pressed={target()} end
    end
    -- Validate the icon before it can handle a modified click itself.
    -- A forwarded click consumes the same press only once.
    local function guard(frame)
        local click=frame:GetScript("OnClick")
        frame:HookScript("OnMouseDown",press)
        frame:SetScript("OnClick", function(...)
            local before=pressed
            pressed=nil
            if before then
                local now={target()}
                if not before[1] or #before~=#now then return end
                for i=1,#before do
                    if before[i]~=now[i] then return end
                end
            end
            return click(...)
        end)
    end
    guard(button)
    if forwarder then guard(forwarder) end
    return press
end

-- Compare the action, not a temporary table built for this repaint. A
-- material can lead to a recipe, a previous step, or a particular map pin.
local function rowTarget(entry)
    if type(entry)~="table" then return entry end
    if entry.category then return "category",entry.key,entry.collapsed end
    if entry.map then
        return "map",entry.item or 0,entry.map,entry.kind or "",entry.title or "",table.concat(entry.points or {},",")
    end
    if entry.offer and entry.offer.sale then return "sale",entry.recipe.id,entry.offer.sale[1].item end
    if entry.recipe then return "recipe",entry.recipe.id,entry.index or 0,entry.final or false end
    if entry.material then return "material",entry.material.item end
    if entry.craft then return "craft",entry.craft.id end
    if entry.producer then return "step",entry.producer.recipe.id,entry.producer.index end
    return entry.id or entry.item or entry[1] or entry
end

function UI.guardRow(row)
    local function target() return rowTarget(row.entry) end
    if not row:GetScript("OnClick") then
        if row.iconButton then return UI.guardClick(row.iconButton,target) end
        return
    end
    return UI.guardClick(row,target,row.iconButton or row.infoButton)
end

function UI.button(parent, x, y, width, title, action, target)
    local button = UI.place(CreateFrame("Button", nil, parent, "UIPanelButtonTemplate"), x, y, width, 24)
    button:SetText(title)
    button:SetScript("OnClick", action)
    if target then UI.guardClick(button, target) end
    return button
end

-- Use the client's normal, pressed and disabled textures. Arrow glyphs
-- render as missing characters in some of the game's button fonts.
function UI.pageButton(parent,x,y,direction,action)
    local template="UIPanelScroll"..direction.."ButtonTemplate"
    local button=UI.place(CreateFrame("Button",nil,parent,template),x,y,24,24)
    button:SetScript("OnClick",action)
    return button
end

function UI.background(parent, r,g,b,a)
    local texture = parent:CreateTexture(nil, "BACKGROUND", nil, 1)
    texture:SetAllPoints()
    texture:SetColorTexture(r,g,b,a)
    return texture
end

function UI.hit(parent, x, y, width, height, callback)
    local button = UI.place(CreateFrame("Button", nil, parent), x,y,width,height)
    button:RegisterForClicks("LeftButtonUp")
    button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    button:SetScript("OnClick", callback)
    return button
end

function UI.icon(parent, x, y, size)
    local icon = UI.place(parent:CreateTexture(nil, "ARTWORK"), x, y, size, size)
    icon:SetTexCoord(0.06,0.94,0.06,0.94)
    parent.iconX, parent.iconY, parent.iconSize = x, y, size
    return icon
end

-- A stationary pointer gets no new OnEnter when a row is repainted.
-- Respect tooltips claimed by another frame, including tracker anchors.
local hovered
local function ownsTip(button)
    return hovered==button and GameTooltip:IsOwned(button.tipAnchor or button)
end

local function leaveTip(button)
    if ownsTip(button) then GameTooltip:Hide() end
    if hovered==button then hovered=nil end
end

local function showTip(button)
    hovered=button
    GameTooltip:SetOwner(button.tipAnchor or button,"ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    button.workshopTip(button)
    GameTooltip:Show()
    UI.historyTip(button)
end

local function refreshTip(parent)
    if not hovered or hovered:GetParent()~=parent then return end
    if not hovered:IsVisible() then leaveTip(hovered)
    elseif ownsTip(hovered) and GameTooltip:IsShown() then showTip(hovered) end
end

local questionMark = 134400
local pendingIcons, loadingItems = {}, {}
local function itemTexture(id)
    local file = C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
    if file and file~=0 and file~=questionMark then return file end
    if C_Item.GetItemInfoInstant then
        local itemID,_,_,_,instant = C_Item.GetItemInfoInstant(id)
        if itemID==id and instant and instant~=0 and instant~=questionMark then return instant end
    end
end

function UI.itemIcon(icon, id)
    local parent=icon:GetParent()
    if parent.iconButton then parent.iconButton.searchID=id end
    if hovered then refreshTip(parent) end
    local file = itemTexture(id)
    icon:SetTexture(file or questionMark)
    pendingIcons[icon]=nil
    if file or not Item or not Item.CreateFromItemID then return end
    if loadingItems[id] then pendingIcons[icon]=id return end
    local item = Item:CreateFromItemID(id)
    if item:IsItemEmpty() or item:IsItemDataCached() then return end
    -- One request serves the list and details, even if a row scrolls away
    -- and back. Repaint only textures still waiting for this item.
    pendingIcons[icon]=id
    loadingItems[id]=true
    item:ContinueOnItemLoad(function()
        loadingItems[id]=nil
        local texture=itemTexture(id) or questionMark
        for target,waiting in pairs(pendingIcons) do
            if waiting==id then
                pendingIcons[target]=nil
                target:SetTexture(texture)
                if hovered then refreshTip(target:GetParent()) end
            end
        end
    end)
end

function UI.tip(button, show)
    button.workshopTip=show
    button:SetScript("OnEnter",showTip)
    button:SetScript("OnLeave",leaveTip)
    button:HookScript("OnHide",leaveTip)
end

-- Chat takes precedence over auction search. Only insert a link provided
-- by WoW. A delayed insertion could end up in an entirely different draft.
local function shiftItem(id,mouse)
    if not id or mouse~="LeftButton" or not IsShiftKeyDown() then return end
    if ChatFrameUtil and ChatFrameUtil.GetActiveWindow and ChatFrameUtil.GetActiveWindow() then
        if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
            W.note("Chat links are temporarily unavailable.")
            return true
        end
        local _,link=C_Item.GetItemInfo(id)
        if link then
            ChatFrameUtil.InsertLink(link)
        else
            if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
            W.note("Loading item details. Shift-click again to link this item.")
        end
        return true
    end
    local ah=AuctionHouseFrame
    if not ah or not ah:IsVisible() then return end
    if W.busy() then
        W.note("Wait for the auction scan to finish before searching.")
    elseif InCombatLockdown() then
        W.note("Search the Auction House after combat.")
    else
        local name=(C_Item.GetItemInfo and C_Item.GetItemInfo(id)) or W.names[id]
        local ok,accepted=pcall(ah.SetSearchText,ah,name)
        if not ok or accepted==false then W.note("Open the Buy tab to search the Auction House.") end
    end
    return true
end

-- Keep the row clickable without showing a tooltip over its text. Resolve
-- the current action at click time, including for rows reused after scrolling.
function UI.tipTarget(row, x, y, size, show)
    local target = UI.hit(row, x, y, size, size, function(self, mouseButton)
        leaveTip(self)
        if shiftItem(self.searchID,mouseButton) then return end
        local action = row:GetScript("OnClick")
        if action then action(row, mouseButton) end
    end)
    UI.tip(target, function() show(row) end)
    return target
end

function UI.iconTip(row, show)
    row.iconButton = UI.tipTarget(row, row.iconX, row.iconY, row.iconSize, show)
    return row.iconButton
end

-- Detail headers have an item icon but no row action to forward.
function UI.iconHover(parent, show)
    local hover=UI.hit(parent,parent.iconX,parent.iconY,parent.iconSize,parent.iconSize,function(self,mouse)
        leaveTip(self)
        shiftItem(self.searchID,mouse)
    end)
    parent.iconButton=hover
    UI.guardClick(hover,function() return hover.searchID end)
    UI.tip(hover, show)
    return hover
end

function UI.itemTip(id)
    GameTooltip:SetItemByID(id)
    if not GameTooltip:GetItem() then GameTooltip:SetText(W.itemName(id)) end
end

function UI.pair(name, value)
    GameTooltip:AddDoubleLine(name, value, 1,0.82,0, 1,1,1)
end

function UI.line(text)
    GameTooltip:AddLine(text, 0.94,0.94,0.94,true)
end

local function secret(value)
    return issecretvalue and issecretvalue(value)
end

local function otherAuctionPrice(text,i)
    if text=="Auction x1 (scan)" then return true end
    if not text:match("^Auction") then return false end
    -- Auctionator can wrap the stack count in a named or numeric color.
    local plain=text:gsub("|cn[%w_]+:",""):gsub("|c%x+",""):gsub("|r","")
    if plain~="Auction" and not plain:match("^Auction x%d+$") then return false end
    local right=_G["GameTooltipTextRight"..i]
    local value=right and right:GetText()
    return not secret(value) and value and value~="" and not value:find("Unknown",1,true)
end

-- Only defer to actual auction rows. ForeverRecipes may show craft costs
-- without a scan, and Auctionator may show an "Unknown" placeholder.
local function alreadyPriced(tip,label)
    local count=tip:NumLines()
    if secret(count) then return true end
    for i=count,1,-1 do
        local left=_G["GameTooltipTextLeft"..i]
        local text=left and left:GetText()
        if not secret(text) and text then
            if text==label or (not W.db.neutral and otherAuctionPrice(text,i)) then return true end
        end
    end
end

-- Add to the existing bag tooltip in place. Links, bank slots, comparison
-- frames and Workshop's own item icons must keep their original contents.
local function bagPrices(tip,data)
    if tip~=GameTooltip or not W.db or W.db.bagPrices==false or tip:IsForbidden() then return end
    local info=tip.processingInfo or tip.info
    if not info or info.getterName~="GetBagItem" or info.excludeLines or not info.getterArgs then return end
    if secret(data) then return end
    local shown=data and data.id
    if secret(shown) or (shown and not W.byReagent[shown]) or secret(tip:GetWidth()) then return end
    local bag,slot=info.getterArgs[1],info.getterArgs[2]
    if secret(bag) or secret(slot) or type(bag)~="number" or type(slot)~="number"
        or bag<0 or bag>(NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) or slot<1 then return end
    local item=C_Container.GetContainerItemInfo(bag,slot)
    if secret(item) or not item then return end
    local id,count=item.itemID,item.stackCount
    if secret(id) or secret(count) or not W.byReagent[id] or type(count)~="number" or count<1 then return end
    if shown and shown~=id then return end
    local price,source=W.price(id)
    if not price then return end
    local label=W.db.neutral and "Blackwater AH each" or "AH each"
    if source~="AH scan" then label=label.." · "..source end
    local age=W.quoteAge(id,source)
    if age then label=label.." · "..age end
    if alreadyPriced(tip,label) then return end
    UI.pair(label,W.money(price))
    if count>1 then UI.pair("AH stack ("..count..")",W.money(price*count)) end
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType
    and Enum.TooltipDataType.Item and C_Container and C_Container.GetContainerItemInfo then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item,bagPrices)
end

-- Fit the actual coin textures, prefixes and sign in the current UI font.
-- Reset a recycled cell before measuring its next price at normal size.
function UI.priceText(label,text)
    if label.priceScaled then
        label:SetTextScale(1)
        label.priceScaled=nil
    end
    label:SetText(text)
    if not text or text=="" then return end
    local needed=label:GetUnboundedStringWidth()
    local width=label:GetWidth()
    if width>1 and needed>width then
        label:SetTextScale((width-1)/needed)
        label.priceScaled=true
    end
end

function UI.priceColor(value)
    if value == nil then return "|cffaaaaaa—|r" end
    local color = value >= 0 and "|cff60e684" or "|cffff7373"
    return color .. W.money(value, true) .. "|r"
end

function UI.dropdown(parent, x, y, width, key, entries, onChange, settings)
    settings=settings or W.db
    local dropdown = UI.place(CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate"),
                              x, y, width, 25)
    dropdown:SetupMenu(function(_, menu)
        for _, choice in ipairs(entries) do
            menu:CreateRadio(choice,
                function(value) return settings[key] == value end,
                function(value)
                    settings[key] = value
                    onChange()
                end, choice)
        end
    end)
    return dropdown
end

-- Keep partial wheel movements separate from the integer row index.
-- A direction change or a page button starts a new scroll.
function UI.moveList(pane,delta,maximum,page)
    local remainder=pane.wheelRemainder or 0
    if delta*remainder<0 or page then remainder=0 end
    local whole,fraction=math.modf(delta+remainder)
    -- Ten tenths can add up to just under a full tick.
    if math.abs(fraction)>1-1e-7 then
        whole=whole+(fraction>0 and 1 or -1)
        fraction=0
    end
    local offset=math.max(0,math.min(maximum,pane.offset+whole))
    if (offset==0 and fraction<0) or (offset>=maximum and fraction>0) then fraction=0 end
    pane.wheelRemainder=fraction
    if pane.offset==offset then return false end
    pane.offset=offset
    return true
end

-- A native Slider between our two page buttons. Use a row index as the
-- value so dragging, track clicks and wheel input share one scroll offset.
local function addSlider(pane,width,height,count)
    local slider=UI.place(CreateFrame("Slider",nil,pane),width-22,24,20,height-48)
    pane.slider=slider
    slider:SetOrientation("VERTICAL")
    slider:SetValueStep(1)
    slider:SetObeyStepOnDrag(true)
    slider:SetStepsPerPage(count)
    slider:EnableMouse(true)
    UI.background(slider,.04,.035,.03,.6)
    slider:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
    local thumb=slider:GetThumbTexture()
    thumb:SetSize(18,24)
    thumb:SetTexCoord(.20,.80,.125,.875)
    slider:Hide()
    local syncing,limit=false,nil
    function pane:syncSlider(maximum)
        -- Setting the bounds can fire OnValueChanged during a filter
        -- change. Never re-enter draw from a programmatic adjustment.
        syncing=true
        if limit~=maximum then
            limit=maximum
            slider:SetMinMaxValues(0,math.max(1,maximum))
            slider:SetShown(maximum>0)
        end
        if slider:GetValue()~=self.offset then slider:SetValue(self.offset) end
        syncing=false
    end
    slider:SetScript("OnValueChanged",function(_,value)
        if not syncing and limit and limit>0 then
            pane:scroll(math.floor(value+0.5)-pane.offset,true)
        end
    end)
end

-- Reusable rows for recipes, the shopping list and sources.
function UI.list(parent, x, y, width, count, rowHeight, make, paint)
    local pane = UI.place(CreateFrame("Frame", nil, parent), x, y, width, count*rowHeight)
    pane.pageSize=count
    pane.offset, pane.data, pane.rows = 0, {}, {}
    pane.empty = UI.label(pane, 6, 0, width-36, count*rowHeight, "GameFontDisable", "", "CENTER")
    pane.empty:SetWordWrap(true)
    for i=1,count do
        local row = UI.hit(pane, 0,(i-1)*rowHeight,width-26,rowHeight)
        row.stripe = UI.background(row, 0.8,0.8,0.8,0.04)
        row.stripe:SetShown(i%2 == 0)
        row.selection = UI.background(row, 1,0.64,0.10,0.23)
        row.selection:Hide()
        make(row)
        UI.guardRow(row)
        pane.rows[i] = row
    end
    -- Reuse the same buttons when a filter needs two lines per item.
    function pane:setPageSize(size)
        if size==self.pageSize then return end
        self.pageSize=size
        local height=math.floor(count*rowHeight/size)
        for i=1,size do UI.place(self.rows[i],0,(i-1)*height,width-26,height) end
        if self.slider then self.slider:SetStepsPerPage(size) end
    end
    function pane:draw()
        local maximum = math.max(0, #self.data - self.pageSize)
        self.offset = math.min(maximum, math.max(0, self.offset))
        for i, row in ipairs(self.rows) do
            local entry = i<=self.pageSize and self.data[self.offset+i] or nil
            row.entry = entry
            row:SetShown(entry ~= nil)
            if entry then paint(row,entry) end
            if row.infoButton or not entry then refreshTip(row) end
        end
        self.up:SetShown(maximum>0)
        self.down:SetShown(maximum>0)
        self.up:SetEnabled(self.offset>0)
        self.down:SetEnabled(self.offset<maximum)
        if self.syncSlider then self:syncSlider(maximum) end
        self.empty:SetShown(#self.data == 0)
    end
    function pane:set(data, message)
        self.wheelRemainder=0
        self.data = data
        self.empty:SetText(message or "")
        self:draw()
    end
    function pane:scroll(delta,page)
        if UI.moveList(self,delta,#self.data-self.pageSize,page) then self:draw() end
    end
    pane.up = UI.pageButton(pane,width-24,0,"Up",function() pane:scroll(-pane.pageSize,true) end)
    pane.down = UI.pageButton(pane,width-24,count*rowHeight-24,"Down",function() pane:scroll(pane.pageSize,true) end)
    if count*rowHeight>=96 then addSlider(pane,width,count*rowHeight,count) end
    pane:EnableMouseWheel(true)
    pane:SetScript("OnMouseWheel", function(self,delta) self:scroll(-delta) end)
    return pane
end
