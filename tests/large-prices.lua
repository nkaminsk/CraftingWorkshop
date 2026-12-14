-- A four-digit gold price still includes the last copper and the sign.
local W=dofile("tests/client.lua")
local sizes={}
function C_CurrencyInfo.GetCoinTextureString(n,size)
    sizes[#sizes+1]=size
    return ("%dg %ds %dc"):format(math.floor(n/10000),math.floor(n/100)%100,n%100)
end
local price=99999999
assert(W.money(price)=="9999g 99s 99c" and W.money(-price,true)=="-9999g 99s 99c")
assert(W.money(9999999.5)=="1000g 0s 0c")
assert(W.money(999999.49)=="99g 99s 99c")
assert(W.money(99.5)=="0g 1s 0c")
assert(sizes[1]<sizes[#sizes],"compact the coin icons for high values")
local r=W.byID[1250790]
W.db.known[r.id]=true
W.db.plan={[r.id]=3}
W.saveBrowseSnapshot({[r.item]=price,[8839]=12349999,[8836]=4567890,[8925]=1},4)
local v=W.evaluate(r)
assert(v.sell==price and v.fee==4999999 and v.net==95000000)
assert(v.cost==29267889 and v.profit==65732111)
local _,_,_,estimates=W.plan(true)
assert(estimates[r.id].profit==65732111 and estimates[r.id].cost==29267889)
W.show(nil,r.name)
assert(find("9999g 99s 99c","label") and find("2926g 78s 89c","label"))
local field=materialButton(8839).price
assert(field.text=="1234g 99s 99c")
-- With a wide UI font even compact denominations can overrun a cell.
function field:GetUnboundedStringWidth() return 90 end
W.refresh()
assert(field.textScale and field.textScale*90<=field.width and field.text:find("99c"))
function field:GetUnboundedStringWidth() return 41 end
W.refresh()
assert(field.textScale==1,"restore normal type on a recycled row")
W.setTab(2)
assert(find("Sale  29999g 99s 97c","label") and materialButton(8839).price.text=="1234g 99s 99c")
W.openGuide("Herbalism","Blindweed")
assert(find("9999g 99s 99c","label") and find("1234g 99s 99c","label"))
print("Passed four-digit gold, rounding, fees, prices and per-unit margin checks.")
