-- Server-private storage for a sealed HIST-11 package. No Office reads,
-- campaign receipt, command, or player-facing release here.
local Store={}
GSA.finale_chunk_staging=Store
local Chunks,J=assert(GSA.finale_sector_chunks),assert(GSA.codec)
local DB=':/gsa-hist11-staging-v1.sqlite'
local create_packages=[[
CREATE TABLE IF NOT EXISTS staged_packages (
 scope TEXT NOT NULL, batch TEXT NOT NULL, digest TEXT NOT NULL,
 PRIMARY KEY(scope,batch)
)]]
local create_chunks=[[
CREATE TABLE IF NOT EXISTS staged_chunks (
 scope TEXT NOT NULL, batch TEXT NOT NULL, ordinal INTEGER NOT NULL, payload TEXT NOT NULL,
 PRIMARY KEY(scope,batch,ordinal)
)]]
local create_publications=[[
CREATE TABLE IF NOT EXISTS published_packages (
 scope TEXT NOT NULL, batch TEXT NOT NULL, digest TEXT NOT NULL,
 body TEXT NOT NULL, stored_at REAL NOT NULL, PRIMARY KEY(scope,batch)
)]]
-- Office consumes protected batches in the original custody store's
-- registration order, not in transfer/commit order. Keep the first trusted
-- registration separate from both the durable seal and campaign proof.
local create_registrations=[[
CREATE TABLE IF NOT EXISTS registered_batches (
 scope TEXT NOT NULL, batch TEXT COLLATE BINARY NOT NULL, registered_at REAL NOT NULL,
 PRIMARY KEY(scope,batch)
)]]
local create_registration_order=[[
CREATE INDEX IF NOT EXISTS registered_batches_order
ON registered_batches(scope,registered_at,batch)
]]
local remember_registration=[[
INSERT OR IGNORE INTO registered_batches(scope,batch,registered_at) VALUES (?,?,?)
]]
local registration=[[
SELECT registered_at FROM registered_batches WHERE scope=? AND batch=?
]]
local next_registered_publication=[[
SELECT r.batch,r.registered_at,p.digest,p.stored_at FROM registered_batches r
JOIN published_packages p ON p.scope=r.scope AND p.batch=r.batch
WHERE r.scope=? AND (r.registered_at,r.batch)>(?,?)
ORDER BY r.registered_at,r.batch LIMIT 1
]]
-- Registration and publication are insert-once. Advance the indexed
-- scope revision in the same SQLite statement that creates either row.
-- A duplicate receipt does not advance it; foreign scopes are independent.
local create_office_revision=[[
CREATE TABLE IF NOT EXISTS office_revision (
 scope TEXT PRIMARY KEY, generation INTEGER NOT NULL
)]]
local trigger_registration_revision=[[
CREATE TRIGGER IF NOT EXISTS office_registration_revision AFTER INSERT ON registered_batches
BEGIN
 INSERT INTO office_revision(scope,generation) VALUES(NEW.scope,1)
 ON CONFLICT(scope) DO UPDATE SET generation=generation+1;
END
]]
local trigger_publication_revision=[[
CREATE TRIGGER IF NOT EXISTS office_publication_revision AFTER INSERT ON published_packages
BEGIN
 INSERT INTO office_revision(scope,generation) VALUES(NEW.scope,1)
 ON CONFLICT(scope) DO UPDATE SET generation=generation+1;
END
]]
-- On the first page reject legacy gaps rather than silently drop those
-- durable rows. Later pages recheck the same generation, not the full gap
-- scan; any new registration or publication invalidates an old cursor.
local next_office_snapshot=[[
WITH scope_key(scope,first_page) AS (VALUES (?,?)),
 revision AS (
  SELECT COALESCE(v.generation,0) AS generation,
    CASE WHEN s.first_page=1 THEN EXISTS (
      SELECT 1 FROM published_packages p
      LEFT JOIN registered_batches r ON r.scope=p.scope AND r.batch=p.batch
      WHERE p.scope=s.scope AND r.batch IS NULL
    ) ELSE 0 END AS registration_gap
  FROM scope_key s LEFT JOIN office_revision v ON v.scope=s.scope
 ),
 candidate AS (
  SELECT r.batch,r.registered_at,p.digest,p.stored_at FROM registered_batches r
  CROSS JOIN published_packages p
  WHERE r.scope=(SELECT scope FROM scope_key) AND p.scope=r.scope AND p.batch=r.batch
  AND (r.registered_at,r.batch)>(?,?)
  ORDER BY r.registered_at,r.batch LIMIT 1
 )
SELECT revision.*,candidate.batch,candidate.registered_at,candidate.digest,candidate.stored_at
FROM revision LEFT JOIN candidate ON 1=1
]]
-- Recheck a fully scanned scope after the bounded Office worker finishes.
-- A late registration/publication must invalidate the earlier selection.
local read_office_revision=[[
WITH scope_key(scope) AS (VALUES (?))
SELECT COALESCE(v.generation,0) AS generation, EXISTS (
 SELECT 1 FROM published_packages p
 LEFT JOIN registered_batches r ON r.scope=p.scope AND r.batch=p.batch
 WHERE p.scope=s.scope AND r.batch IS NULL
) AS registration_gap
FROM scope_key s LEFT JOIN office_revision v ON v.scope=s.scope
]]
local reserve=[[
INSERT OR IGNORE INTO staged_packages(scope,batch,digest) VALUES (?,?,?)
]]
local reserved=[[
SELECT digest FROM staged_packages WHERE scope=? AND batch=?
]]
local stage=[[
INSERT OR IGNORE INTO staged_chunks(scope,batch,ordinal,payload)
SELECT ?,?,?,?
WHERE EXISTS (SELECT 1 FROM staged_packages WHERE scope=? AND batch=? AND digest=?)
]]
local staged=[[
SELECT c.payload FROM staged_chunks c
JOIN staged_packages p ON p.scope=c.scope AND p.batch=c.batch
WHERE c.scope=? AND c.batch=? AND c.ordinal=? AND p.digest=?
]]

