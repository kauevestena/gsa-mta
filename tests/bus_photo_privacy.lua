local root=assert(arg[1])
-- Load the actual resource dependency order, not a test-only order.
local f=assert(io.open(root..'/meta.xml','rb'))
local xml=f:read('*a');f:close()
local wanted={codec=true, authorized_thumbnail=true, bus_photo_privacy=true}
for name in xml:gmatch('src="core/([%w_]+)%.lua"') do
 if wanted[name] then dofile(root..'/core/'..name..'.lua');wanted[name]=nil end
end
assert(next(wanted)==nil)
local J,M,Mask=GSA.codec,GSA.bus_photo_privacy,GSA.authorized_thumbnail
local raw=string.rep(string.char(255,255,255),256*144)
local function hash(data)
 local n=0
 for i=1,#data do n=(n*31+data:byte(i))%2147483647 end
 return string.rep(string.format('%08x',n),8)
end
local photo={sample_id='a',quality_pass=false,privacy_masks={
 {target_id='plate',bounds_px={1,2,10,12},applied=true},
 {target_id='face',bounds_px={21,24,36,44},applied=false}},
 observed_features={
 {target_id='face',requires_privacy_review=true,bounds_px={60,70,90,95}},
 {target_id='person',requires_privacy_review=true,bounds_px={-2,4,120,150}},
 {target_id='person',requires_privacy_review=true,bounds_px={1,1,2,2}},
 {target_id='stop',requires_privacy_review=false}},
 camera_packet={intrinsics={width=512,height=512},thumbnail={width=256,height=144,format='rgb8',full_texture_persisted=false},
 thumbnail_rgb_base64=string.rep('////',256*144)}}
local before=J.encode(photo)
local technical=assert(M.derive(photo,'Technical',{},hash))
assert(not technical.privacy_compliant and technical.derived_rgb==nil and table.concat(technical.pending_target_ids,',')=='face,person')
local exact=assert(M.derive(photo,'Technical',{'face','person'},hash))
local expected=assert(Mask.rasterize(raw,512,512,{{1,2,10,12},{21,24,36,44},{-2,4,120,150}}))
assert(exact.privacy_compliant and exact.derived_rgb==expected and exact.before_sha256==hash(raw) and exact.after_sha256==hash(expected))
assert(#exact.privacy_masks==3 and exact.privacy_masks[2].bounds_px[1]==21)
local arcade=assert(M.derive(photo,'Arcade',{},hash));assert(arcade.derived_rgb==expected)
assert(J.encode(photo)==before)
photo.camera_packet.thumbnail_rgb_base64=photo.camera_packet.thumbnail_rgb_base64:sub(1,-2)..'='
assert(not M.derive(photo,'Arcade',{},hash))
photo=J.decode(before)
photo.privacy_masks[1].bounds_px={3,0,1,4}
assert(not M.derive(photo,'Arcade',{},hash))
photo=J.decode(before)
photo.camera_packet.thumbnail.full_texture_persisted=true
assert(not M.derive(photo,'Arcade',{},hash))
print('GSA_MTA_BUS_PHOTO_PRIVACY_PASS 6')
