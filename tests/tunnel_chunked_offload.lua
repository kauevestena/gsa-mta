if arg and arg[1] then
    for _,m in ipairs({'codec','tunnel_chunks'}) do dofile(arg[1]..'/core/'..m..'.lua') end
end
local M,J=GSA.tunnel_chunks,GSA.codec
local function sha(bytes)
    if hash then return hash('sha256',bytes) end
    local acc=1
    for i=1,#bytes do acc=(acc*31+bytes:byte(i))%2147483647 end
    return string.format('%064x',acc)
end
local slices={}
for i=1,3 do
    local s={tick=i,time_s=i/60,mount={lever_arm_body_m={0,0,2},time_offset_s=0,
        sensor_to_body_xyzw={0,0,0,1}},profile_id='lidar-bench',rack_calibrated=i~=2,
        tunnel_ranges={station=i,front={origin=4,east=6,north=8,up=2},
            rear={origin=5,east=6,north=8,up=2},zupt_portal=i==1 and 0 or nil},returns={}}
    for j=1,30 do
        s.returns[j]={range_m=5+i*j/51,azimuth_rad=-3+j/30,elevation_rad=-.15,
            intensity=.602,number=1,total=1,rain=i==3}
    end
    slices[i]=s
end
local reference=J.encode({id='trial-1',contract='HIST-06',schema_version=1,return_count=90,
    lidar_slices=slices,storage_units=1})
local function collect(units, cap)
    local reads, events, batches=0,0,{}
    local run=M.prepare('trial-1',90,3,function(i)
        reads=reads+1
        assert(i==reads)
        return slices[i]
    end,sha,cap)
    local receipt
    for _=1,200 do
        local event,value=run.step(units)
        assert(event~='failed' and event~='closed')
        if event=='progress' then
            events=events+1
        elseif event=='chunk' then
            assert(value.ordinal==#batches+1 and #value.bytes<=cap)
            batches[#batches+1]=value.bytes
        elseif event=='complete' then
            receipt=value
            break
        end
    end
    assert(run.step(units)=='closed' and receipt)
    assert(reads==3 and M.check_manifest(receipt,sha))
    assert(table.concat(batches)==reference)
    for i,bytes in ipairs(batches) do assert(M.check_chunk(receipt.manifest,i,bytes,sha)) end
    assert(not M.check_chunk(receipt.manifest,2,batches[1],sha))
    assert(not M.check_chunk(receipt.manifest,1,batches[1]:sub(1,-2)..'X',sha))
    local c1,c2=receipt.manifest.chunks[1],receipt.manifest.chunks[2]
    receipt.manifest.chunks[1],receipt.manifest.chunks[2]=c2,c1
    assert(not M.check_manifest(receipt,sha))
    return events
end
assert(collect(3,1024)>10)
collect(17,2048)
local run=M.prepare('trial-1',91,3,function(i) return slices[i] end,sha,32768)
assert(run.step(256)=='failed' and run.step(256)=='closed')
print('PASS HIST-06 chunk preparation: exact canonical bytes, bounded work and ordered verification')