local staged_for_office=[[
SELECT c.payload FROM staged_chunks c
JOIN staged_packages p ON p.scope=c.scope AND p.batch=c.batch
WHERE c.scope=? AND c.batch=? AND c.ordinal=? AND p.digest=?
AND LENGTH(CAST(c.payload AS BLOB)) BETWEEN 1 AND 32768
]]

local publish=[[
INSERT OR IGNORE INTO published_packages(scope,batch,digest,body,stored_at)
SELECT ?,?,?,?,?
WHERE EXISTS (SELECT 1 FROM staged_packages WHERE scope=? AND batch=? AND digest=?)
AND (SELECT COUNT(*) FROM staged_chunks WHERE scope=? AND batch=?)=?
]]
local published=[[
SELECT digest,body,stored_at FROM published_packages WHERE scope=? AND batch=?
]]

local function query(db,done,sql,...)
    if not dbQuery(function(handle)
        local rows,affected=dbPoll(handle,0)
        if type(rows)~='table' then return done(false) end
        return done(true,rows,affected)
    end,{},db,sql,...) then done(false) end
end

local function sha(bytes)
    return hash('sha256',bytes)
end

local function key(id)
    return type(id)=='string' and #id>=1 and #id<=96 and id:match('^[%w_-]+$')~=nil
end

