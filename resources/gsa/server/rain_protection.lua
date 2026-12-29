-- Server-only half of HIST-08 custody. An independent account marker is not
-- survey approval. This adapter cannot accept an assignment or expose a command.
local P={}
GSA.rain_protection=P
local C,J=GSA.rain_chunks,GSA.codec

local function id(s)
    return type(s)=='string' and #s>0 and #s<=96 and s:match('^[%w_-]+$')~=nil
end
local function sha(s)
    return type(s)=='string' and #s==64 and not s:find('[^0-9a-f]')
end
local function marker_key(digest,assignment,batch)
    -- Fixed-length key and separate entries avoid rewriting an entire history.
    return 'gsa.story.hist08.protected.v1.'..digest(assignment..'/'..batch)
end
local function valid_receipt(c,assignment,digest)
    return C.check_manifest(c,assignment,digest) and type(c.saved_at)=='number'
        and c.saved_at>=0 and c.saved_at<math.huge
end
local function canonical_marker(assignment,batch,digest)
    return {assignment_id=assignment,id=batch,sha256=digest,stage='protected'}
end
local function active(assignment,a)
    return type(a)=='table' and a.id==assignment and a.contract=='HIST-08'
        and (a.state=='accepted' or a.state=='collecting' or a.state=='rework')
        and a.expired==false
end

-- The assignment getter belongs to server progression. The same player/account
-- and active assignment are required before and after the asynchronous store read.
-- No pad check here: it preceded durable custody and is not needed for a retry.
function P.bind(player,bind_store,current_assignment)
    if type(bind_store)~='function' or type(current_assignment)~='function' then return nil end
    local function account()
        if not isElement(player) or getElementType(player)~='player' then return nil end
        local a=getPlayerAccount(player)
        if a and not isGuestAccount(a) then return a end
    end
    local owner=account()
    if not owner then return nil end
    local career=getAccountName(owner)
    if not id(career) then return nil end
    local function owns(assignment)
        return account()==owner and getAccountName(owner)==career
            and active(assignment,current_assignment(player,owner))
    end
    local function digest(bytes) return hash('sha256',bytes) end
    local function mark(assignment,batch,want,done)
        if not id(assignment) or not id(batch) or not sha(want) or not owns(assignment) then
            return done(nil)
        end
        local store=bind_store(career,assignment)
        if not store then return done(nil) end
        local replied=false
        store.read(batch,function(ok,durable)
            if replied then return end
            replied=true
            if not ok or not owns(assignment) or not valid_receipt(durable,assignment,digest)
                    or durable.manifest.id~=batch or durable.sha256~=want then return done(nil) end
            local marker=canonical_marker(assignment,batch,want)
            local key=marker_key(digest,assignment,batch)
            local expected=J.encode(marker)
            local raw=getAccountData(owner,key)
            if raw~=false and raw~=nil and raw~=expected then return done(nil) end
            if raw~=expected and not setAccountData(owner,key,expected) then return done(nil) end
            if not owns(assignment) or getAccountData(owner,key)~=expected then return done(nil) end
            done(marker)
        end)
    end

    -- Only batches in both the persistent contract record and verified
    -- custody are readable. Consume one chunk at a time in manifest order.
    -- A consumer must finish the stream before treating bytes as evidence.
    local function open_protected(assignment,batch,done)
        if not id(assignment) or not id(batch) or not owns(assignment) then return done(nil) end
        local key=marker_key(digest,assignment,batch)
        local raw=getAccountData(owner,key)
        if type(raw)~='string' or #raw>512 then return done(nil) end
        local decoded,m=pcall(J.decode,raw)
        if not decoded or type(m)~='table' or not sha(m.sha256)
                or J.encode(canonical_marker(assignment,batch,m.sha256))~=raw then return done(nil) end
        local store=bind_store(career,assignment)
        if not store then return done(nil) end
        local function current()
            return owns(assignment) and getAccountData(owner,key)==raw
        end
        local replied=false
        store.read(batch,function(ok,durable)
            if replied then return end
            replied=true
            if not ok or not current() or not valid_receipt(durable,assignment,digest)
                    or durable.manifest.id~=batch or durable.sha256~=m.sha256 then return done(nil) end
            local chunks=durable.manifest.chunks
            local i,busy,closed=1,false,false
            done({
                is_current=current,
                read_next=function(callback)
                    if closed or busy then return callback(false) end
                    if not current() then closed=true; return callback(false) end
                    local entry=chunks[i]
                    if not entry then closed=true; return callback(true,nil) end
                    busy=true
                    local answered=false
                    store.read_chunk(durable,i,function(valid,bytes)
                        if answered then return end
                        answered=true
                        busy=false
                        if not current() or not valid or type(bytes)~='string' or #bytes~=entry.bytes
                                or digest(bytes)~=entry.sha256 then
                            closed=true
                            return callback(false)
                        end
                        i=i+1
                        callback(true,bytes)
                    end)
                end
            })
        end)
    end
    return mark,open_protected,owns
end
