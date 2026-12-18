-- Private staging for a sealed HIST-11 package. No Office reads, commit
-- marker, campaign receipt, command, or player-facing release here.
local Store={}
GSA.finale_chunk_staging=Store
local Chunks=assert(GSA.finale_sector_chunks)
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

function Store.open(done)
    local db=dbConnect('sqlite',DB,'','','share=0;batch=0;log=0')
    if not db then return done(false) end
    query(db,function(first)
        if not first then destroyElement(db); return done(false) end
        query(db,function(second)
            if not second then destroyElement(db); return done(false) end
            done(true,function(...) return begin(db,...) end,db)
        end,create_chunks)
    end,create_packages)
end
