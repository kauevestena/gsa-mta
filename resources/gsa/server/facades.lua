-- Server-owned synthetic MMS training. No remotely triggered coordinates or rewards.
-- Existing world geometry is not queried: this increment uses virtual targets.
local F,S,J=GSA.facades,GSA.science,GSA.codec
local sessions={}
local actionTimes={}
local feedback={}
local function tell(p,msg) feedback[p]=msg;outputChatBox('[GSA MMS] '..msg,p,180,230,255) end
local function valid(p) return isElement(p) and getElementType(p)=='player' end
local function accountKey(p)
    local a=getPlayerAccount(p)
    if not a or isGuestAccount(a) then return nil end
    return a
end
local key='gsa.facade.training.v1'
local function refs(s)
    local out={}
    for i,id in ipairs(F.ids) do
        out[id]=S.from_engine({s.anchor[1]+(i-2)*3,s.anchor[2]+12,s.anchor[3]+2})
    end
    return out
end
local function playerFrame(p)
    local x,y,z=getElementPosition(p)
    return {x,y,z+1}
end
local function eligible(p,s)
    return getElementDimension(p)==s.dimension and getElementInterior(p)==s.interior
end
local function start(p)
    if not valid(p) then return end
    if sessions[p] then tell(p,'Training already active.');return end
    local a=accountKey(p)
    local raw=a and getAccountData(a,key)
    if raw and raw~=false then
        local ok,stored=pcall(J.decode,raw)
        if not ok or type(stored)~='table' or type(stored.anchor)~='table' or type(stored.anchor[1])~='number'
            or type(stored.anchor[2])~='number' or type(stored.anchor[3])~='number'
            or type(stored.dimension)~='number' or type(stored.interior)~='number' then
            tell(p,'Saved training is invalid; not overwritten.');return
        end
        local loaded,data=pcall(function() return F.restore(J.encode(stored.data)) end)
        if not loaded then tell(p,'Saved observations invalid; not overwritten.');return end
        stored.data=data;sessions[p]=stored
        tell(p,'Restored training. /gsastatus shows progress.');return
    end
    local pos=playerFrame(p)
    local s={anchor={pos[1],pos[2],pos[3]-1},dimension=getElementDimension(p),
        interior=getElementInterior(p),data=F.new()}
    sessions[p]=s
    tell(p,'Synthetic camera training: three virtual targets 12 m north. Move east/west at least 2 m between captures. /gsacapture, /gsastatus, /gsadeliver.')
    if not a then tell(p,'Guest session: no durable save or payment. Log in before starting for persistence.') end
end
-- Save anchor along with observations, preserving the same reference scene across reload.
local function persist(p,s)
    local a=accountKey(p)
    if not a then return false end
    return setAccountData(a,key,J.encode(s))
