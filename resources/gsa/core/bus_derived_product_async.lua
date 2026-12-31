-- Async private stage controller for the server's callback SQLite adapter.
-- Detached verified source only; a successful result is still private,
-- never a published survey product or campaign acceptance.
local M={}
GSA.bus_derived_product_async=M
local J,Product,Photo=GSA.codec,GSA.bus_photo_office_product,GSA.bus_derived_photo_format
local unpack_args=table.unpack or unpack
local function current_ok(fn)local ok,v=pcall(fn);return ok and v==true end
local function digest(v)return type(v)=='string' and #v==64 and not v:find('[^0-9a-f]') end
local function id(v)return type(v)=='string' and #v>0 and #v<=96 and not not v:match('^[%w_-]+$') end

function M.start(source,hash,schedule,current,store,stage_id,done)
 if type(done)~='function' then return end
 if type(hash)~='function' or type(schedule)~='function' or type(current)~='function'
  or not current_ok(current) or type(store)~='table' or not id(stage_id) then
  return done(false,'invalid_product_stage')
 end
 for _,name in ipairs({'begin','append','read','discard','seal','read_manifest'}) do
  if type(store[name])~='function' then return done(false,'invalid_product_stage') end
 end
 local product,why=Product.reference(source)
 if not product then return done(false,why) end
 if product.status~='ready_for_recipe' or #product.product_samples==0 then return done(false,'upload_first') end
 if #product.product_samples>100000 then return done(false,'stage_capacity') end
 local selected,index={},{}
 for _,batch_id in ipairs(product.batch_ids) do selected[batch_id]=true end
 for _,batch in ipairs(source.artifacts) do
  if selected[batch.batch_id] then
   local photos={}
   for _,sample in ipairs(batch.samples) do
    if type(sample)~='table' or not id(sample.sample_id) or photos[sample.sample_id] then
     return done(false,'invalid_product_record')
    end
    photos[sample.sample_id]=sample
   end
   index[batch.batch_id]=photos
  end
 end
 local ordinal,finished,owned=1,false,false
 local manifest={schema_version=1,contract_id='HIST-05',delivery_format='gsa_bundle_v1',
  source='private_reference_derivative_stage',full_texture_persisted=false,
  batch_ids=product.batch_ids,sample_records={}}
 -- Guard callback cardinality even against a malformed adapter. The
 -- callback remains authoritative; a synchronous exception is a failure.
 local finish
 local function call(name,args,cb)
  local delivered=false
  local function once(...)
   if delivered then return end
   delivered=true
   local ok=pcall(cb,...)
   if not ok and not finished then finish(false,'stage_callback_failed') end
  end
  args[#args+1]=once
  local ok=pcall(store[name],unpack_args(args))
  if not ok then once(false) end
 end
 finish=function(ok,value)
  if finished then return end
  finished=true
  if not ok and owned then
   return call('discard',{stage_id},function(cleared)
    done(false,cleared==true and value or 'staged_derivative_cleanup_failed')
   end)
  end
  done(ok,value)
 end
 local function check()
  if finished then return false end
  if not current_ok(current) then finish(false,'product_selection_changed');return false end
  return true
 end
 local tick
 local function wake()
  if not check() then return end
  local ran=false
  local ok=pcall(schedule,function()
   if ran then return end
   ran=true
   local tick_ok=pcall(tick)
   if not tick_ok and not finished then finish(false,'stage_callback_failed') end
  end)
  if not ok and not ran then finish(false,'stage_schedule_failed') end
 end
 tick=function()
  if not check() then return end
  local item=product.product_samples[ordinal]
  if not item then
   local bytes=J.encode(manifest)
   local hashed,sha=pcall(hash,bytes)
   if not hashed or not digest(sha) then return finish(false,'invalid_manifest_digest') end
   if not check() then return end
   return call('seal',{stage_id,bytes,sha,#manifest.sample_records},function(sealed)
    if not check() then return end
    if sealed~=true then return finish(false,'stage_seal_failed') end
    call('read_manifest',{stage_id},function(read,receipt)
     if not check() then return end
     if read~=true or type(receipt)~='table' or receipt.bytes~=bytes or receipt.sha256~=sha then
      return finish(false,'unverified_stage_manifest')
     end
     finish(true,{stage=stage_id,manifest=manifest,manifest_sha256=sha})
    end)
   end)
  end
  local sample=index[item.batch_id] and index[item.batch_id][item.sample_id]
  if not sample then return finish(false,'missing_selected_photo') end
  local confirms=product.confirmed_masks_by_sample_id[item.sample_id] or {}
  local row,reason=Photo.prepare(sample,source.mode,confirms,hash)
  if not row then return finish(false,reason) end
  if not check() then return end
  call('append',{stage_id,ordinal,row},function(wrote)
   if not check() then return end
   if wrote~=true then return finish(false,'stage_write_failed') end
   call('read',{stage_id,ordinal},function(read,witness)
    if not check() then return end
    if read~=true or not Photo.verify(witness,sample,source.mode,confirms,hash) then
     return finish(false,'unverified_stage_record')
    end
    if not check() then return end
    manifest.sample_records[ordinal]={sample_id=item.sample_id,batch_id=item.batch_id,sha256=row.sha256}
    ordinal=ordinal+1;wake()
   end)
  end)
 end
 call('begin',{stage_id},function(began)
  -- Never discard a pre-existing stage when admission failed.
  if began~=true then return finish(false,'stage_unavailable') end
  owned=true
  if check() then wake() end
 end)
end
return M
