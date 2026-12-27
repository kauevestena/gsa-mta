local root=assert(arg[1])
for _,name in ipairs({'codec','science','tunnel_pose','tunnel_slice','viaduct_field_range','viaduct_pending',
 'tunnel_capture','rain_reference_layout','rain_range_replay','rain_field_reference','rain_pending_trace',
 'rain_capture','rain_pending_buffer','rain_chunks','rain_chunk_decoder'}) do dofile(root..'/core/'..name..'.lua') end
local J,C,B,D=GSA.codec,GSA.rain_chunks,GSA.rain_pending_buffer,GSA.rain_chunk_decoder
local assignment,id='contract-a','batch-b'
local buf=B.new()
local field={mission='HIST-08',product='point_cloud',active=true,enabled=true,owned=true,disabled=false,
 rain=true,now_s=22*3600,expires_at_s=28.5*3600,platform='pickup',enu_m={501390.3,7400836.9,99.95},
 rack_needs_calibration=false}
local resources={protected_returns=0,free_units=3,remaining_autonomy_s=10,gimbalina_fled=false}
local function sample()return {{range_m=5.5,intensity=.5,number=1,total=1,rain=false}}end
for i=0,2 do
 field.rack_needs_calibration=(i==1)
 assert(buf:capture(116+i,field,.2,0,resources,sample)~=nil)
end
local function hashes(_) return string.rep('a',64) end
local source={}
local writer=assert(C.prepare(assert(buf:lease_pending(id)),assignment,hashes,1024))
while true do
    local event,chunk=writer.step(128)
    if event=='chunk' then source[#source+1]=chunk.bytes
    elseif event~='progress' then assert(event=='complete'); break end
end
local bytes=table.concat(source)
local function run(body,width,budget,other)
    local reader=assert(D.new(other or assignment,id))
    assert(not reader.feed('early') and reader.step(0)=='invalid_budget')
    local p,out,ended,yields=1,{},false,0
    while true do
        local state,value=reader.step(budget)
        if state=='input' then
            if p>#body then
                assert(not ended and reader.feed(nil))
                ended=true
            else
                assert(not reader.feed('') and not reader.feed(string.rep('?',32769)))
                assert(reader.feed(body:sub(p,p+width-1)))
                assert(not reader.feed('duplicate'))
                p=p+width
            end
        elseif state=='slice' then
            out[#out+1]=value
        elseif state=='progress' then
            yields=yields+1
        else
            assert(reader.step(budget)=='closed' and not reader.feed(nil))
            return state,out,value,yields
        end
    end
end
local state,out,info,progress=run(bytes,17,7)
assert(state=='complete' and #out==3 and info.slice_count==3 and progress>10)
assert(info.return_count==buf:counts() and info.storage_units==math.floor((info.return_count+999)/1000))
assert(J.encode(out)==J.encode(buf.snapshot()) and out[2].recorded.rack_calibrated==false and out[2].rack_needs_calibration==true)
assert(run(bytes,1,1)=='complete') -- every byte can straddle a read boundary
assert(run(bytes,1024,D.max_step_bytes)=='complete')
assert(not D.new('../other',id))
assert(run(bytes,19,73,'wrong')=='invalid')
for i,bad in ipairs({
        bytes..' ', bytes:sub(1,-2), bytes:gsub('"return_count":%d+','"return_count":0'),
        bytes:gsub('"schema_version":1','"schema_version":2'),
        bytes:gsub('"storage_units":%d+','"storage_units":48'),
        bytes:gsub('"tick":118','"tick":117'),
        bytes:gsub('"mount":%{','"mount":{"x":"'..string.rep('a',1025)..'",',1),
        bytes:gsub('"rack_calibrated":false','"rack_calibrated":"false"'),
        (bytes:gsub('"returns":%[','"returns":[{} ,',1)),
        (bytes:gsub('"rack_needs_calibration":true','"rack_needs_calibration":false',1)),
        (bytes:gsub('"range_m":5.5','"range_m":6.01',1)),
        (bytes:gsub('waterfront_rain_avenue','port_viaduct',1)),
        }) do
    assert(type(bad)=="string" and run(bad,91,1024)=="invalid",tostring(i))
end
local status,tentative=run(bytes..'x',1024,512)
assert(status=='invalid' and #tentative==3) -- no complete receipt even after tentative slices
-- Full-capacity synthetic writer-shaped data; not additional field evidence.
local envelope=J.decode(bytes)
local row_template,measurement=envelope.slices[1],envelope.slices[1].recorded.returns[1]
envelope.slices={}
for i=1,47 do
    local s=J.decode(J.encode(row_template))
    s.recorded.tick,s.recorded.time_s=200+i,(200+i)/60
    s.recorded.returns={}
    for j=1,(i==47 and 896 or 1024) do s.recorded.returns[j]=measurement end
    envelope.slices[i]=s
end
envelope.return_count,envelope.storage_units=48000,48
local function writer_shaped(e)
 return '{"assignment_id":'..J.encode(e.assignment_id)..',"contract":"HIST-08","id":'..J.encode(e.id)
    ..',"slices":'..J.encode(e.slices)..',"return_count":'..J.encode(e.return_count)..',"schema_version":1,"storage_units":'..J.encode(e.storage_units)..'}'
end
local full=writer_shaped(envelope)
local limit,samples,receipt,pauses=run(full,32768,D.max_step_bytes)
assert(limit=='complete' and receipt.return_count==48000 and receipt.storage_units==48 and #samples==47
    and #samples[1].recorded.returns==1024 and #samples[47].recorded.returns==896 and pauses>1000)
table.insert(envelope.slices[47].recorded.returns,measurement)
envelope.return_count=48001
assert(run(writer_shaped(envelope),32768,D.max_step_bytes)=='invalid')
print('GSA_MTA_RAIN_CHUNK_DECODER_PASS')
