local W=dofile("tests/client.lua")
local methods=getmetatable(UIParent).__index
function methods:CreateLine() return CreateFrame("Line",nil,self) end
function methods:SetStartPoint(anchor,parent,x,y) self.x1,self.y1=x,y end
function methods:SetEndPoint(anchor,parent,x,y) self.x2,self.y2=x,y end
function methods:SetThickness(t) self.thickness=t end
function methods:EnableMouse(value) self.mouse=value end
function methods:GetEffectiveScale() return 1 end
local bottom,top=400,800
function GameTooltip:GetLeft() return 200 end
function GameTooltip:GetRight() return 500 end
function GameTooltip:GetBottom() return bottom end
function GameTooltip:GetTop() return top end

local id=13463
local function scan(price,dt)
    advance(dt or 10)
    W.saveBrowseSnapshot({[id]=price,[13457]=80000},price and 2 or 1)
end
local function hover(button)
    button:GetScript("OnEnter")(button)
end
W.show(nil,"Greater Fire Protection Potion")
local button=materialButton(id).iconButton
hover(button)
assert(not pcall(find,"Auction history","label"))
scan(15000)
hover(button)
local graph=find("Auction history","label"):GetParent()
assert(graph:IsVisible() and graph.mouse==false)
local function checkBounds()
    for _,region in ipairs(graph.children) do
        if region:IsVisible() and region.kind=="texture" and region.height then
            assert(region.height<=graph:GetHeight(),"background extends past compact popup")
        end
    end
end
checkBounds()
local function lines()
    local result={}
    for _,child in ipairs(graph.children) do
        if child.kind=="Line" and child:IsVisible() then result[#result+1]=child end
    end
    return result
end
assert(#lines()==0 and find("15000c","label"))
scan(15000)
scan(12000,30)
hover(button)
local segments=lines()
checkBounds()
assert(#segments==2 and segments[1].y1==segments[1].y2 and segments[2].y2<segments[2].y1)
local a,b=segments[1],segments[2]
assert(math.abs((b.x2-b.x1)-3*(a.x2-a.x1))<3,"x axis represents elapsed time")
assert(find("20% below median","label") and find("12000c","label"))
assert(find("Alliance  ·  14 days  ·  3 prices","label"))
assert(find("Latest","label").anchorArgs[4]~=find("12000c","label").anchorArgs[4],"latest price overlaps label")
assert(graph.anchorArgs[1]=="TOPLEFT")
bottom,top=40,500
scan(nil)
hover(button)
assert(graph.anchorArgs[1]=="BOTTOMLEFT" and find("No listing","label"))
assert(not pcall(find,"20% below median","label"))
scan(99999999)
hover(button)
assert(#lines()==2 and find("99999999c","label"),"no line across missing listings")
assert(find("No listing","label"),"previous scan can be missing")
button:GetScript("OnLeave")(button)
assert(not graph:IsVisible())
hover(button)
GameTooltip:SetOwner(UIParent)
graph:GetScript("OnUpdate")(graph,.02)
assert(not graph:IsVisible(),"another addon owns the tooltip")
hover(button)
button:click()
assert(not graph:IsVisible(),"a click closes the graph")

local row=button:GetParent()
hover(button)
W.ui.itemIcon(row.icon,3371)
assert(not graph:IsVisible(),"the new item has no data")
W.ui.itemIcon(row.icon,id)
assert(graph:IsVisible())
button:Hide()
assert(not graph:IsVisible())
button:Show()
local external=CreateFrame("Frame",nil,UIParent)
local icon=W.ui.icon(external,0,0,20)
local outside=W.ui.iconHover(external,function() W.ui.itemTip(id) end)
W.ui.itemIcon(icon,id)
hover(outside)
assert(not graph:IsVisible(),"the popup is limited to Workshop")
bottom,top=5,1050
for i=1,900 do scan(125+i%2,1) end
hover(button)
assert(graph:IsVisible() and #lines()<=650 and #W.itemHistory(id).points==905)
local created=#graph.children
hover(button)
assert(#graph.children==created and find("126c","label"))
local recipe=find("Greater Fire Protection Potion","label").parent
hover(recipe.iconButton)
assert(#lines()>0)
for _,line in ipairs(lines()) do assert(line.y1==line.y2,"flat market") end
W.setTab(2)
assert(not graph:IsVisible())
W.db.plan={[17574]=1}
W.refresh()
hover(materialButton(id).iconButton)
assert(graph:IsVisible() and find("126c","label"))
W.setTab(3)
local guide=W.createFieldGuide(W.frame)
guide:selectMethod("Herbalism","Dreamfoil")
hover(guide.iconHover)
assert(graph:IsVisible() and find("126c","label"))
W.db.neutral=true
W.useMarket()
hover(guide.iconHover)
assert(not graph:IsVisible(),"no prices in the new market")
scan(75000)
hover(guide.iconHover)
assert(#lines()==0 and find("75000c","label") and not pcall(find,"Median","label"))
checkBounds()
-- A gap and a return can share a pixel even with a 15-minute interval.
scan(75000,431100)
scan(nil,900)
scan(75000,900)
scan(75000,431100)
hover(guide.iconHover)
local dense=lines()
assert(#dense==2 and dense[2].x1-dense[1].x2>=4,"a dense flat series must still break at the missing listing")
print("Verified price graph spacing, tooltip ownership, flat prices, gaps, scrolling and bounded reuse.")
