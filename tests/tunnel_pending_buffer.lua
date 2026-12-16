local root=assert(arg[1])
for _,m in ipairs({'codec','science','tunnel_pose','tunnel_slice','tunnel_capture','tunnel_buffer','tunnel_custody'}) do
    dofile(root..'/core/'..m..'.lua')
end
local B,C,Office=GSA.tunnel_buffer,GSA.tunnel_capture,GSA.tunnel_custody
local mount={lever_arm_body_m={0,0,2},sensor_to_body_xyzw={0,0,0,1},time_offset_s=0}
local rack={calibrated=true,physical=mount,estimate=mount}
local function slice(tick)
    return assert(C.record(tick,'lidar-bench',{500656,7401820,100},0,rack,nil,false,function()
        return {{range_m=5,intensity=.5,number=1,total=1,rain=false}}
    end))
end
local buffer=B.new()
local current=slice(1)
local n=#current.returns
assert(buffer:append(current,160000-n+1,2)==nil)
assert(buffer:append(current,0,0)==nil)
assert(buffer:counts()==0)
assert(buffer:append(current,160000-n,1)==1)
local first=buffer:pending_snapshot()[1]
assert(first.tick==1 and first.time_s==1/60 and first.returns[1].range_m==5)
current.returns[1].range_m=777
current.tunnel_ranges.front.origin=0
current.mount.lever_arm_body_m[3]=999
first.returns[1].range_m=456
first.tunnel_ranges.front.origin=0
first.mount.lever_arm_body_m[3]=999
local again=buffer:pending_snapshot()[1]
assert(again.returns[1].range_m==5 and again.tunnel_ranges.front.origin>0 and again.mount.lever_arm_body_m[3]==2)
local bad=slice(2)
bad.returns[1].intensity=2
local added,why=buffer:append(bad,0,1)
assert(added==nil and why=='invalid_slice' and buffer:counts()==n)
local next=slice(2)
assert(buffer:append(next,0,0)==0)
assert(buffer:append(next,0,1)==nil)
local pending=buffer:pending_snapshot()
local inspected=Office.inspect_for_office({machine_protected_batch_ids={'A'},manifest_batch_ids={'A'},
    artifacts={{id='A',contract='HIST-06',stage='offloading',lidar_slices=pending}}},true)
assert(#inspected.eligible_slice_ticks==0 and inspected.format_valid==nil,'pending data reached the Office')
local lost,released=buffer:lose_pending()
assert(lost==n+#next.returns and released==1 and buffer:counts()==0 and #buffer:pending_snapshot()==0)
assert(buffer:append(next,0,1)==nil,'vehicle loss reused the physical tick')

local full=B.new()
local row=slice(1)
local pulse=row.returns[1]
row.returns={}
for i=1,1000 do row.returns[i]=pulse end
for tick=1,48 do
    row.tick,row.time_s=tick,tick/60
    assert(full:append(row,112000,1)==1)
end
local count,used,batches=full:counts()
assert(count==48000 and used==48 and batches==48)
row.tick,row.time_s=49,49/60
assert(full:append(row,0,1)==nil and full:counts()==48000)
print('PASS HIST-06 pending buffer: original storage cliffs, immutable raw evidence, pending exclusion and vehicle loss')
