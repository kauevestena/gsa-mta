-- Private, asynchronous SQLite storage only. No command, publication,
-- campaign mutation, or permission to deliver. The controller owns a
-- unique stage ID and serializes callbacks; callers must verify readback.
local M={}
GSA.bus_derived_stage_store=M
local DB=':/gsa-hist05-private-derivatives-v1.sqlite'
local schema=[[
CREATE TABLE IF NOT EXISTS private_derivatives (
 scope TEXT NOT NULL, stage TEXT NOT NULL, ordinal INTEGER NOT NULL CHECK(ordinal>=0),
 sample TEXT NOT NULL, payload TEXT NOT NULL, digest TEXT NOT NULL,
 PRIMARY KEY(scope,stage,ordinal), UNIQUE(scope,stage,sample)
)]]
local begin_sql=[[
INSERT OR IGNORE INTO private_derivatives(scope,stage,ordinal,sample,payload,digest)
VALUES(?,?,0,'','','')]]
local append_sql=[[
INSERT OR IGNORE INTO private_derivatives(scope,stage,ordinal,sample,payload,digest)
SELECT ?,?,?,?,?,? WHERE EXISTS (
 SELECT 1 FROM private_derivatives WHERE scope=? AND stage=? AND ordinal=0 AND digest=''
) AND (SELECT COUNT(*) FROM private_derivatives WHERE scope=? AND stage=?)=?]]
local read_sql=[[
SELECT 'i:'||sample AS sample_text,'p:'||payload AS payload_text,'h:'||digest AS digest_text
FROM private_derivatives WHERE scope=? AND stage=? AND ordinal=?]]
local seal_sql=[[
UPDATE private_derivatives SET payload=?,digest=? WHERE scope=? AND stage=? AND ordinal=0 AND digest=''
 AND (SELECT COUNT(*) FROM private_derivatives WHERE scope=? AND stage=? AND ordinal>0)=?
 AND (SELECT MAX(ordinal) FROM private_derivatives WHERE scope=? AND stage=?)=?]]
local discard_sql=[[DELETE FROM private_derivatives WHERE scope=? AND stage=?]]
local count_sql=[[SELECT COUNT(*) AS total FROM private_derivatives WHERE scope=? AND stage=?]]
-- Only the reserved ephemeral preview namespace. Purge while no caller
-- has received a bind, before a fresh resource instance can start work.
-- Do not touch other private stages, protected photos or career state.
local sweep_preview_sql=[[DELETE FROM private_derivatives WHERE stage GLOB 'preview-*'
 AND length(stage)=72 AND substr(stage,9) NOT GLOB '*[^0-9a-f]*']]
local count_preview_sql=[[SELECT COUNT(*) AS total FROM private_derivatives WHERE stage GLOB 'preview-*'
 AND length(stage)=72 AND substr(stage,9) NOT GLOB '*[^0-9a-f]*']]
local recovered=false
local recovering=false
local recovery_waiters={}

local function key(v)return type(v)=='string' and #v>0 and #v<=96 and not not v:match('^[%w_-]+$') end
local function ordinal(i)return type(i)=='number' and i>=1 and i<=100000 and i%1==0 end
local function exact(bytes,sha)
 return type(bytes)=='string' and #bytes>0 and #bytes<=20000000 and type(sha)=='string' and #sha==64
  and not sha:find('[^0-9a-f]') and hash('sha256',bytes)==sha
end
local function pref(v,p)return type(v)=='string' and v:sub(1,2)==p and v:sub(3) or nil end
local function query(db,done,sql,...)
 local called=false
 local function finish(...)if not called then called=true;done(...) end end
 if not dbQuery(function(handle)
  if called then return end
  local rows,affected=dbPoll(handle,0)
  if type(rows)~='table' then return finish(false) end
  finish(true,rows,affected)
 end,{},db,sql,...) then finish(false) end
end
local function bind(db,career,assignment)
 if not key(career) or not key(assignment) then return nil end
 local scope=career..'/'..assignment
 local api={}
 function api.scope()return career,assignment end
 function api.begin(id,done)
  if not key(id) then return done(false) end
  query(db,function(ok,_,n)done(ok and n==1)end,begin_sql,scope,id)
 end
 function api.append(id,i,row,done)
  if not key(id) or not ordinal(i) or type(row)~='table' or not key(row.id)
   or not exact(row.bytes,row.sha256) then return done(false) end
  query(db,function(ok,_,n)done(ok and n==1)end,append_sql,
   scope,id,i,row.id,row.bytes,row.sha256,scope,id,scope,id,i)
 end
 local function read(id,i,done)
  query(db,function(ok,rows)
   if not ok or #rows~=1 then return done(false) end
   local r=rows[1]
   if type(r)~='table' then return done(false) end
   local sample,bytes,sha=pref(r.sample_text,'i:'),pref(r.payload_text,'p:'),pref(r.digest_text,'h:')
   if not exact(bytes,sha) or (i==0 and sample~='') or (i~=0 and not key(sample)) then return done(false) end
   done(true,{id=sample,bytes=bytes,sha256=sha})
  end,read_sql,scope,id,i)
 end
 function api.read(id,i,done)
  if not key(id) or not ordinal(i) then return done(false) end
  read(id,i,done)
 end
 function api.seal(id,bytes,sha,n,done)
  if not key(id) or not ordinal(n) or not exact(bytes,sha) then return done(false) end
  query(db,function(ok,_,count)done(ok and count==1)end,seal_sql,
   bytes,sha,scope,id,scope,id,n,scope,id,n)
 end
 function api.read_manifest(id,done)
  if not key(id) then return done(false) end
  read(id,0,done)
 end
 function api.discard(id,done)
  if not key(id) then return done(false) end
  query(db,function(ok)
   if not ok then return done(false) end
   query(db,function(good,rows)
    done(good and #rows==1 and type(rows[1])=='table' and rows[1].total==0)
   end,count_sql,scope,id)
  end,discard_sql,scope,id)
 end
 return api
end
local function deliver(db,done,ok)
 if not ok then destroyElement(db);return done(false) end
 done(true,function(career,assignment)return bind(db,career,assignment)end,db)
end
local function complete_recovery(ok)
 -- Publish readiness before invoking callbacks: reentrant opens cannot
 -- start another sweep once a controller can hold an active stage.
 local success=ok==true
 recovered=success
 recovering=false
 local waiters=recovery_waiters
 recovery_waiters={}
 -- A caller can raise during delivery. Preserve the native error after
 -- notifying all other callers; their independent connections must not
 -- be stranded in a recovery queue which has already been cleared.
 local caught,first_error=false,nil
 for _,w in ipairs(waiters) do
  local delivered,err=pcall(deliver,w.db,w.done,success)
  if not delivered and not caught then caught,first_error=true,err end
 end
 if caught then error(first_error,0) end
end
local function recover_once(db,done)
 if recovered then return deliver(db,done,true) end
 recovery_waiters[#recovery_waiters+1]={db=db,done=done}
 if recovering then return end
 recovering=true
 query(db,function(ok)
  if not ok then return complete_recovery(false) end
  query(db,function(good,rows)
   complete_recovery(good and #rows==1 and type(rows[1])=='table' and rows[1].total==0)
  end,count_preview_sql)
 end,sweep_preview_sql)
end
function M.open(done)
 local db=dbConnect('sqlite',DB,'','','share=0;batch=0;log=0')
 if not db then return done(false) end
 query(db,function(ok)
  if not ok then return deliver(db,done,false) end
  recover_once(db,done)
 end,schema)
end
return M
