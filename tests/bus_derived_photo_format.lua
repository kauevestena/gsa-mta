local r=assert(arg[1])
local f=assert(io.open(r..'/meta.xml','rb'));local xml=f:read('*a');f:close()
local wanted={codec=true,authorized_thumbnail=true,bus_photo_privacy=true,bus_derived_photo_format=true}
for n in xml:gmatch('src="core/([%w_]+)%.lua"') do
 if wanted[n] then dofile(r..'/core/'..n..'.lua');wanted[n]=nil end
end
assert(next(wanted)==nil)
local J,P,M=GSA.codec,GSA.bus_photo_privacy,GSA.bus_derived_photo_format
local function hash(s)
 local v=0;for i=1,#s do v=(v*31+s:byte(i))%2147483647 end
 return string.rep(string.format('%08x',v),8)
end
local sample={sample_id='photo-1',sensor_id='camera-360-left',timestamp_s=36000,quality_pass=false,observed_features={
 {target_id='sensitive',requires_privacy_review=true,bounds_px={4,5,30,40}}},privacy_masks={},
 camera_packet={intrinsics={width=512,height=512},thumbnail={width=256,height=144,format='rgb8',full_texture_persisted=false},
 thumbnail_rgb_base64=string.rep('////',256*144)}}
local stock=J.encode(sample)
local pending=assert(P.derive(sample,'Technical',{},hash));assert(not M.prepare(sample,'Technical',{},hash))
local derived=assert(P.derive(sample,'Technical',{'sensitive'},hash))
local row=assert(M.prepare(sample,'Technical',{'sensitive'},hash));assert(M.verify(row,sample,'Technical',{'sensitive'},hash))
local decoded=J.decode(row.bytes)
assert(decoded.quality_pass==false and decoded.thumbnail.rgb_base64~=sample.camera_packet.thumbnail_rgb_base64)
assert(#decoded.thumbnail.rgb_base64==147456 and decoded.thumbnail.sha256==derived.after_sha256)
assert(J.encode(sample)==stock)
decoded.thumbnail.rgb_base64=sample.camera_packet.thumbnail_rgb_base64
local forged={id=row.id,bytes=J.encode(decoded)};forged.sha256=hash(forged.bytes)
assert(not M.verify(forged,sample,'Technical',{'sensitive'},hash))
assert(not M.verify({id='different',bytes=row.bytes,sha256=row.sha256},sample,'Technical',{'sensitive'},hash))
sample.full_texture_persisted=true;assert(not M.prepare(sample,'Technical',{'sensitive'},hash));sample.full_texture_persisted=nil
sample.camera_packet.thumbnail.full_texture_persisted=true;assert(not M.prepare(sample,'Technical',{'sensitive'},hash))
sample.camera_packet.thumbnail.full_texture_persisted=false
assert(not M.verify(row,sample,'Technical',{},hash))
assert(J.encode(sample)==stock)
print('GSA_MTA_BUS_DERIVED_PHOTO_FORMAT_PASS 7')
