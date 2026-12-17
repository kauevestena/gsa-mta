-- Native SQLite boundary for prepared HIST-07 chunks. Plain server Lua;
-- never registers a command/event or marks a campaign batch by itself.
-- Every row is scoped to a career and one HIST-07 assignment.
local Store={}
GSA.viaduct_chunk_store=Store
local Chunks=GSA.viaduct_chunks
local J=GSA.codec
local DB=':/gsa-hist07-chunks-v1.sqlite'
local create_chunks=[[
CREATE TABLE IF NOT EXISTS raw_chunks (
 scope TEXT NOT NULL, batch TEXT NOT NULL, ordinal INTEGER NOT NULL,
 payload TEXT NOT NULL, digest TEXT NOT NULL, octets INTEGER NOT NULL,
 PRIMARY KEY(scope,batch,ordinal)
)]]
local create_manifest=[[
CREATE TABLE IF NOT EXISTS committed_batches (
 scope TEXT NOT NULL, batch TEXT NOT NULL, body TEXT NOT NULL,
 digest TEXT NOT NULL, saved_at REAL NOT NULL,
 PRIMARY KEY(scope,batch)
)]]
local stage=[[
INSERT OR IGNORE INTO raw_chunks(scope,batch,ordinal,payload,digest,octets)
SELECT ?,?,?,?,?,?
WHERE NOT EXISTS (SELECT 1 FROM committed_batches WHERE scope=? AND batch=?) ]]
local staged_entry=[[
SELECT digest,octets,payload FROM raw_chunks WHERE scope=? AND batch=? AND ordinal=? ]]
local inspect=[[
SELECT ordinal,digest,octets FROM raw_chunks WHERE scope=? AND batch=? ORDER BY ordinal ]]
local visible_manifest=[[
SELECT body,digest,saved_at FROM committed_batches WHERE scope=? AND batch=? ]]
local mark=[[
INSERT OR IGNORE INTO committed_batches(scope,batch,body,digest,saved_at)
SELECT ?,?,?,?,?
WHERE (SELECT COUNT(*) FROM raw_chunks WHERE scope=? AND batch=?)=? ]]
local visible_chunk=[[
SELECT r.payload,r.digest FROM raw_chunks r
JOIN committed_batches p ON r.scope=p.scope AND r.batch=p.batch
WHERE r.scope=? AND r.batch=? AND r.ordinal=? AND p.digest=? ]]

local function query(db, done, sql, ...)
    if not dbQuery(function(handle)
        local rows,affected=dbPoll(handle,0)
        if type(rows)~='table' then return done(false) end
        return done(true,rows,affected)
    end,{},db,sql,...) then done(false) end
end
local function sha(bytes) return hash('sha256',bytes) end
local function key(id)
    return type(id)=='string' and #id>0 and #id<=96 and id:match('^[%w_-]+$')
end
local function clock(t) return type(t)=='number' and t==t and t>=0 and t<math.huge end
local function stage_valid(c)
    return type(c)=='table' and type(c.bytes)=='string' and #c.bytes>0 and #c.bytes<=Chunks.max_chunk_bytes
        and Chunks.chunk_ordinal(c.ordinal)
        and type(c.sha256)=='string' and #c.sha256==64 and sha(c.bytes)==c.sha256
end
local function decode_manifest(row,assignment)
    if not row or type(row.body)~='string' or #row.body>196608 or not clock(row.saved_at) then return nil end
    local parsed,m=pcall(J.decode,row.body)
    if not parsed then return nil end
    local value={manifest=m,sha256=row.digest,saved_at=row.saved_at}
    return Chunks.check_manifest(value,assignment,sha) and J.encode(m)==row.body and value or nil
end

local function bind(db,career,assignment)
    if not key(career) or not key(assignment) then return nil end
    -- The delimiter cannot appear in either input.
    local scope=career..'/'..assignment
    local batch={}
    function batch.stage(id,c,done)
        if not key(id) or not stage_valid(c) then return done(false) end
        local ordinal,bytes,digest=c.ordinal,c.bytes,c.sha256
        query(db,function(ok,_,affected)
            if not ok then return done(false) end
            if affected==1 then return done(true) end
            query(db,function(read,rows)
                local existing=read and rows[1]
                done(existing~=nil and existing~=false and existing.digest==digest
                    and existing.octets==#bytes and existing.payload==bytes)
            end,staged_entry,scope,id,ordinal)
        end,stage,scope,id,ordinal,bytes,digest,#bytes,scope,id)
    end
    function batch.read(id,done)
        if not key(id) then return done(false) end
        query(db,function(ok,rows)
            if not ok then return done(false) end
            if rows[1]==nil then return done(true,nil) end
            local c=decode_manifest(rows[1],assignment)
            if not c or c.manifest.id~=id then return done(false) end
            done(true,c)
        end,visible_manifest,scope,id)
    end
    function batch.commit(receipt,t,still_valid,done)
        if not clock(t) or type(still_valid)~='function' or not Chunks.check_manifest(receipt,assignment,sha) then
            return done(false)
        end
        local m=receipt.manifest
        if not key(m.id) or not still_valid() then return done(false) end
        -- Snapshot only small metadata; caller must not change the pending
        -- lease/identity. Chunk rows are insert-once and checked in order.
        local body=J.encode(m)
        local snapshot=J.decode(body)
        local id,digest=snapshot.id,receipt.sha256
        query(db,function(ok,rows)
            if not ok or #rows~=#snapshot.chunks or not still_valid() then return done(false) end
            for i,c in ipairs(snapshot.chunks) do
                if rows[i].ordinal~=i or rows[i].digest~=c.sha256 or rows[i].octets~=c.bytes then return done(false) end
            end
            query(db,function(wrote)
                if not wrote then return done(false) end
                batch.read(id,function(read,result)
                    done(read and result~=nil and result.sha256==digest,result)
                end)
            end,mark,scope,id,body,digest,t,scope,id,#rows)
        end,inspect,scope,id)
    end
    function batch.read_chunk(receipt,i,done)
        if type(receipt)~='table' or type(receipt.manifest)~='table' or not key(receipt.manifest.id)
            or receipt.manifest.kind~='gsa-mta-hist07-chunks/1' or receipt.manifest.contract~='HIST-07'
            or receipt.manifest.assignment_id~=assignment or type(receipt.sha256)~='string'
            or #receipt.sha256~=64 or receipt.sha256:find('[^0-9a-f]') or not Chunks.chunk_ordinal(i) then
            return done(false)
        end
        local digest=receipt.sha256
        local m=receipt.manifest
        local c=type(m.chunks)=='table' and m.chunks[i]
        if type(c)~='table' then return done(false) end
        -- Callers obtain the checked receipt once through read/commit;
        -- the join binds this ordinal to that exact persisted manifest.
        -- Snapshot the entry before the callback.
        local expected,size=c.sha256,c.bytes
        query(db,function(ok,rows)
            local row=ok and rows[1]
            if not row or type(row.payload)~='string' or #row.payload~=size
                or row.digest~=expected or sha(row.payload)~=expected then return done(false) end
            done(true,row.payload)
        end,visible_chunk,scope,m.id,i,digest)
    end
    return batch
end

function Store.open(done)
    local db=dbConnect('sqlite',DB,'','','share=0;batch=0;log=0')
    if not db then return done(false) end
    query(db,function(ok)
        if not ok then destroyElement(db); return done(false) end
        query(db,function(good)
            if not good then destroyElement(db); return done(false) end
            done(true,function(career,assignment) return bind(db,career,assignment) end,db)
        end,create_manifest)
    end,create_chunks)
end
