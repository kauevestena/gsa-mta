local root=assert(arg[1])
for _,name in ipairs({'codec','science','calibration','lidar','tunnel_pose','tunnel_slice','tunnel_capture',
        'tunnel_returns','viaduct_field_range','viaduct_capture','viaduct_surfaces','viaduct_returns',
        'viaduct_pending','viaduct_chunks','viaduct_chunk_decoder'}) do dofile(root..'/core/'..name..'.lua') end
local J,C,B,D=GSA.codec,GSA.viaduct_chunks,GSA.viaduct_pending,GSA.viaduct_chunk_decoder
local assignment,id='contract-a','batch-b'
local buf=B.new()
local sample=GSA.viaduct_returns.sampler()
for i=0,2 do
    local row=assert(GSA.viaduct_capture.record(116+i,'kombi',{500680,7401200,100},0,0,i~=1,false,sample))
    assert(buf:append(row,0,48,10,false))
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
assert(J.encode(out)==J.encode(buf:pending_snapshot()) and out[2].rack_calibrated==false)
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
        }) do
    assert(type(bad)=="string" and run(bad,91,1024)=="invalid",tostring(i))
end
local status,tentative=run(bytes..'x',1024,512)
assert(status=='invalid' and #tentative==3) -- no complete receipt even after tentative slices
-- Full-capacity synthetic writer-shaped data; not additional field evidence.
local envelope=J.decode(bytes)
local row_template,measurement=envelope.lidar_slices[1],envelope.lidar_slices[1].returns[1]
envelope.lidar_slices={}
for i=1,47 do
    local s=J.decode(J.encode(row_template))
    s.tick,s.time_s=200+i,(200+i)/60
    s.returns={}
    for j=1,(i==47 and 896 or 1024) do s.returns[j]=measurement end
    envelope.lidar_slices[i]=s
end
envelope.return_count,envelope.storage_units=48000,48
local full=J.encode(envelope)
local limit,samples,receipt,pauses=run(full,32768,D.max_step_bytes)
assert(limit=='complete' and receipt.return_count==48000 and receipt.storage_units==48 and #samples==47
    and #samples[1].returns==1024 and #samples[47].returns==896 and pauses>1000)
table.insert(envelope.lidar_slices[47].returns,measurement)
envelope.return_count=48001
assert(run(J.encode(envelope),32768,D.max_step_bytes)=='invalid')
print('GSA_MTA_VIADUCT_CHUNK_DECODER_PASS')
