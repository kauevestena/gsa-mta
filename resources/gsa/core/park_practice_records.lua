-- Separate quick-start best times, not career or competition records.
-- No native file, player, reward, network or account API is used here.
GSA = GSA or {}
local Records = {}
GSA.park_practice_records = Records

local modes = {bicycle=true, handcart=true}
local medals = {gold=true,silver=true,bronze=true}
local limit = 922337203685 -- Strictly below the original TimeSpan limit in seconds.
local tag = 'gsa-park-practice/1'

local function time_valid(value)
    return type(value)=='number' and value>0 and value<limit
end

local function count_valid(value)
    return type(value)=='number' and value>=0 and value<9e15 and value%1==0
end

local function qualifies(run)
    return type(run)=='table' and run.state=='finished' and run.gate==5
        and medals[run.medal]==true and time_valid(run.seconds)
        and count_valid(run.samples) and count_valid(run.stable)
        and run.samples>0 and run.stable<=run.samples and run.stable/run.samples>=0.95
end

local function parse(mode, packet)
    if type(packet)~='string' or #packet>96 then return nil end
    local side, seconds = packet:match('^gsa%-park%-practice/1\n([a-z]+)\n([0-9%.e+%-]+)\nend\n$')
    if side~=mode then return nil end
    local value = tonumber(seconds)
    if time_valid(value) then return value end
    return nil
end

-- The caller reads/writes its own two local slots. false from read means
-- unavailable (never overwrite), nil means absent. The winning disk slot
-- is never the target for a new record, even if a write is interrupted.
function Records.new(read, write)
    local instance, session = {}, {}
    local function scan(mode)
        local a,b=read(mode,1),read(mode,2)
        local left,right=parse(mode,a),parse(mode,b)
        local slot=not left and 2 or (right and right<left and 2 or 1)
        return slot==1 and left or right, slot, a==false or b==false
    end
    function instance.best(mode)
        if not modes[mode] then return nil end
        local disk=scan(mode)
        local live=session[mode]
        if live and (not disk or live<disk) then return live,false end
        return disk,disk~=nil
    end
    function instance.submit(mode, run)
        if not modes[mode] then return {improved=false,saved=false} end
        local before=instance.best(mode)
        if not qualifies(run) or (before and before<=run.seconds) then
            return {improved=false,saved=false,best=before}
        end
        local seconds=run.seconds
        local disk, slot, unavailable=scan(mode)
        if disk and disk<=seconds then
            return {improved=false,saved=false,best=disk}
        end
        session[mode]=seconds
        local destination=3-slot
        local packet=('%s\n%s\n%.17g\nend\n'):format(tag,mode,seconds)
        local saved=not unavailable and write(mode,destination,packet)==true
            and parse(mode,read(mode,destination))==seconds
        return {improved=true,saved=saved,best=seconds}
    end
    return instance
end
