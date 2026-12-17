-- Assemble only one immutable, active HIST-07 selection. The server
-- supplies a detached ordered ID array and a matching protection revision.
-- No result is ever made visible until every selected batch is readable.
local V={max_returns=160000,ids_per_tick=128}
GSA.viaduct_protected_view=V
local Read=assert(GSA.viaduct_read_batch)

local function identifier(v)
    return type(v)=='string' and #v>=1 and #v<=96 and v:match('^[%w_-]+$')~=nil
end
local function integer(v,lo,hi)
    return type(v)=='number' and v>=lo and v<=hi and v%1==0
end

-- current must change on a different account/assignment or any replacement
-- of this exact protection selection. It is rechecked at publication even
-- if earlier batches had independent valid receipts.
function V.start(open_protected,assignment,revision,ids,schedule,current,done)
    if not identifier(assignment) or revision==nil or type(ids)~='table' or #ids>V.max_returns then
        return done(false,'invalid_selection')
    end
    local size=#ids
    local finished,queued=false,false
    local copied,unique,batches={},{},{}
    local index,total,validated,cursor=1,0,0,nil
    local validation_done=false
    local function active(a)
        return not finished and a==assignment and current(assignment,revision)==true
    end
    local function fail(why)
        if finished then return end
        finished,batches=true,nil
        done(false,why)
    end
    local advance
    local function wake()
        if queued or finished then return end
        queued=true
        schedule(function()
            queued=false
            advance()
        end)
    end
    advance=function()
        if finished then return end
        if not active(assignment) then return fail('selection_changed') end
        if not validation_done then
            for _=1,V.ids_per_tick do
                local key,id=next(ids,cursor)
                if key==nil then
                    if validated~=size then return fail('invalid_selection') end
                    validation_done=true
                    break
                end
                if not integer(key,1,size) or not identifier(id) or unique[id] then
                    return fail('invalid_selection')
                end
                cursor=key
                validated=validated+1
                copied[key]=id
                unique[id]=true
            end
            if not validation_done then wake(); return end
        end
        local id=copied[index]
        if id==nil then
            if not active(assignment) then return fail('selection_changed') end
            finished=true
            return done(true,{assignment_id=assignment,revision=revision,batches=batches,return_count=total})
        end
        local answered=false
        Read.start(open_protected,assignment,id,schedule,active,function(ok,batch)
            if finished or answered then return end
            answered=true
            if not active(assignment) then return fail('selection_changed') end
            if not ok or type(batch)~='table' or batch.id~=id or not integer(batch.return_count,1,48000)
                    or type(batch.slices)~='table' or #batch.slices<1 then return fail('incomplete_selection') end
            if total+batch.return_count>V.max_returns then return fail('selection_too_large') end
            total=total+batch.return_count
            batches[index]=batch
            index=index+1
            wake()
        end)
    end
    if not active(assignment) then return fail('selection_changed') end
    wake()
end
