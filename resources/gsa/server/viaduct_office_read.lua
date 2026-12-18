-- Server-internal HIST-07 adapter. Only the host's current assignment and
-- detached Office snapshot are inputs; no client event or write is exposed.
local Review={}
GSA.viaduct_office_read=Review
local Protection=assert(GSA.viaduct_protection)
local Office=assert(GSA.viaduct_recorded_office)

-- The host's snapshot/revision must bind the protected IDs and both form
-- inputs. The active assignment getter must return the current revision.
-- The caller supplies an already-open, career-scoped viaduct Store binder.
function Review.start(player,bind_store,current_assignment,snapshot,schedule,done)
    if type(done)~='function' then return end
    if type(bind_store)~='function' or type(current_assignment)~='function'
            or type(snapshot)~='table' or type(schedule)~='function'
            or snapshot.owner==nil or type(snapshot.revision)~='string' or snapshot.revision=='' then
        return done(false,'invalid_office_snapshot')
    end
    local owner,revision=snapshot.owner,snapshot.revision
    local function active_revision(p,account)
        if account~=owner then return nil end
        local a=current_assignment(p,account)
        if type(a)=='table' and a.office_revision==revision then return a end
    end
    local _,open,owns=Protection.bind(player,bind_store,active_revision)
    if not open then return done(false,'selection_changed') end
    local function current(assignment,r)
        return r==revision and owns(assignment)
    end
    return Office.start_protected(open,snapshot.assignment_id,revision,
        snapshot.protected_ids,snapshot.controls,snapshot.submissions,schedule,current,done)
end

-- A shared FIFO for future native Office reviews. Drain a small amount of
-- work per server turn; waiting for SQLite never keeps an idle timer alive.
-- A continuation is itself bounded by the core reader's byte/row limits.
local first,last,timer,draining
local arm
local function fail_ticket(ticket,reason)
    if not ticket.active then return end
    ticket.active=false
    -- A broken consumer must not strand another player's queued review.
    pcall(ticket.failure,reason)
end
local function drain()
    timer=nil
    draining=true
    local before=getTickCount()
    for i=1,16 do
        local elapsed=getTickCount()-before
        if not first or (i>1 and (elapsed<0 or elapsed>=2)) then break end
        local item=first
        first=item.next
        if not first then last=nil end
        if item.ticket.active and not pcall(item.run) then
            fail_ticket(item.ticket,'office_schedule_failed')
        end
    end
    draining=false
    arm()
end

arm=function()
    if not first or timer or draining then return end
    timer=setTimer(drain,25,1)
    if timer then return end
    local item=first
    first,last=nil,nil
    while item do
        fail_ticket(item.ticket,'office_schedule_unavailable')
        item=item.next
    end
end

function Review.native_schedule(on_unavailable)
    local ticket={active=true,failure=on_unavailable}
    local function schedule(run)
        if not ticket.active then return end
        local item={run=run,ticket=ticket}
        if last then last.next=item else first=item end
        last=item
        arm()
    end
    return schedule,function() ticket.active=false end
end

-- Native host entry point with the same private account/revision boundary.
-- Callers may still supply a scheduler explicitly through start().
function Review.start_native(player,bind_store,current_assignment,snapshot,done)
    if type(done)~='function' then return end
    local closed=false
    local close
    local function finish(ok,value)
        if closed then return end
        closed=true
        close()
        done(ok,value)
    end
    local schedule
    schedule,close=Review.native_schedule(function(reason) finish(false,reason) end)
    return Review.start(player,bind_store,current_assignment,snapshot,schedule,finish)
end
