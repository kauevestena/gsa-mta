-- Isolated SQLite storage for prepared HIST-05 reference batches.
-- Server callbacks only: does not acquire photos, create a career, mark
-- campaign protection or release the field buffer.
local Store={}
GSA.bus_photo_store=Store
local DB=':/gsa-hist05-photo-batches-v1.sqlite'
local create_payloads=[[
CREATE TABLE IF NOT EXISTS photo_payloads (
 career TEXT NOT NULL, batch TEXT NOT NULL, contract TEXT NOT NULL CHECK(contract='HIST-05'),
 payload TEXT NOT NULL, digest TEXT NOT NULL, octets INTEGER NOT NULL,
 staged_at REAL NOT NULL,
 PRIMARY KEY(career,batch)
)]]
local create_manifest=[[
CREATE TABLE IF NOT EXISTS photo_manifest (
 career TEXT NOT NULL, batch TEXT NOT NULL, contract TEXT NOT NULL CHECK(contract='HIST-05'),
 digest TEXT NOT NULL, saved_at REAL NOT NULL,
 PRIMARY KEY(career,batch)
)]]
local stage=[[
INSERT OR IGNORE INTO photo_payloads(career,batch,contract,payload,digest,octets,staged_at)
SELECT ?,?,?,?,?,?,?
WHERE NOT EXISTS (SELECT 1 FROM photo_manifest WHERE career=? AND batch=?) ]]
local read_payload=[[
SELECT p.contract,'p:'||p.payload AS payload_text,'h:'||p.digest AS digest_text,p.octets,p.staged_at,
 CASE WHEN m.batch IS NULL THEN 0 ELSE 1 END AS manifest_present,
 m.contract AS committed_contract,'h:'||m.digest AS committed_digest_text,m.saved_at AS committed_at
FROM photo_payloads p LEFT JOIN photo_manifest m ON p.career=m.career AND p.batch=m.batch
WHERE p.career=? AND p.batch=? ]]
local mark=[[
INSERT OR IGNORE INTO photo_manifest(career,batch,contract,digest,saved_at)
SELECT career,batch,contract,digest,? FROM photo_payloads
WHERE career=? AND batch=? AND contract='HIST-05'
 AND digest=? AND octets=? AND length(CAST(payload AS BLOB))=octets AND payload=? ]]
local read_manifest=[[
SELECT contract,'h:'||digest AS digest_text,saved_at FROM photo_manifest WHERE career=? AND batch=? ]]
-- Scope includes orphan manifests deliberately. An unregistered or
-- incomplete batch must remain discoverable after a failed transfer.
local assignment_inventory=[[
SELECT 'b:'||batch AS batch_text,MAX(has_payload) AS has_payload,MAX(has_manifest) AS has_manifest
FROM (
 SELECT batch,1 AS has_payload,0 AS has_manifest FROM photo_payloads
 WHERE career=? AND substr(batch,1,?)=?
 UNION ALL
 SELECT batch,0 AS has_payload,1 AS has_manifest FROM photo_manifest
 WHERE career=? AND substr(batch,1,?)=?
)
GROUP BY batch ORDER BY batch LIMIT 4097 ]]
local visible=[[
SELECT 'p:'||p.payload AS payload_text,'h:'||p.digest AS digest_text,p.octets,p.staged_at,m.saved_at FROM photo_payloads p
JOIN photo_manifest m ON p.career=m.career AND p.batch=m.batch
 AND p.contract=m.contract AND p.digest=m.digest
WHERE p.career=? AND p.batch=? AND p.contract='HIST-05' ]]

local function query(db,done,sql,...)
    if not dbQuery(function(handle)
        local rows,affected=dbPoll(handle,0)
        if type(rows)~='table' then return done(false) end
        return done(true,rows,affected)
    end,{},db,sql,...) then done(false) end
end
local function key(v)
    return type(v)=='string' and #v>0 and #v<=96 and not not v:match('^[%w_-]+$')
end
local function clock(t)
    return type(t)=='number' and t==t and t>=0 and t<math.huge
end
local function sha(bytes) return hash('sha256',bytes) end
local function exact(bytes,digest)
    return type(bytes)=='string' and #bytes>0 and type(digest)=='string' and #digest==64
        and not digest:find('[^0-9a-f]') and sha(bytes)==digest