local function begin(db,career,receipt,expected,done)
    if not key(career) then return done(false,'invalid_career') end
    local verify,reason=Chunks.verifier(receipt,expected,sha)
    if not verify then return done(false,reason) end
    local scope,id,digest=career..'/'..expected.assignment_id,expected.id,expected.sha256
    local chunk_count=#receipt.manifest.chunks
    query(db,function(ok)
        if not ok then return done(false,'database') end
        query(db,function(read,rows)
            if not read then return done(false,'database') end
            if not rows[1] or rows[1].digest~=digest then return done(false,'different_package') end
            local active,closed=false,false
            return done(true,{
                push=function(ordinal,bytes,reply)
                    if closed then return reply(false,'closed') end
                    if active then return reply(false,'busy') end
                    local valid,error_name=verify.push(ordinal,bytes)
                    if not valid then closed=true; return reply(false,error_name) end
                    active=true
                    local function acknowledge(accepted)
                        active=false
                        if not accepted then closed=true; return reply(false,'stage_unverified') end
                        return reply(true)
                    end
                    query(db,function(wrote,_,affected)
                        if not wrote then return acknowledge(false) end
                        if affected==1 then return acknowledge(true) end
                        -- Idempotent restart requires exact prior bytes,
                        -- not just the same ordinal or an ignored INSERT.
                        query(db,function(found,result)
                            acknowledge(found and result[1]~=nil and result[1].payload==bytes)
                        end,staged,scope,id,ordinal,digest)
                    end,stage,scope,id,ordinal,bytes,scope,id,digest)
                end,
                finish=function()
                    if active then return nil,'busy' end
                    if closed then return nil,'closed' end
                    closed=true
                    local verified,error_name=verify.finish()
                    if not verified then return nil,error_name end
                    -- Internal progress only: there is no published
                    -- package or permission to clear the onboard buffer.
                    return {id=id,assignment_id=verified.assignment_id,sector=verified.sector,
                        sha256=digest,staged_chunks=chunk_count}
                end,
            })
        end,reserved,scope,id)
    end,reserve,scope,id,digest)
end

local function timestamp(t)
    return type(t)=='number' and t>=0 and t<math.huge
end

-- Verify the persisted bytes, not a writer's provisional success flags.
-- Rows are insert-once; the final statement also checks the exact count.
-- A stale callback cannot report success. If it races the private marker
-- insert, the next current attempt may retrieve that same stored instant.
local function publish_durable(db,career,receipt,expected,stored_at,current,done)
    if not key(career) or not timestamp(stored_at) or type(current)~='function' then
        return done(nil,'invalid_publication')
    end
    local verify,reason=Chunks.verifier(receipt,expected,sha)
    if not verify then return done(nil,reason) end
    if not current() then return done(nil,'stale_lease') end
    local id,digest=expected.id,expected.sha256
    local scope=career..'/'..expected.assignment_id
    local body,count=J.encode(receipt.manifest),#receipt.manifest.chunks

    local function certify_stored(checked)
        query(db,function(ok,rows)
            if not ok then return done(nil,'database') end
            if not current() then return done(nil,'stale_lease') end
            local row=rows[1]
            if not row or row.digest~=digest or row.body~=body or not timestamp(row.stored_at) then
                return done(nil,'publication_unverified')
            end
            checked.durable=true
            checked.stored_at=row.stored_at
            done(checked)
        end,published,scope,id)
    end
    local function verify_row(i)
        if not current() then return done(nil,'stale_lease') end
        if i>count then
            local checked,error_name=verify.finish()
            if not checked then return done(nil,error_name) end
            query(db,function(ok)
                if not ok then return done(nil,'database') end
                if not current() then return done(nil,'stale_lease') end
                certify_stored(checked)
            end,publish,scope,id,digest,body,stored_at,scope,id,digest,scope,id,count)
            return
        end
        query(db,function(ok,rows)
            if not ok then return done(nil,'database') end
            if not current() then return done(nil,'stale_lease') end
            if not rows[1] then return done(nil,'missing_chunk') end
            local valid,error_name=verify.push(i,rows[1].payload)
            if not valid then return done(nil,error_name) end
            verify_row(i+1)
        end,staged,scope,id,i,digest)
    end
    verify_row(1)
end

