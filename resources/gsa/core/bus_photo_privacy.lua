-- Private original Office thumbnail derivative for a verified detached
-- photographic record. No camera capture, custody mutation or settlement.
local M={}
GSA.bus_photo_privacy=M
local J,Mask=GSA.codec,GSA.authorized_thumbnail
local alphabet='ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
local digits={}
for i=1,#alphabet do digits[alphabet:byte(i)]=i-1 end
local function array(x)
    if type(x)~='table' or x==J.null or x==J.empty_object then return false end
    local n=0
    for k in pairs(x) do
        if type(k)~='number' or k%1~=0 or k<1 or k>#x then return false end
        n=n+1
    end
    return n==#x
end
local function id(s)return type(s)=='string' and #s>0 end
local function finite(x)return type(x)=='number' and x==x and math.abs(x)<math.huge end
local function rect(r)
    if not array(r) or #r~=4 then return false end
    for i=1,4 do if not finite(r[i]) or math.abs(r[i])>2147483647 then return false end end
    return r[1]<=r[3] and r[2]<=r[4]
end
local function decode(s)
    -- RGB8 fixed 256*144*3 is divisible by three: canonical base64 has no padding.
    if type(s)~='string' or #s~=147456 then return nil end
    local out={}
    for i=1,#s,4 do
        local a,b,c,d=s:byte(i,i+3)
        a,b,c,d=digits[a],digits[b],digits[c],digits[d]
        if a==nil or b==nil or c==nil or d==nil then return nil end
        out[#out+1]=string.char(a*4+math.floor(b/16),(b%16)*16+math.floor(c/4),(c%4)*64+d)
    end
    return table.concat(out)
end
local function digest(hash,bytes)
    local ok,s=pcall(hash,bytes)
    if ok and type(s)=='string' and #s==64 and not s:find('[^0-9a-f]') then return s end
end
function M.derive(photo,mode,confirmed_target_ids,hash)
    if type(photo)~='table' or not id(photo.sample_id) or (mode~='Arcade' and mode~='Technical')
            or not array(confirmed_target_ids) or type(hash)~='function'
            or not array(photo.privacy_masks) or not array(photo.observed_features) then return nil,'invalid_privacy_input' end
    local packet=photo.camera_packet
    if type(packet)~="table" then return nil,"invalid_privacy_thumbnail" end
    local k,thumb=packet.intrinsics,packet.thumbnail
    if type(k)~='table' or not finite(k.width) or not finite(k.height) or k.width<1 or k.height<1
            or k.width%1~=0 or k.height%1~=0 or type(thumb)~='table'
            or thumb.width~=256 or thumb.height~=144 or thumb.format~='rgb8' or thumb.full_texture_persisted~=false then
        return nil,'invalid_privacy_thumbnail'
    end
    local raw=decode(packet.thumbnail_rgb_base64)
    if not raw then return nil,'invalid_privacy_thumbnail' end
    local before=digest(hash,raw)
    if not before then return nil,'invalid_privacy_digest' end
    local targets,seen,confirmed={},{},{}
    for _,value in ipairs(confirmed_target_ids) do
        if not id(value) then return nil,'invalid_confirmation' end
        confirmed[value]=true
    end
    -- Original detection order: every existing mask, then the first
    -- sensitive feature for each target that has no existing mask.
    for _,m in ipairs(photo.privacy_masks) do
        if type(m)~='table' or not id(m.target_id) or type(m.applied)~='boolean' or not rect(m.bounds_px) then
            return nil,'invalid_privacy_mask'
        end
        seen[m.target_id]=true
        targets[#targets+1]={id=m.target_id,bounds=m.bounds_px,applied=m.applied}
    end
    for _,f in ipairs(photo.observed_features) do
        if type(f)~='table' or not id(f.target_id) or type(f.requires_privacy_review)~='boolean' then
            return nil,'invalid_privacy_feature'
        end
        if f.requires_privacy_review and not seen[f.target_id] then
            if not rect(f.bounds_px) then return nil,'invalid_privacy_feature' end
            seen[f.target_id]=true
            targets[#targets+1]={id=f.target_id,bounds=f.bounds_px,applied=false}
        end
    end
    local authorized,states,pending={},{},{}
    for _,t in ipairs(targets) do
        local applied=mode=='Arcade' or t.applied or confirmed[t.id]==true
        states[#states+1]={target_id=t.id,bounds_px={t.bounds[1],t.bounds[2],t.bounds[3],t.bounds[4]},applied=applied}
        if applied then authorized[#authorized+1]=t.bounds else pending[#pending+1]=t.id end
    end
    local derived,why=Mask.rasterize(raw,k.width,k.height,authorized)
    if not derived then return nil,why end
    local after=digest(hash,derived)
    if not after then return nil,'invalid_privacy_digest' end
    -- Pending reports carry no pixel bytes. The caller must never treat
    -- the raw or partially masked thumbnail as a deliverable.
    return {sample_id=photo.sample_id,privacy_compliant=#pending==0,privacy_masks=states,
        pending_target_ids=pending,before_sha256=before,after_sha256=after,
        derived_rgb=#pending==0 and derived or nil}
end
return M
