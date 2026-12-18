-- Independent HIST-11 campaign confirmation for a storage-only receipt.
-- No score, Office review, vehicle release, or assignment state transition.
local P={}
GSA.finale_campaign_receipt=P
local J,Geometry=assert(GSA.codec),assert(GSA.finale_sector_geometry)

local function key(text)
    return type(text)=='string' and #text>=1 and #text<=96 and text:match('^[%w_-]+$')~=nil
end

local function sha(text)
    return type(text)=='string' and #text==64 and not text:find('[^0-9a-f]')
end

local function integer(n,hi)
    return type(n)=='number' and n>=1 and n<=hi and n%1==0
end

-- Canonical marker identity, shared by the independent write/readback
-- and the read-only Office authorization. Does not access an account.
function P.protected_marker(input,digest)
    if type(input)~='table' or not key(input.id) or not key(input.assignment_id)
            or not sha(input.sha256) or type(input.sector)~='string' or not Geometry.anchors(input.sector)
            or not integer(input.return_count,48000) or not integer(input.slice_count,48000)
            or input.storage_units~=math.floor((input.return_count+999)/1000) then
        return nil,'invalid_package'
    end
    local binding={assignment_id=input.assignment_id,id=input.id,sector=input.sector,sha256=input.sha256,
        return_count=input.return_count,slice_count=input.slice_count,storage_units=input.storage_units}
    local full_key=digest(binding.assignment_id..'/'..binding.id)
    if not sha(full_key) then return nil,'invalid_digest' end
    local marker=J.decode(J.encode(binding))
    marker.protected=true
    return binding,'gsa.story.hist11.protected.v1.'..full_key,J.encode(marker),marker
end

-- owns(assignment) is evaluated before and after asynchronous storage and
-- account I/O. The supplied persistent reader must independently retrieve
-- the storage marker, rather than reflecting a previous success argument.
function P.bind(career,owns,read_storage,load_account,save_account,digest)
    if not key(career) or type(owns)~='function' or type(read_storage)~='function'
            or type(load_account)~='function' or type(save_account)~='function'
            or type(digest)~='function' then return nil end
    return function(input,done)
        local binding,storage_key,raw,marker=P.protected_marker(input,digest)
        if not binding then return done(nil,storage_key) end
        local function current() return owns(binding.assignment_id)==true end
        if not current() then return done(nil,'stale_assignment') end
        local answered=false
        -- Give the reader its own expected-values table. The comparison
        -- below always uses the untouched scope and counts from this call.
        local expect=J.decode(J.encode(binding))
        read_storage(career,expect,current,function(row)
            if answered then return end
            answered=true
            if not current() then return done(nil,'stale_assignment') end
            if type(row)~='table' or row.durable~=true
                    or type(row.stored_at)~='number' or row.stored_at<0 or not (row.stored_at<math.huge) then
                return done(nil,'storage_unverified')
            end
            for k,v in pairs(binding) do if row[k]~=v then return done(nil,'storage_unverified') end end
            local old=load_account(storage_key)
            if not current() then return done(nil,'stale_assignment') end
            if old~=nil and old~=false and old~=raw then return done(nil,'different_campaign_receipt') end
            if old~=raw and save_account(storage_key,raw)~=true then return done(nil,'not_persisted') end
            if not current() or load_account(storage_key)~=raw or not current() then
                return done(nil,'campaign_unverified')
            end
            done(marker)
        end)
    end
end
