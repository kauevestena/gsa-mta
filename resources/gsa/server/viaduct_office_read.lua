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