end
local function capture(p)
    if not valid(p) then return end
    local s=sessions[p]
    if not s or not eligible(p,s) then tell(p,'Start training in the same interior/dimension.');return end
    if s.data.settled then tell(p,'Already delivered.');return end
    local pos=playerFrame(p)
    if math.abs(pos[1]-s.anchor[1])>30 or math.abs(pos[2]-s.anchor[2])>30 then
        tell(p,'Return to the training area.');return
    end
    local origin=S.from_engine(pos)
    local targets=refs(s);local count=0
    -- Synthetic acquisition projects truth only here. Ideal estimated pose is explicitly labelled.
    for _,id in ipairs(F.ids) do
        local d=S.sub(targets[id],origin)
        local pixel=GSA.camera.project(F.intrinsics,{d[1],-d[3],d[2]})
        if pixel then
            local o={id='capture-'..(#s.data.observations+1),feature_id=id,pixel=pixel,
                origin=origin,tick=math.floor(getTickCount()%2147483648*0.06),qualified=true}
            local ok=F.acquire(s.data,o);if ok then count=count+1 end
        end
    end
    persist(p,s)
    tell(p,string.format('Captured %d synthetic features (%d total observations). Ideal pose, fixed north-facing camera.',count,#s.data.observations))
end
local function status(p)
    if not valid(p) then return end
    local s=sessions[p];if not s then tell(p,'Use /gsastart.');return end
    local product=F.process(s.data);local q=F.evaluate(product,refs(s))
    tell(p,string.format('Reconstructed %d/3 features; QC %s; missing: %s',#product.points,q.status,table.concat(product.missing,', ')))
    if q.rmse_m then tell(p,string.format('Independent synthetic RMSE %.3f m',q.rmse_m)) end
    tell(p,string.format('Training anchor: %.1f %.1f %.1f; ledger: %d Coords',s.anchor[1],s.anchor[2],s.anchor[3],s.data.payment))
end
local function deliver(p)
    if not valid(p) then return end
    local s=sessions[p];if not s or not eligible(p,s) then tell(p,'Use /gsastart in the training area.');return end
    if not accountKey(p) then tell(p,'Log in and restart training to settle durably.');return end
    local q=F.deliver(s.data,refs(s))
    if q.status=='approved' then
        if not persist(p,s) then
            s.data.settled=false;s.data.payment=0;tell(p,'Save failed; no payment committed.');return
        end
        tell(p,'Delivered. Training ledger: 400 Coords (not GTA cash).')
    else tell(p,q.status..(q.reason and ': '..q.reason or '')..'; use /gsastatus.') end
end

-- Only a presentation projection is sent; no observations, account IDs or payment inputs.
local function snapshot(p)
    local session=sessions[p]
    local view={active=session~=nil,message=feedback[p] or '',can_save=accountKey(p)~=nil}
    if session then
        local product=F.process(session.data)
        local q=F.evaluate(product,refs(session))
        local complete,counts={},{}
        for _,point in ipairs(product.points) do complete[point.feature_id]=true end
        for _,o in ipairs(session.data.observations) do
            if o.qualified then counts[o.feature_id]=(counts[o.feature_id] or 0)+1 end
        end
        view.anchor=session.anchor;view.dimension=session.dimension;view.interior=session.interior
        view.total=#session.data.observations;view.reconstructed=#product.points
        view.status=q.status;view.rmse=q.rmse_m;view.reason=q.reason
        view.settled=session.data.settled;view.payment=session.data.payment
        view.targets={}
        for i,id in ipairs(F.ids) do
            view.targets[i]={id=id,x=session.anchor[1]+(i-2)*3,y=session.anchor[2]+12,
                z=session.anchor[3]+2,count=counts[id] or 0,complete=complete[id]==true}
        end
    end
    triggerClientEvent(p,'gsa:surveySnapshot',resourceRoot,view)
end
local actions={start=start,capture=capture,status=status,deliver=deliver}
local function dispatch(p,action)
    if not valid(p) or type(action)~='string' then return end
    if action~='sync' and not actions[action] then return end
    -- Shared throttle for command and remote actions; handle tick rollover.
    local now=getTickCount()
    local previous=actionTimes[p]
    if previous and now>=previous and now-previous<400 then return end
    actionTimes[p]=now
    feedback[p]=nil
    if actions[action] then actions[action](p) end
    snapshot(p)
end
for _,action in ipairs({'start','capture','status','deliver'}) do
    local name=action
    addCommandHandler('gsa'..name,function(p) dispatch(p,name) end)
end
addEvent('gsa:surveyAction',true)
addEventHandler('gsa:surveyAction',resourceRoot,function(action)
    -- MTA's client is the authenticated sender, not an argument or source.
    if source~=resourceRoot or not client then return end
    dispatch(client,action)
end,false)
local function reset(p,notify)
    sessions[p]=nil;actionTimes[p]=nil;feedback[p]=nil
    if notify and valid(p) then snapshot(p) end
end
addEventHandler('onPlayerQuit',root,function() reset(source,false) end)
addEventHandler('onPlayerLogout',root,function() reset(source,true) end)
addEventHandler('onPlayerLogin',root,function() reset(source,true) end)