end
-- dbPoll may coerce numeric-looking text to a number. The SQL prefixes
-- retain the byte strings, including all-digit digests or payloads.
local function unprefix(value,prefix)
    if type(value)=='string' and value:sub(1,#prefix)==prefix then return value:sub(#prefix+1) end
end
local function bind(db,career)
    if not key(career) then return nil end
    local api={}
    function api.career_scope() return career end
    -- This is discovery only, not proof of payload, manifest, or campaign
    -- registration. Never truncate the list into a falsely complete view.
    function api.list_assignment(assignment,done)
        if not key(assignment) or #assignment>48 then return done(false) end
        local prefix=tostring(#assignment)..'-'..assignment..'-'
        query(db,function(ok,rows)
            if not ok or #rows>4096 then return done(false) end
            local out,seen={},{}
            for _,r in ipairs(rows) do
                if type(r)~='table' then return done(false) end
                local id=unprefix(r.batch_text,'b:')
                if not key(id) or id:sub(1,#prefix)~=prefix or #id==#prefix
                    or seen[id]
                    or (r.has_payload~=0 and r.has_payload~=1)
                    or (r.has_manifest~=0 and r.has_manifest~=1)
                    or r.has_payload+r.has_manifest==0 then return done(false) end
                out[#out+1]={id=id,has_payload=r.has_payload==1,has_manifest=r.has_manifest==1}
                seen[id]=true
            end
            done(true,out)
        end,assignment_inventory,career,#prefix,prefix,career,#prefix,prefix)
    end
    function api.read(id,done)
        if not key(id) then return done(false) end
        query(db,function(ok,rows)
            if not ok then return done(false) end
            local r=rows[1]
            if not r then return done(true,nil) end
            local bytes,digest=unprefix(r.payload_text,'p:'),unprefix(r.digest_text,'h:')
            if r.contract~='HIST-05' or not exact(bytes,digest) or r.octets~=#bytes
                or not clock(r.staged_at) then return done(false) end
            local row={id=id,contract=r.contract,sha256=digest,bytes=bytes,
                stage='offloading',saved_at_s=r.staged_at,registered_at_s=r.staged_at}
            if r.manifest_present~=0 and r.manifest_present~=1 then return done(false) end
            if r.manifest_present==1 then
                if r.committed_contract~=r.contract or unprefix(r.committed_digest_text,'h:')~=digest or not clock(r.committed_at) then
                    return done(false)
                end
                row.stage,row.saved_at_s='protected',r.committed_at
            end
            done(true,row)
        end,read_payload,career,id)
    end
    function api.stage(row,done)
        if type(row)~='table' or not key(row.id) or row.contract~='HIST-05' or row.stage~='offloading'
            or not exact(row.bytes,row.sha256) or not clock(row.saved_at_s) then return done(false) end
        local id,bytes,digest,time=row.id,row.bytes,row.sha256,row.saved_at_s
        query(db,function(ok)
            if not ok then return done(false) end
            api.read(id,function(read,result)
                done(read and result~=nil and result.sha256==digest and result.bytes==bytes,result)
            end)
        end,stage,career,id,row.contract,bytes,digest,#bytes,time,career,id)
    end
    function api.read_manifest(id,done)
        if not key(id) then return done(false) end
        query(db,function(ok,rows)
            if not ok then return done(false) end
            local r=rows[1]
            if not r then return done(true,nil) end
            local digest=unprefix(r.digest_text,'h:')
            if r.contract~='HIST-05' or not digest or #digest~=64 or digest:find('[^0-9a-f]') or not clock(r.saved_at) then return done(false) end
            done(true,{id=id,contract=r.contract,sha256=digest,committed_at_s=r.saved_at})
        end,read_manifest,career,id)
    end
    function api.commit(id,bytes,digest,time,still_valid,done)
        if not key(id) or not exact(bytes,digest) or not clock(time) or type(still_valid)~='function'
            or not still_valid() then return done(false) end
        query(db,function(ok)
            if not ok then return done(false) end
            api.read(id,function(read,result)
                if not read or not result or result.stage~='protected'
                    or result.sha256~=digest or result.bytes~=bytes then return done(false) end
                api.read_manifest(id,function(good,manifest)
                    done(good and manifest~=nil and manifest.sha256==digest
                        and manifest.committed_at_s==result.saved_at_s,result)
                end)
            end)
        end,mark,time,career,id,digest,#bytes,bytes)
    end
    function api.read_protected(id,done)
        if not key(id) then return done(false) end
        query(db,function(ok,rows)
            if not ok then return done(false) end
            local r=rows[1]
            if not r then return done(true,nil) end
            local bytes,digest=unprefix(r.payload_text,'p:'),unprefix(r.digest_text,'h:')
            if not exact(bytes,digest) or r.octets~=#bytes or not clock(r.saved_at) or not clock(r.staged_at) then return done(false) end
            done(true,{id=id,contract='HIST-05',bytes=bytes,sha256=digest,protected_at_s=r.saved_at,registered_at_s=r.staged_at})
        end,visible,career,id)
    end
    return api
end
function Store.open(done)
    local db=dbConnect('sqlite',DB,'','','share=0;batch=0;log=0')
    if not db then return done(false) end
    query(db,function(ok)
        if not ok then destroyElement(db);return done(false) end
        query(db,function(good)
            if not good then destroyElement(db);return done(false) end
            done(true,function(career) return bind(db,career) end,db)
        end,create_manifest)
    end,create_payloads)
end
