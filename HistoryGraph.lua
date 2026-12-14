local _,W=...
local UI=W.ui
local WIDTH,HEIGHT=324,224
local LEFT,TOP,SPAN,RISE=15,35,294,62
local graph

local function texture(frame,layer,r,g,b,a)
    local region=frame:CreateTexture(nil,layer)
    region:SetColorTexture(r,g,b,a)
    return region
end

local function createGraph()
    local frame=CreateFrame("Frame",nil,GameTooltip)
    frame:SetSize(WIDTH,HEIGHT)
    frame:SetFrameStrata("TOOLTIP")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(false)
    frame:SetScript("OnUpdate",function(self)
        if not self.owner or not self.owner:IsVisible() or not GameTooltip:IsOwned(self.owner) then self:Hide() end
    end)
    frame:SetScript("OnHide",function(self)
        self.owner=nil
        self:Hide()
    end)
    UI.background(frame,.62,.48,.24,.95)
    frame.inset=texture(frame,"BORDER",.035,.055,.08,.99)
    frame.inset:SetPoint("TOPLEFT",frame,"TOPLEFT",1,-1)
    UI.label(frame,12,6,116,18,"GameFontNormal","Auction history")
    frame.title=UI.label(frame,128,6,184,18,"GameFontHighlightSmall","","RIGHT")
    frame.chart={UI.place(texture(frame,"BORDER",.08,.115,.15,1),10,29,304,74)}
    for i=1,3 do
        local grid=frame.chart
        grid[#grid+1]=UI.place(texture(frame,"ARTWORK",.4,.55,.61,.24),10+76*i,29,1,74)
        grid[#grid+1]=UI.place(texture(frame,"ARTWORK",.4,.55,.61,.24),10,29+18*i,304,1)
    end
    frame.guide=texture(frame,"ARTWORK",1,.78,.36,.6)
    frame.guide:SetSize(SPAN,1)
    frame.lines,frame.dots={},{}
    frame.rows={}
    for i,name in ipairs({"Latest","Previous","Median","Low","High"}) do
        local y=108+20*(i-1)+(i>=3 and 5 or 0)+(i>=4 and 5 or 0)
        local row=UI.place(CreateFrame("Frame",nil,frame),12,y,300,18)
        UI.label(row,0,0,59,18,"GameFontNormalSmall",name)
        row.detail=UI.label(row,60,0,140,18,"GameFontHighlightSmall")
        row.value=UI.label(row,201,0,99,18,"GameFontHighlight","","RIGHT")
        frame.rows[i]=row
    end
    frame.hint=UI.label(frame,12,50,300,18,"GameFontNormalSmall","Scan again to see a trend.")
    return frame
end

local function line(i,x1,y1,x2,y2)
    if not graph.CreateLine then return end
    local region=graph.lines[i]
    if not region then
        region=graph:CreateLine(nil,"ARTWORK",nil,2)
        region:SetThickness(1.7)
        region:SetColorTexture(.30,.86,.79,1)
        graph.lines[i]=region
    end
    region:SetStartPoint("TOPLEFT",graph,LEFT+x1,-TOP-y1)
    region:SetEndPoint("TOPLEFT",graph,LEFT+x2,-TOP-y2)
    region:Show()
end

local function dot(i,x,y,latest)
    local marker=graph.dots[i]
    if not marker then
        marker=graph:CreateTexture(nil,"OVERLAY")
        graph.dots[i]=marker
    end
    marker:ClearAllPoints()
    marker:SetPoint("CENTER",graph,"TOPLEFT",LEFT+x,-TOP-y)
    if latest then
        marker:SetColorTexture(1,.76,.23,1)
        marker:SetSize(6,6)
    else
        marker:SetColorTexture(.60,.98,.9,1)
        marker:SetSize(3,3)
    end
    marker:Show()
end

-- Collapse only the drawing within a pixel. Preserve both extremes and
-- the endpoints so dense periods can still show a short price spike.
local function plot(series)
    local points=series.points
    local start=points[1].stamp
    local span=points[#points].stamp-start
    local high=series.high.price
    local range=high-series.low.price
    local function offset(price)
        return range==0 and RISE/2 or RISE*(high-price)/range
    end
    graph.guide:ClearAllPoints()
    graph.guide:SetPoint("TOPLEFT",graph,"TOPLEFT",LEFT,-TOP-offset(series.median))
    local lines,dots=0,0
    local prevX,prevY,trim
    local function column(index)
        local t=span>0 and (points[index].stamp-start)/span or (index-1)/(#points-1)
        return math.floor(SPAN*t+.5)
    end
    local i=1
    while i<=#points do
        local x=column(i)
        local lowY,highY,lastY,gap,split
        repeat
            local p=points[i].price
            if p then
                local y=offset(p)
                if prevX then
                    -- A delisting and return can land on the same pixel.
                    -- Leave a notch even when the returning ask is identical.
                    if x-prevX>trim then
                        local startY=prevY+(y-prevY)*trim/(x-prevX)
                        lines=lines+1
                        line(lines,prevX+trim,startY,x,y)
                    end
                    prevX=nil
                end
                lowY,highY=math.min(lowY or y,y),math.max(highY or y,y)
                lastY=y
            else
                if lastY then split=true end
                prevX,lastY,gap=nil,nil,true
            end
            i=i+1
        until i>#points or column(i)~=x
        if lowY then
            if highY>lowY and not gap then
                lines=lines+1
                line(lines,x,lowY,x,highY)
            end
            dots=dots+1
            dot(dots,x,lastY or lowY,i>#points and lastY~=nil)
        end
        if lastY then prevX,prevY,trim=x,lastY,split and 5 or 0 end
    end
    for j=lines+1,#graph.lines do graph.lines[j]:Hide() end
    for j=dots+1,#graph.dots do graph.dots[j]:Hide() end
end

local function setRow(index,point)
    local row=graph.rows[index]
    UI.priceText(row.detail,point.when)
    UI.priceText(row.value,point.price and W.money(point.price) or "No listing")
end

local function render(series)
    local points=series.points
    local latest=points[#points]
    local count=series.count..(series.count==1 and " price" or " prices")
    UI.priceText(graph.title,W.marketKey().."  ·  14 days  ·  "..count)
    setRow(1,latest)
    local single=#points==1
    local height=single and 77 or HEIGHT
    graph:SetSize(WIDTH,height)
    graph.inset:SetSize(WIDTH-2,height-2)
    for _,region in ipairs(graph.chart) do region:SetShown(not single) end
    graph.guide:SetShown(not single)
    graph.hint:SetShown(single)
    for i=2,5 do graph.rows[i]:SetShown(not single) end
    local first=graph.rows[1]
    first:ClearAllPoints()
    first:SetPoint("TOPLEFT",graph,"TOPLEFT",12,single and -29 or -108)
    if single then
        for _,pool in ipairs({graph.lines,graph.dots}) do
            for _,region in ipairs(pool) do region:Hide() end
        end
        return
    end
    local diff=""
    if latest.price and series.count>=3 then
        local pct=(latest.price/series.median-1)*100
        if math.abs(pct)<.5 then diff="Near median"
        else diff=("%.0f%% %s median"):format(math.abs(pct),pct<0 and "below" or "above") end
    end
    setRow(2,points[#points-1])
    setRow(3,{when=diff,price=series.median})
    setRow(4,series.low)
    setRow(5,series.high)
    plot(series)
end

local function anchor()
    graph:ClearAllPoints()
    local left=GameTooltip:GetLeft()
    if not left then
        graph:SetPoint("TOPLEFT",GameTooltip,"BOTTOMLEFT",0,-4)
        return
    end
    local scale=UIParent:GetEffectiveScale()/graph:GetEffectiveScale()
    local room=graph:GetHeight()+4
    if GameTooltip:GetBottom()>=room then
        graph:SetPoint("TOPLEFT",GameTooltip,"BOTTOMLEFT",0,-4)
    elseif UIParent:GetHeight()*scale-GameTooltip:GetTop()>=room then
        graph:SetPoint("BOTTOMLEFT",GameTooltip,"TOPLEFT",0,4)
    elseif UIParent:GetWidth()*scale-GameTooltip:GetRight()>=left then
        graph:SetPoint("TOPLEFT",GameTooltip,"TOPRIGHT",4,0)
    else
        graph:SetPoint("TOPRIGHT",GameTooltip,"TOPLEFT",-4,0)
    end
end

function UI.historyTip(button)
    local parent=button.searchID and button:GetParent()
    while parent and parent~=W.frame do parent=parent:GetParent() end
    local series=parent and W.itemHistory(button.searchID)
    if not series then
        if graph then graph:Hide() end
        return
    end
    if not graph then graph=createGraph() end
    graph.owner=button
    if graph.series~=series then
        render(series)
        graph.series=series
    end
    anchor()
    graph:Show()
end
