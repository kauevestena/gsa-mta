-- Contract catalog, career ledger and contract feasibility, without MTA.
local root=assert(arg[1])
for _,p in ipairs({'codec','science','camera','platform','quality','navigation','contracts','facades','career','lidar','calibration','pavement'}) do dofile(root..'/core/'..p..'.lua') end
local K,F,Q,P,S,C,J=GSA.contracts,GSA.facades,GSA.quality,GSA.platform,GSA.science,GSA.career,GSA.codec

-- Catalog consistency: unique ids, known facings, prerequisites defined earlier.
local seen={}
for i,c in ipairs(K.catalog) do
    assert(c.payment>0 and (#c.panels>0 or c.product=='pavement'))
    if c.gnss then assert(c.gnss=='autonomous' and c.navigation=='integrated' and #c.base_mark==3 and c.max_pose_sigma_m) end
    if c.fog then assert(c.product=='pointcloud' and c.fog.extinction_per_m>0 and c.fog.visibility_m>0) end
    if c.product=='pointcloud' then assert(c.platform=='car' and c.min_density_per_m2>0 and c.max_plane_rmse_m>0)
    elseif c.product=='calibration' then assert(c.platform=='car' and #c.panels>=6)
    elseif c.product=='pavement' then
        assert(c.platform=='car' and #c.squares>0 and c.max_line_spacing_m>0 and c.defect_threshold_m>0 and c.max_depth_rmse_m>0)
        local ids={}
        for _,q in ipairs(c.squares) do
            assert(not ids[q.id] and q.size>0);ids[q.id]=true
            local d=q.defect
            -- A pit lies inside its square and is deeper than the detection threshold.
            if d then assert(math.abs(d.offset[1])+d.size[1]/2<q.size/2 and math.abs(d.offset[2])+d.size[2]/2<q.size/2
                and d.depth>c.defect_threshold_m) end
        end
    else assert(c.product==nil and c.max_rmse_m and c.min_valid) end
    local ids={}
    for _,p in ipairs(c.panels) do
        assert(Q.normals[p.facing] and not ids[p.id] and #p.offset==3);ids[p.id]=true
        assert(p.material==nil or GSA.lidar.materials[p.material],'unknown material '..tostring(p.material))
    end
    for _,r in ipairs(c.requires or {}) do assert(seen[r],c.id..' requires a later or unknown contract') end
    assert(c.training or (c.site and c.site.radius>0 and c.site.name),c.id..' needs a site')
    assert((i==1)==(c.training==true))
    if c.navigation then
        -- Integrated navigation is needed for an outage or for PPK.
        assert(c.navigation=='integrated' and c.max_pose_sigma_m>0 and (c.gnss=='autonomous' or #c.gnss_outages>0))
        for _,o in ipairs(c.gnss_outages or {}) do assert(o.min[1]<o.max[1] and o.min[2]<o.max[2]) end
    end
    seen[c.id]=true
end
for _,e in ipairs(K.equipment) do
    assert(e.price>0)
    assert((e.kind=='platform' and P.profiles[e.id]) or (e.kind=='lens' and F.lenses[e.id]) or (e.kind=='navigation' and e.id=='nav-unit') or (e.kind=='lidar' and e.id=='profiler') or (e.kind=='base' and e.id=='gnss-base'))
end
-- The default training ids and settlement stay as before the catalog.
assert(table.concat(F.ids,',')=='facade-a,facade-b,facade-c' and K.get(K.training).payment==400)

-- Generalized panel axes reproduce the original south-facing cells exactly.
local center={500000,7400012,102}
assert(J.encode(Q.cell_center(center,3,Q.normals.S))==J.encode(S.add(center,{-0.5,0,0.5})))
local east=Q.cell_center(center,1,Q.normals.N) -- viewer stands north, looks south: left is east
assert(east[1]==center[1]+0.5 and east[3]==center[3]-0.5)
print('PASS catalog: unique panels, cardinal facings, ordered prerequisites, equipment, training unchanged')

-- Career ledger: derived balance, idempotent credit, purchases, unlocks.
local c=C.new()
assert(C.balance(c)==0 and c.active==K.training and C.owns(c,'handheld') and C.owns(c,F.standard))
assert(C.status(c,K.get('lsia-hangar-row'))=='locked')
local ok,why=C.select(c,'lsia-hangar-row');assert(not ok and why=='requires Facade training')
ok,why=C.buy(c,'bicycle');assert(not ok and why=='insufficient_coords')
assert(not pcall(C.credit,c,K.training,399))
assert(C.credit(c,K.training,400))
ok,why=C.credit(c,K.training,400);assert(not ok and why=='already_credited' and C.balance(c)==400)
assert(C.buy(c,'bicycle') and C.balance(c)==100 and C.owns(c,'bicycle'))
ok,why=C.buy(c,'bicycle');assert(not ok and why=='already_owned')
ok,why=C.buy(c,'car');assert(not ok and why=='insufficient_coords')
ok,why=C.buy(c,'jetpack');assert(not ok and why=='unknown_item')
assert(C.may_use(c,K.get(K.training),'car') and not C.may_use(c,K.get('lsia-hangar-row'),'car'))
assert(C.may_use(c,K.get('lsia-hangar-row'),'bicycle'))
assert(C.select(c,'lsia-hangar-row') and C.status(c,K.get('lsia-hangar-row'))=='active')
local saved=J.encode(c)
local r=C.restore(saved)
assert(C.balance(r)==100 and r.active=='lsia-hangar-row' and C.owns(r,'bicycle'))
-- Tampered saves are refused rather than repaired.
local function tampered(edit) local d=J.decode(saved);edit(d);return not pcall(C.restore,J.encode(d)) end
assert(tampered(function(d) d.purchases[#d.purchases+1]='car' end)) -- negative balance
assert(tampered(function(d) d.purchases[#d.purchases+1]='bicycle' end)) -- duplicate
assert(tampered(function(d) d.delivered[K.training].payment=4000 end))
assert(tampered(function(d) d.delivered[K.training]=nil end)) -- active contract now locked
assert(tampered(function(d) d.schema_version=2 end))
-- SCI-04 settlement reproduces the shared facades compatibility fixture
-- (coverage 0.94 on 0.90/0.98, valid images 0.89 on 0.80/0.98, base 400).
local training=K.get(K.training)
local x=K.settlement(training,{{value=0.94,limit=0.90,excellent=0.98},{value=0.89,limit=0.80,excellent=0.98}})
local shared=S.facades({area_coverage=0.94,valid_image_fraction=0.89,privacy_redacted=true,all_required_features=true,
    format_valid=true,base_coords=400,late_penalty=0})
assert(math.abs(x.quality_margin-0.5)<1e-12 and x.stars==4 and x.payment==360)
assert(shared.stars==x.stars and shared.payment_coords==x.payment)
-- Lower-is-better metrics normalise the same way; values beyond excellent clip.
assert(math.abs(K.margin({{value=0.06,limit=0.10,excellent=0.02}})-0.5)<1e-12 and K.margin({{value=0.01,limit=0.10,excellent=0.02}})==1)
-- Recorded payments must be reachable for their stars; legacy records were full price.
assert(K.valid_payment(training,360,4) and K.valid_payment(training,400,5) and K.valid_payment(training,320,3))
assert(not K.valid_payment(training,400,4) and not K.valid_payment(training,359,4) and not K.valid_payment(training,400,6))
assert(K.valid_payment(training,400,nil) and not K.valid_payment(training,360,nil) and not K.valid_payment(training,360.5,4))
local rated=C.new()
assert(C.credit(rated,K.training,360,4) and C.balance(rated)==360 and rated.delivered[K.training].stars==4)
assert(not pcall(C.credit,C.new(),K.training,400,3))
local ratedSave=J.decode(J.encode(rated))
assert(C.restore(J.encode(ratedSave)).delivered[K.training].stars==4)
ratedSave.delivered[K.training].payment=400
assert(not pcall(C.restore,J.encode(ratedSave)))
print('PASS career: derived balance, idempotent credit, purchases, unlocks, tamper rejection and SCI-04 star settlement')

-- Feasibility: simulated routes through each contract with the pure services.
local anchor={500000,7400000,100}
local function run(id,passes)
    local contract=K.get(id);local s=F.new(true,id);local refs,boxes={},{}
    for _,p in ipairs(contract.panels) do refs[p.id]=S.add(anchor,p.offset) end
    for _,b in ipairs(contract.obstructions) do boxes[#boxes+1]={min=S.add(anchor,b.min),max=S.add(anchor,b.max)} end
    local n=0
    for _,pass in ipairs(passes) do
        s.lens=pass.lens or F.standard
        for e=pass.from,pass.to,pass.step do
            local pos=S.add(anchor,{e,pass.n,0});local pose
            if pass.platform=='handheld' then pose=P.pose(S.add(pos,{0,0,1}),0,P.profiles.handheld)
            else pose=P.vehicle_pose(pos,0,0,pass.rz,P.profiles[pass.platform]) end
            local v={pass.rz==90 and -4 or 4,0,0}
            for _,p in ipairs(contract.panels) do
                local im=Q.capture(F.lenses[s.lens].intrinsics,pose,refs[p.id],v,boxes,Q.normals[p.facing])
                if im then
                    n=n+1
                    assert(F.acquire(s,{id='o'..n,feature_id=p.id,pixel=im.pixel,origin=pose.origin,
                        heading=pose.heading,camera_to_enu_xyzw=pose.camera_to_enu_xyzw,tick=1,qualified=true,
                        cells=im.cells,blur_px=im.blur_px,camera={calibration_id=s.lens,sample_ms=n,
                        exposure_s=Q.exposure_s,platform=pass.platform,pose_source='ideal'}}))
                end
            end
        end
    end
    s=F.restore(J.encode(s))
    local product=F.process(s)
    return F.evaluate(product,refs),product,s,refs
end
local q=run('lsia-hangar-row',{{platform='handheld',n=0,from=-6,to=6,step=3}})
assert(q.status=='approved' and q.rmse_m<1e-6)
-- Hiding behind the fuel truck: views through the box are rejected.
local hidden,product=run('lsia-hangar-row',{{platform='handheld',n=6.5,from=-0.4,to=1.4,step=0.6}})
assert(hidden.status~='approved' and product.covered_area_m2<16)
-- A north-facing handheld camera never sees the south side of the street.
q,product=run('verdant-street-pair',{{platform='handheld',n=0,from=-9,to=9,step=2}})
assert(q.reason=='missing_features' and product.covered_area_m2==12)
for _,id in ipairs({'south-1','south-2','south-3'}) do assert(#product.covered_cells[id]==0) end
-- A bicycle mount looks left: east- then westbound passes cover both sides.
q=run('verdant-street-pair',{{platform='bicycle',rz=270,n=0,from=-9,to=9,step=2},
    {platform='bicycle',rz=90,n=0,from=9,to=-9,step=-2}})
assert(q.status=='approved')
q=run('verdant-street-pair',{{platform='car',rz=270,n=0,from=-12,to=12,step=3},
    {platform='car',rz=90,n=0,from=12,to=-12,step=-3}})
assert(q.status=='approved')
q=run('lva-terminal-frontage',{{platform='car',rz=270,n=0,from=-18,to=18,step=3}})
assert(q.status=='approved')
-- Close to the frontage the standard lens leaves the tall panels' upper cells empty.
q,product=run('lva-terminal-frontage',{{platform='car',rz=270,n=8,from=-14,to=14,step=1.5}})
assert(q.reason=='coverage_limit' and product.covered_area_m2==12)
local wide,wideProduct=run('lva-terminal-frontage',{{platform='car',rz=270,n=8,from=-14,to=14,step=1.5,lens=F.wide}})
assert(wide.status=='approved' and wideProduct.covered_area_m2==24)
-- Saved non-training contracts round-trip and settle at their own price.
local _,_,s,refs=run('lsia-hangar-row',{{platform='handheld',n=0,from=-6,to=6,step=3}})
local settled=F.deliver(s,refs);assert(settled.payment==600)
s=F.restore(J.encode(s));assert(s.settled and s.payment==600 and s.contract_id=='lsia-hangar-row')
local legacy=J.decode(J.encode(F.new(true,'lsia-hangar-row')));legacy.coverage_required=false
assert(not pcall(F.restore,J.encode(legacy)))
local foreign=J.decode(J.encode(s));foreign.observations[1].feature_id='facade-a'
assert(not pcall(F.restore,J.encode(foreign)))
-- Economy: each contract's prerequisite earnings cover a mount for the two-sided street.
local earned=K.get(K.training).payment+K.get('lsia-hangar-row').payment
assert(earned>=K.item.bicycle.price)
-- Every contract is affordable at the minimum (3-star, 80%) settlement: prerequisite
-- earnings cover all equipment it needs.
local total,spent,counted=0,0,false
for _,contract in ipairs(K.catalog) do
    if contract.navigation then spent=spent+K.item['nav-unit'].price end
    if contract.product=='pointcloud' and not counted then spent=spent+K.item.profiler.price+K.item.car.price;counted=true end
    assert(total>=spent or contract.training,contract.id..' unaffordable')
    total=total+math.floor(contract.payment*0.8)
end
print('PASS contract feasibility: occlusion, two-sided street needs a mount, both-direction passes, close tall frontage needs the wide lens, settlement and economy')
