-- Server-only half of HIST-07 custody. An independent account marker is not
-- survey approval. This adapter cannot accept an assignment or expose a command.
local P={}
GSA.viaduct_protection=P
local C,J=GSA.viaduct_chunks,GSA.codec

local function id(s)
    return type(s)=='string' and #s>0 and #s<=96 and s:match('^[%w_-]+$')~=nil
end
local function sha(s)
    return type(s)=='string' and #s==64 and not s:find('[^0-9a-f]')
end
local function active(assignment,a)
    return type(a)=='table' and a.id==assignment and a.contract=='HIST-07'
        and (a.state=='accepted' or a.state=='collecting' or a.state=='rework')
        and a.expired==false
end

-- The assignment getter belongs to server progression. The same player/account
-- and active assignment are required before and after the asynchronous store read.
-- No pad check here: it preceded durable custody and is not needed for a retry.
function P.bind(player,bind_store,current_assignment)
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
    return function(assignment,batch,want,done)
        if not id(assignment) or not id(batch) or not sha(want) or not owns(assignment) then
            return done(nil)
        end
        local store=bind_store(career,assignment)
        if not store then return done(nil) end
        local replied=false
        store.read(batch,function(ok,durable)
            if replied then return end
            replied=true
            if not ok or not owns(assignment) or not C.check_manifest(durable,assignment,digest)
                    or durable.manifest.id~=batch or durable.sha256~=want then return done(nil) end
            local marker={assignment_id=assignment,id=batch,sha256=want,stage='protected'}
            -- Fixed-size account key even for maximum-length assignment IDs.
            -- Separate entries avoid rewriting the assignment history on each offload.
            local key='gsa.story.hist07.protected.v1.'..digest(assignment..'/'..batch)
            local expected=J.encode(marker)
            local raw=getAccountData(owner,key)
            if raw~=false and raw~=nil and raw~=expected then return done(nil) end
            if raw~=expected and not setAccountData(owner,key,expected) then return done(nil) end
            if not owns(assignment) or getAccountData(owner,key)~=expected then return done(nil) end
            done(marker)
        end)
    end
end
