-- Build an isolated, unpublished derived-photo product from a trusted,
-- detached, immutable protected selection. One record per callback.
-- Sink is private staging only; this never authorizes campaign delivery.
local M={}
GSA.bus_derived_product_stage=M
local J,Product,Photo=GSA.codec,GSA.bus_photo_office_product,GSA.bus_derived_photo_format
local function current_ok(fn)local ok,value=pcall(fn);return ok and value==true end
local function digest(x)return type(x)=='string' and #x==64 and not x:find('[^0-9a-f]') end

function M.start(source,hash,schedule,current,sink,done)
 if type(done)~='function' then return end
 if type(hash)~='function' or type(schedule)~='function' or type(current)~='function'
  or not current_ok(current) or type(sink)~='table' or type(sink.begin)~='function'
  or type(sink.append)~='function' or type(sink.read)~='function'
  or type(sink.discard)~='function' or type(sink.seal)~='function' or type(sink.read_manifest)~='function' then
  return done(false,'invalid_product_stage')
 end
 local product,why=Product.reference(source)
 if not product then return done(false,why) end
 if product.status~='ready_for_recipe' or #product.product_samples==0 then return done(false,'upload_first') end
 local selected,index={},{}
 for _,id in ipairs(product.batch_ids) do selected[id]=true end
 for _,batch in ipairs(source.artifacts) do
  if selected[batch.batch_id] then
   local photos={}
   for _,sample in ipairs(batch.samples) do
    if type(sample)~='table' or type(sample.sample_id)~='string' or photos[sample.sample_id] then
     return done(false,'invalid_product_record')
    end
    photos[sample.sample_id]=sample
   end
   index[batch.batch_id]=photos
  end
 end
 local ok,token=pcall(sink.begin)
 if not ok or token==nil or token==false then return done(false,'stage_unavailable') end
 local finished,queued,ordinal=false,false,1
 local manifest={schema_version=1,contract_id='HIST-05',delivery_format='gsa_bundle_v1',
  source='private_reference_derivative_stage',full_texture_persisted=false,
  batch_ids=product.batch_ids,sample_records={}}
 local function finish(success,value)
  if finished then return end
  finished=true
  if not success then
   local discarded,cleared=pcall(sink.discard,token)
   if not discarded or cleared~=true then value='staged_derivative_cleanup_failed' end
  end
  done(success,value)
 end
 local function check()return not finished and current_ok(current) end
 local tick
 local function wake()
  if finished or queued then return end
  queued=true
  local ran=false
  local queued_ok=pcall(schedule,function()
   if ran then return end
   ran=true;queued=false;tick()
  end)
  if not queued_ok then finish(false,'stage_schedule_failed') end
 end
 tick=function()
  if not check() then return finish(false,'product_selection_changed') end
  local item=product.product_samples[ordinal]
  if not item then
   local bytes=J.encode(manifest)
   local hashed,sha=pcall(hash,bytes)
   if not hashed or not digest(sha) then return finish(false,'invalid_manifest_digest') end
   if not check() then return finish(false,'product_selection_changed') end
   -- Seal an isolated staging candidate only; no store publication.
   local sealed,ack=pcall(sink.seal,token,bytes,sha)
   if not sealed or ack~=true then return finish(false,'stage_seal_failed') end
   if not check() then return finish(false,'product_selection_changed') end
   local read,receipt=pcall(sink.read_manifest,token)
   if not read or type(receipt)~='table' or receipt.bytes~=bytes or receipt.sha256~=sha then
    return finish(false,'unverified_stage_manifest')
   end
   if not check() then return finish(false,'product_selection_changed') end
   return finish(true,{stage=token,manifest=manifest,manifest_sha256=sha})
  end
  local sample=index[item.batch_id] and index[item.batch_id][item.sample_id]
  if not sample then return finish(false,'missing_selected_photo') end
  local confirmed=product.confirmed_masks_by_sample_id[item.sample_id] or {}
  local row,reason=Photo.prepare(sample,source.mode,confirmed,hash)
  if not row then return finish(false,reason) end
  if not check() then return finish(false,'product_selection_changed') end
  local wrote,ack=pcall(sink.append,token,ordinal,row)
  if not wrote or ack~=true then return finish(false,'stage_write_failed') end
  if not check() then return finish(false,'product_selection_changed') end
  local read,returned=pcall(sink.read,token,ordinal)
  if not read or not Photo.verify(returned,sample,source.mode,confirmed,hash) then
   return finish(false,'unverified_stage_record')
  end
  if not check() then return finish(false,'product_selection_changed') end
  manifest.sample_records[ordinal]={sample_id=item.sample_id,batch_id=item.batch_id,sha256=row.sha256}
  ordinal=ordinal+1;wake()
 end
 wake()
end
return M
