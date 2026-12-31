-- Private one-photo derived product record. The source remains immutable.
-- This is not a published bundle or an Office acceptance result.
local M={}
GSA.bus_derived_photo_format=M
local J,Privacy=GSA.codec,GSA.bus_photo_privacy
local alphabet='ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
local function id(x)return type(x)=='string' and x~='' end
local function digest(x)return type(x)=='string' and #x==64 and not x:find('[^0-9a-f]') end
local function stamp(x)return type(x)=='number' and x==x and x>=0 and x<math.huge end
local function b64(raw)
 local out={}
 for i=1,#raw,3 do
  local a,b,c=raw:byte(i,i+2)
  local v=a*65536+b*256+c
  for shift=18,0,-6 do
   local n=math.floor(v/2^shift)%64+1
   out[#out+1]=alphabet:sub(n,n)
  end
 end
 return table.concat(out)
end
function M.prepare(sample,mode,confirmed,hash)
 local derived,why=Privacy.derive(sample,mode,confirmed,hash)
 if not derived then return nil,why end
 if type(sample)~='table' or not id(sample.sample_id) or not id(sample.sensor_id)
  or not stamp(sample.timestamp_s) or type(sample.quality_pass)~='boolean'
  or type(derived)~='table' or derived.sample_id~=sample.sample_id or derived.privacy_compliant~=true
  or type(derived.pending_target_ids)~='table' or #derived.pending_target_ids~=0
  or type(derived.derived_rgb)~='string' or #derived.derived_rgb~=110592
  or not digest(derived.before_sha256) or not digest(derived.after_sha256)
  or type(hash)~='function' then return nil,'invalid_or_pending_derivative' end
 local packet=sample.camera_packet
 if (sample.full_texture_persisted~=nil and sample.full_texture_persisted~=false) or type(packet)~='table'
  or (packet.full_texture_persisted~=nil and packet.full_texture_persisted~=false)
  or type(packet.thumbnail)~='table' or packet.thumbnail.width~=256 or packet.thumbnail.height~=144
  or packet.thumbnail.format~='rgb8' or packet.thumbnail.full_texture_persisted~=false
  then return nil,'invalid_photo_format' end
 local ok,derived_sha=pcall(hash,derived.derived_rgb)
 if not ok or derived_sha~=derived.after_sha256 then return nil,'invalid_derivative_digest' end
 local record={schema_version=1,delivery_format='gsa_bundle_v1',contract_id='HIST-05',
  source='private_reference_derivative',sample_id=sample.sample_id,sensor_id=sample.sensor_id,
  timestamp_s=sample.timestamp_s,quality_pass=sample.quality_pass,full_texture_persisted=false,
  thumbnail={width=256,height=144,format='rgb8',full_texture_persisted=false,
   rgb_base64=b64(derived.derived_rgb),sha256=derived.after_sha256},
  before_thumbnail_sha256=derived.before_sha256}
 local bytes=J.encode(record)
 local hashed,sha=pcall(hash,bytes)
 if not hashed or not digest(sha) then return nil,'invalid_record_digest' end
 return {id=sample.sample_id,bytes=bytes,sha256=sha}
end

-- Exact independent expected record comparison. The caller must supply a
-- locally reconstructed authorized derivative, not a client-proposed hash.
function M.verify(row,sample,mode,confirmed,hash)
 if type(row)~='table' or type(row.bytes)~='string' or not digest(row.sha256) then return false end
 local expected=M.prepare(sample,mode,confirmed,hash)
 if not expected or row.id~=expected.id or row.sha256~=expected.sha256 or row.bytes~=expected.bytes then return false end
 local ok,record=pcall(J.decode,row.bytes,true)
 return ok and type(record)=='table' and J.encode(record)==row.bytes
  and record.thumbnail.full_texture_persisted==false
end
return M
