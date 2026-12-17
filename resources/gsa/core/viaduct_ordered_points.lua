-- Merge already-decoded protected batches in physical tick order. The
-- original replay breaks equal ticks by input order; keep that rule.
local M={max_step=128}
GSA.viaduct_ordered_points=M
local Replay=assert(GSA.viaduct_lidar_slice)

local function integer(v,lo,hi)
    return type(v)=='number' and v>=lo and v<=hi and v%1==0
end
local function before(a,b)
    return a.tick<b.tick or (a.tick==b.tick and a.batch<b.batch)
end
local function push(h,node)
    local i=#h+1
    while i>1 do
        local parent=math.floor(i/2)
        if not before(node,h[parent]) then break end
        h[i]=h[parent]
        i=parent
    end
    h[i]=node
end
local function pop(h)
    local result=h[1]
    local tail=table.remove(h)
    if #h>0 then
        local at=1
        while 2*at<=#h do
            local child=at*2
            if h[child+1] and before(h[child+1],h[child]) then child=child+1 end
            if not before(h[child],tail) then break end
            h[at]=h[child]
            at=child
        end
        h[at]=tail
    end
    return result
end

-- The source is the immutable output of the protected-view coordinator.
-- A consumer must keep streamed points tentative until 'complete'.
function M.new(view,current)
    if type(view)~='table' or type(current)~='function' or type(view.assignment_id)~='string'
            or view.revision==nil or type(view.batches)~='table'
            or not integer(view.return_count,0,160000) or #view.batches>160000 then return nil end
    local batches,active,revision,want=view.batches,view.assignment_id,view.revision,view.return_count
    local heap,ids,seen={}, {}, {}
    local first,raw,projected,plan,closed=1,0,0,nil,false
    local function still() return current(active,revision)==true end
    local function stop(reason) closed=true; return reason end
    local function enqueue(batch,index,last)
        local s=batches[batch].slices[index]
        if type(s)~='table' or not integer(s.tick,last+1,2^43-1)
                or type(s.rack_calibrated)~='boolean' or type(s.returns)~='table'
                or not integer(#s.returns,1,1024) or type(s.viaduct_ranges)~='table'
                or s.viaduct_ranges.corridor~='port_viaduct' then return false end
        push(heap,{batch=batch,index=index,tick=s.tick,slice=s})
        return true
    end
    return {
        step=function(limit)
            if closed then return 'closed' end
            if not integer(limit,1,M.max_step) then return 'invalid_budget' end
            if not still() then return stop('stale') end
            for i=1,limit do
                if first<=#batches then
                    local row=batches[first]
                    if type(row)~='table' or type(row.id)~='string' or row.id=='' or seen[row.id]
                            or type(row.slices)~='table' or #row.slices==0 then return stop('invalid') end
                    ids[first],seen[row.id]=row.id,true
                    if not enqueue(first,1,0) then return stop('invalid') end
                    first=first+1
                elseif plan then
                    local ok,rows,done=pcall(plan.step,limit-i+1)
                    if not ok then return stop('invalid') end
                    if not still() then return stop('stale') end
                    projected=projected+#rows
                    if done then plan=nil end
                    return 'points',rows
                elseif #heap>0 then
                    local node=pop(heap)
                    raw=raw+#node.slice.returns
                    if raw>want then return stop('invalid') end
                    if node.index<#batches[node.batch].slices then
                        if not enqueue(node.batch,node.index+1,node.tick) then return stop('invalid') end
                    end
                    if node.slice.rack_calibrated then
                        local ok,value=pcall(Replay.prepare_slice,node.slice)
                        if not ok then return stop('invalid') end
                        plan=value
                    end
                else
                    if raw~=want then return stop('invalid') end
                    if not still() then return stop('stale') end
                    closed=true
                    return 'complete',{batch_ids=ids,return_count=raw,projected_count=projected}
                end
            end
            return 'progress'
        end
    }
end
