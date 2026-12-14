-- Sample prices and bag quantities for offline UI tests.
-- The addon provides the labels, calculations and positions within its panels.
local W=dofile("tests/client.lua")
local methods=getmetatable(UIParent).__index
local newFont=methods.CreateFontString
function methods:CreateFontString(name,layer,font)
    local obj=newFont(self)
    obj.font=font
    return obj
end
function methods:SetPoint(anchor,parent,relative,x,y)
    if anchor=="TOPLEFT" then self.px,self.py=x,-y
    elseif anchor=="CENTER" then self.center=true
    elseif anchor~="TOPRIGHT" then error(anchor) end
end
function methods:SetAllPoints() self.fill=true end
function methods:SetJustifyH(align) self.align=align end
function methods:SetWordWrap(wrap) self.wrap=wrap end
function methods:SetTexture(tex) self.tex=tex end
function methods:SetColorTexture(r,g,b,a)
    self.tint=("rgba(%d,%d,%d,%.3f)"):format(r*255,g*255,b*255,a)
end
function methods:SetTitle(title) self.title=title end
C_Item.GetItemIconByID=function(id) return id end
C_CurrencyInfo.GetCoinTextureString=function(copper) return "@"..copper.."@" end
C_Map.GetMapInfo=function(map) return {name=W.zoneNames[map],mapType=3} end
local tip={}
function GameTooltip:ClearLines() tip={} end
function GameTooltip:AddDoubleLine(a,b) tip[#tip+1]={a,b} end
function GameTooltip:AddLine(s) tip[#tip+1]={s} end
function GameTooltip:SetItemByID(id) tip={{W.itemName(id)}} end
function GameTooltip:SetText(t) tip={{t}} end
clock=1797116400
W.init()
W.db.studied.Alchemy=true
for _,r in ipairs(W.byJob.Alchemy) do
    if r.id~=17575 and r.id~=17577 and r.id~=25146 and r.id~=17578 then
        W.db.known[r.id]=true
    end
end
local asks,books,total={},{},0
local function levels(item,...)
    local book={...}
    if not asks[item] then total=total+1 end
    asks[item],books[item]=book[1],book
end
local samples={
    [7068]=16000,[7070]=12000,[7067]=9200,[11176]=7400,[13465]=3400,
    [13466]=2200,[13467]=3000,[2452]=1500,[2450]=1000,[8925]=800,[18256]=7000,
    [13457]=32000,[13444]=28000,[13452]=20000,[13456]=24000,[13458]=20000,
    [13461]=16000,[2459]=5200,[250937]=20000,[13494]=270000,[13495]=120000,
    [13501]=88000,[13491]=150000,[13496]=90000,[13497]=140000,[2555]=8500,[250981]=140000,
    [7077]=56000,[3371]=24,[13463]=4000,
}
for item,price in pairs(samples) do levels(item,price,55) end
levels(13463,4000,8,4200,16,4600,28,5000,52)
levels(7068,16000,3,16500,6,17000,12,18800,16)
levels(13457,32000,5,32400,14,33000,22,35500,40)
levels(13495,120000,1,165000,2)
W.saveSnapshot(asks,books,total,nil,true)
W.market.stamp=clock-120
CraftingWorkshopScanDB.lastScan=clock-120
W.db.plan={[17574]=5,[17580]=4,[17571]=3,[17576]=2,[1251734]=2}
bags[13463],bags[8925],bags[7068],bags[13466]=5,4,1,2
W.db.selected=17574
W.invalidate()
SlashCmdList.CRAFTINGWORKSHOP("")
return {W=W, tooltip=function()return tip end}