-- An independent reader for campaign storage confirmation, bound to the
-- requesting account's scope and the already sealed batch identity. This
-- does not load Office evidence, publish data, or change player state.
local function read_durable(db,career,expected,current,done,open_stream)
    if not key(career) or type(expected)~='table' or not key(expected.assignment_id)
            or not key(expected.id) or type(current)~='function' then return done(nil,'invalid_lookup') end
    if not current() then return done(nil,'stale_lease') end
    -- Only copy bounded scalar inputs; the live caller can change while
    -- SQLite is in flight. A later async reply must never retarget a row.
    local identity={assignment_id=expected.assignment_id,id=expected.id,sector=expected.sector,
        sha256=expected.sha256,return_count=expected.return_count,slice_count=expected.slice_count,
        storage_units=expected.storage_units}
    if type(identity.sha256)~='string' or #identity.sha256~=64 or identity.sha256:find('[^0-9a-f]') then
        return done(nil,'invalid_lookup')
    end
    local scope=career..'/'..identity.assignment_id
    query(db,function(ok,rows)
        if not ok then return done(nil,'database') end
        if not current() then return done(nil,'stale_lease') end
        local row=rows[1]
        if not row then return done(nil,'missing_package') end
        if not timestamp(row.stored_at) or type(row.body)~='string' or #row.body>196608
                or row.digest~=identity.sha256 then return done(nil,'publication_unverified') end
        local decoded,m=pcall(J.decode,row.body)
        local verify=decoded and Chunks.verifier({manifest=m,sha256=row.digest},identity,sha)
        if not verify or J.encode(m)~=row.body then return done(nil,'publication_unverified') end
        identity.frame_count=m.frame_count
        identity.stored_at=row.stored_at
        identity.durable=true
        if not open_stream then return done(identity) end
        local next_ordinal,busy,closed,count=1,false,false,#m.chunks
        local batch,digest=identity.id,identity.sha256
        return done({
            current=current, -- Recheck during replay too, including after EOF.
            -- One bounded read in flight. Bytes are provisional until
            -- the final ordered digest check succeeds.
            read_next=function(reply)
                if closed then return reply(nil,'closed') end
                if busy then return reply(nil,'busy') end
                if not current() then closed=true; return reply(nil,'selection_changed') end
                local ordinal=next_ordinal
                if ordinal>count then
                    closed=true
                    local result,reason=verify.finish()
                    return reply(result and {complete=true} or nil,reason)
                end
                busy=true
                query(db,function(read,records)
                    busy=false
                    if not current() then closed=true; return reply(nil,'selection_changed') end
                    if not read then closed=true; return reply(nil,'database') end
                    local record=records[1]
                    local valid,reason=verify.push(ordinal,record and record.payload)
                    if not valid then closed=true; return reply(nil,reason) end
                    next_ordinal=ordinal+1
                    return reply({ordinal=ordinal,bytes=record.payload})
                end,staged_for_office,scope,batch,ordinal,digest)
            end,
        })
    end,published,scope,identity.id)
end

-- These are server-only primitives for the future assignment host.
-- Listing one durable row never grants Office access: the independent
-- account marker, selection revision, and storage proof are still required.
local function register_batch(db,career,assignment,id,registered_at,current,done)
    if not key(career) or not key(assignment) or not key(id) or not timestamp(registered_at)
            or type(current)~='function' then return done(nil,'invalid_registration') end
    if current()~=true then return done(nil,'selection_changed') end
    local scope=career..'/'..assignment
    query(db,function(ok)
        if current()~=true then return done(nil,'selection_changed') end
        if not ok then return done(nil,'database') end
        query(db,function(read,rows)
            if current()~=true then return done(nil,'selection_changed') end
            if not read then return done(nil,'database') end
            if not rows[1] or rows[1].registered_at~=registered_at then
                return done(nil,'different_registration')
            end
            return done(true)
        end,registration,scope,id)
    end,remember_registration,scope,id,registered_at)
end

local function read_next_registration(db,career,assignment,cursor,current,done)
    if not key(career) or not key(assignment) or type(current)~='function'
            or (cursor~=nil and (type(cursor)~='table' or not timestamp(cursor.registered_at)
                or not key(cursor.batch))) then return done(nil,'invalid_registration_cursor') end
    if current()~=true then return done(nil,'selection_changed') end
    local t,id=-1,''
    if cursor then t,id=cursor.registered_at,cursor.batch end
    query(db,function(ok,rows)
        if current()~=true then return done(nil,'selection_changed') end
        if not ok then return done(nil,'database') end
        if not rows[1] then return done({complete=true}) end
        local row=rows[1]
        if not key(row.batch) or not timestamp(row.registered_at) or not timestamp(row.stored_at)
                or type(row.digest)~='string' or #row.digest~=64 or row.digest:find('[^0-9a-f]') then
            return done(nil,'invalid_registered_publication')
        end
        return done({batch=row.batch,registered_at=row.registered_at,stored_at=row.stored_at,sha256=row.digest})
    end,next_registered_publication,career..'/'..assignment,t,id)
