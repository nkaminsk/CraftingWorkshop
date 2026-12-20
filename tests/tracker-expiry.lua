-- The floating tracker can stay on screen for the entire life of a scan.
local W=dofile("tests/client.lua")
local cloth,bolt=2589,2996
W.db.plan={[7623]=1}
W.db.known={[2963]=true}
W.db.tracker.enabled=true
local after,scheduled=C_Timer.After,0
C_Timer.After=function(delay,fn)
    if delay>10 then scheduled=scheduled+1 end
    after(delay,fn)
end
local function needs(id)
    for _,row in ipairs(W.trackerFrame.items) do
        if row.item==id and not row.craft then return row.missing end
    end
end
W.saveBrowseSnapshot({[bolt]=100,[cloth]=3},2)
W.refresh()
assert(not W.frame and needs(cloth)==6 and not needs(bolt))
for i=1,12 do W.refreshTracker() end
advance(86399)
assert(needs(cloth)==6)
assert(scheduled==1,"inventory refresh rescheduled the same deadline")
advance(1)
assert(needs(cloth)==6 and not needs(bolt),"a day-old scan should still guide the route")
for i=1,12 do W.refreshTracker() end
assert(scheduled==2,"schedule the final expiry only once")
advance(13*86400)
assert(not needs(cloth) and needs(bolt)==3,"expired prices left a stale craft route")
W.saveBrowseSnapshot({[bolt]=100,[cloth]=3},2)
W.refresh()
advance(1000)
W.saveBrowseSnapshot({[bolt]=200,[cloth]=6},2)
W.refresh()
advance(14*86400-1000)
assert(needs(cloth)==6 and W.price(bolt)==200,"expired a newer scan")
advance(1000)
assert(needs(bolt)==3 and not needs(cloth))
W.saveBrowseSnapshot({[bolt]=100,[cloth]=3},2)
W.refresh()
W.toggleTracker()
advance(86400)
assert(not W.trackerFrame:IsShown(),"timer reopened a disabled tracker")
print("Verified standalone tracker route expiry, refresh coalescing and replacement scans.")
