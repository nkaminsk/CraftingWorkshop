-- Zone-only sources have no outdoor pin. Dungeon maps open the entrance
-- region. These hints do not set drop rates, merchant prices or stock.
local _,W=...
-- Recipe scrolls are selectable in Opportunities but are not reagents.
-- A bound pattern does not imply its crafted output is bound.
local aisarra={npc=264797,map=2482,x=.710,y=.512,detail="Aisarra Nightmeadow",bound=true}
W.scrollSources={
    [273097]={map=1437,detail="Relic Guardian in Excavation Site: Wetlands"},
    [273122]={map=1427,detail="Ambassador Flamelash in Blackrock Depths"},
    [274049]={map=1426,detail="Crowd Pummeler 9-60 in Gnomeregan",bound=true},
    [288206]={map=2482,detail="Fishing reports also include Winterspring, Feralas and Deadwind Pass."},
}
for id=273952,274019 do W.scrollSources[id]=aisarra end
for _,id in ipairs({274277,274278,274279,274280,274389,274390}) do W.scrollSources[id]=aisarra end

function W.boundScroll(item)
    local source=W.scrollSources[item]
    return source and source.bound
end

W.sourceHints={}
local function add(id,group,title,detail,map,instance)
    local rows=W.sourceHints[id] or {}
    rows[#rows+1]={group=group,title=title,detail=detail,map=map,instance=instance}
    W.sourceHints[id]=rows
end
local function drop(id,map,name,instance)
    add(id,"Creature drops",instance or W.zoneNames[map],name,map,instance)
end
local function find(id,map,what)
    add(id,"Other reagents",W.zoneNames[map],what,map)
end

drop(5051,1413,"Dig Rat")
drop(5373,1437,"Dragonmaw Soulbinder or Swamprunner (rare)")
drop(5468,1439,"Coastal Frenzy")
drop(5468,1413,"Muck Frenzy")
drop(5468,1421,"Reef Frenzy")
drop(7081,1451,"Dust Stormer")
drop(12607,1427,"Chromatic Dragonspawn or Whelp","Blackrock Spire")
drop(12735,1423,"Ramstein the Gorger or Venom Belcher","Stratholme")
drop(12753,1422,"Risen Construct or Instructor Malicia","Scholomance")
drop(12804,1423,"Mossflayer Shadowhunter, Scout or Cannibal")
drop(12804,1427,"Smolderthorn Berserker","Blackrock Spire")
drop(12809,1449,"Stone Guardian")
drop(12809,1449,"Stone Guardian","The Shaper's Terrace")
drop(12811,1423,"Archivist Galford or Crimson Guardsman","Stratholme")
drop(18255,1444,"Pusillin","Dire Maul")
drop(20501,1451,"Hive'Ashi Sandstalker")
drop(20520,1422,"Lady Illucia Barov or The Ravenian","Scholomance")
drop(273125,1422,"Ras Frostwhisper","Scholomance")
drop(273127,1427,"Golem Lord Argelmach","Blackrock Depths")
drop(273128,1449,"Nanaya","The Shaper's Terrace")
drop(273129,1423,"Ezra Grimm","Stratholme")
drop(273130,1422,"Vectus","Scholomance")
drop(273131,1423,"Baroness Anastari","Stratholme")

for _,id in ipairs({11184,11185,11186,11188}) do find(id,1449,"Collect colored crystals from the ground.") end
for _,map in ipairs({1422,1423}) do find(12938,map,"Look for Blood of Heroes on the ground.") end
for _,id in ipairs({4611,4655}) do find(id,1434,"Open underwater Giant Clams.") end
for _,id in ipairs({7971,7974,13926}) do find(id,1446,"Big-mouth Clam from Surf Gliders or Steeljaw Snappers") end
for _,id in ipairs({5500,5504}) do find(id,1437,"Thick-shelled Clam from Bluegill murlocs") end
find(5503,1436,"Small Barnacled Clam from coastal murlocs")
find(17202,1416,"Collect Holiday Snow during Winter Veil.")
add(11040,"Other reagents","Container","Open an Evergreen Herb Casing.")
add(13180,"Other reagents","Stratholme","Open Stratholme Supply Crates.",1423,"Stratholme")
add(18240,"Other reagents","Dire Maul North","Look for the Ogre Tannin Basket.",1444,"Dire Maul North")
add(15409,"Other reagents","Leatherworking","Use a Salt Shaker on Deeprock Salt.")
add(20520,"Other reagents","Container","Possible loot in a Damaged Undermine Supply Crate")
add(15410,"Other reagents","Onyxia's Lair","Skin Onyxia.",1445,"Onyxia's Lair")
for _,id in ipairs({17194,17196,17202}) do
    add(id,"Vendor supplies","Ironforge","Winter Veil  ·  Wulmort Jinglepocket",1455)
    add(id,"Vendor supplies","Stormwind City","Winter Veil  ·  Khole Jinglepocket",1453)
    add(id,"Vendor supplies","Orgrimmar","Winter Veil  ·  Penney Copperpinch",1454)
    add(id,"Vendor supplies","Thunder Bluff","Winter Veil  ·  Seersa Copperpinch",1456)
    add(id,"Vendor supplies","Undercity","Winter Veil  ·  Nardstrum Copperpinch",1458)
end
for _,id in ipairs({17010,17011,17012}) do
    add(id,"Vendor supplies","Stranglethorn Vale","Check Pix Xizzix in Booty Bay for Undermine Real stock.",1434)
end

-- Example gear, not hard item-level cutoffs or guaranteed yields.
local function disenchant(id,gear)
    add(id,"Disenchanting","Disenchant",gear)
end
for i,id in ipairs({10940,11083,11137,11176,16204}) do
    disenchant(id,"Try uncommon armor around item level "..(i*10+5)..".")
end
for i,id in ipairs({10938,10939,10998,11082,11134,11135,11174,11175,16202,16203}) do
    disenchant(id,"Try uncommon weapons around item level "..(i*5+8)..".")
end
for i,id in ipairs({10978,11084,11138,11139,11177,11178,14343,14344}) do
    disenchant(id,"Try rare equipment around item level "..(i*5+18)..".")
end
disenchant(20725,"Try epic equipment of item level 56 or higher.")
disenchant(274030,"Gear drops from Hyjal Summit or the Barrow Deeps")