end

-- A caller can traverse a complete set of durable candidates only if
-- every row is registered and the same insert-only generation still
-- exists on each read. This is not proof that any row is protected.
local function snapshot(db,career,assignment,cursor,current,done)
    if not key(career) or not key(assignment) or type(current)~='function'
            or (cursor~=nil and (type(cursor)~='table' or type(cursor.revision)~='string'
                or #cursor.revision>32 or not timestamp(cursor.registered_at) or not key(cursor.batch))) then
        return done(nil,'invalid_registration_cursor')
    end
    if current()~=true then return done(nil,'selection_changed') end
    local t,id,previous=-1,'',nil
    if cursor then t,id,previous=cursor.registered_at,cursor.batch,cursor.revision end
    query(db,function(ok,rows)
        if current()~=true then return done(nil,'selection_changed') end
        if not ok then return done(nil,'database') end
        local row=rows[1]
        if not row or not timestamp(row.generation) or row.generation%1~=0 or row.generation>9007199254740991
                or (row.registration_gap~=0 and row.registration_gap~=1) then
            return done(nil,'invalid_snapshot')
        end
        local revision=string.format('%.0f',row.generation)
        if previous and previous~=revision then return done(nil,'selection_changed') end
        if row.registration_gap==1 then return done(nil,'registration_gap') end
        if row.batch==nil or row.batch==false then return done({complete=true,revision=revision}) end
        if not key(row.batch) or not timestamp(row.registered_at) or not timestamp(row.stored_at)
                or type(row.digest)~='string' or #row.digest~=64 or row.digest:find('[^0-9a-f]') then
            return done(nil,'invalid_registered_publication')
        end
        return done({batch=row.batch,registered_at=row.registered_at,stored_at=row.stored_at,
            sha256=row.digest,revision=revision})
    end,next_office_snapshot,career..'/'..assignment,cursor and 0 or 1,t,id)
end

-- Private readback, not a receipt or an authorization to deliver. Use
-- this after a long Office worker to reject a late same-scope insertion.
local function verify_revision(db,career,assignment,revision,current,done)
    if not key(career) or not key(assignment) or type(revision)~='string'
            or #revision<1 or #revision>16 or revision:find('[^0-9]')
            or (#revision>1 and revision:sub(1,1)=='0') or type(current)~='function' then
        return done(nil,'invalid_revision')
    end
    if current()~=true then return done(nil,'selection_changed') end
    query(db,function(ok,rows)
        if current()~=true then return done(nil,'selection_changed') end
        if not ok then return done(nil,'database') end
        local row=rows[1]
        if #rows~=1 or not row or not timestamp(row.generation) or row.generation%1~=0
                or row.generation>9007199254740991
                or (row.registration_gap~=0 and row.registration_gap~=1) then
            return done(nil,'invalid_snapshot')
        end
        if row.registration_gap==1 then return done(nil,'registration_gap') end
        if string.format('%.0f',row.generation)~=revision then return done(nil,'selection_changed') end
        return done(true)
    end,read_office_revision,career..'/'..assignment)
end

function Store.open(done)
    local db=dbConnect('sqlite',DB,'','','share=0;batch=0;log=0')
    if not db then return done(false) end
    local schema={create_packages,create_chunks,create_publications,create_registrations,
        create_registration_order,create_office_revision,trigger_registration_revision,trigger_publication_revision}
    local function setup(index)
        if index>#schema then
            return done(true,function(...) return begin(db,...) end,db,
                function(...) return publish_durable(db,...) end,
                function(...) return read_durable(db,...) end,
                function(career,expected,current,reply)
                    return read_durable(db,career,expected,current,reply,true)
                end,{
                    remember=function(...) return register_batch(db,...) end,
                    next=function(...) return read_next_registration(db,...) end,
                    snapshot=function(...) return snapshot(db,...) end,
                    verify_revision=function(...) return verify_revision(db,...) end,
                })
        end
        return query(db,function(ok)
            if not ok then destroyElement(db); return done(false) end
            return setup(index+1)
        end,schema[index])
    end
    return setup(1)
end
