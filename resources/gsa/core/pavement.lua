-- Pavement inspection product (MMS-06): a defect inventory from profiler
-- returns on marked road squares. Estimation uses only the georeferenced
-- points and the declared square outlines; the reference pits (location,
-- size, depth) are read by the evaluation alone.
local L,K=GSA.lidar,GSA.contracts
local V={}
GSA.pavement=V

-- Depth error counted excellent: about a quarter of the range noise.
V.excellent_depth_rmse_m=0.003
V.surface_window_m=0.3

local function contract(id)
    local c=K.get(id)
    assert(c and c.product=='pavement','not a pavement contract')
    return c
end
-- Least squares z = a + b*de + c*dn over the selected points.
local function fitPlane(points,use)
    local A={{0,0,0},{0,0,0},{0,0,0}}
    local r={0,0,0}
    local n=0
    for i,p in ipairs(points) do
        if use[i] then
            local x={1,p[1],p[2]}
            for j=1,3 do
                for k=1,3 do A[j][k]=A[j][k]+x[j]*x[k] end
                r[j]=r[j]+x[j]*p[3]
            end
            n=n+1
        end
    end
    if n<3 then return nil end
    -- Gaussian elimination with partial pivoting.
    for col=1,3 do
        local best=col
        for row=col+1,3 do if math.abs(A[row][col])>math.abs(A[best][col]) then best=row end end
        A[col],A[best]=A[best],A[col];r[col],r[best]=r[best],r[col]
        if math.abs(A[col][col])<1e-12 then return nil end
        for row=col+1,3 do
            local f=A[row][col]/A[col][col]
            for k=col,3 do A[row][k]=A[row][k]-f*A[col][k] end
            r[row]=r[row]-f*r[col]
        end
    end
    local x={0,0,0}
    for row=3,1,-1 do
        local v=r[row]
        for k=row+1,3 do v=v-A[row][k]*x[k] end
        x[row]=v/A[row][row]
    end
    return x
end
local function median(values)
    table.sort(values)
    local n=#values
    if n%2==1 then return values[(n+1)/2] end
    return (values[n/2]+values[n/2+1])/2
end
-- Per square: returns inside the outline near the road height and the
-- distinct scan lines that produced them. A surface plane is refitted
-- without points well below it. Residuals are averaged in 0.2 m cells: a
-- cell is defective when its mean lies below the threshold, which keeps
-- single noisy returns from looking like pits. The depth is the median
-- residual of the points in defective cells, refined to the points deeper
-- than half that first estimate so surface points at the pit edge do not
-- pull it up.
V.cell_m=0.2
V.exclude_below_m=0.02
function V.inspect(product,refs)
    local c=contract(product.contract_id)
    local out={}
    for _,q in ipairs(c.squares) do
        local center=refs[q.id]
        if type(center)~='table' then return nil,'missing_reference' end
        local half=q.size/2
        local pts,lines,nlines={},{},0
        for _,p in ipairs(product.points) do
            local e=p.enu_m
            local de,dn,dz=e[1]-center[1],e[2]-center[2],e[3]-center[3]
            if math.abs(de)<=half and math.abs(dn)<=half and math.abs(dz)<=V.surface_window_m then
                pts[#pts+1]={de,dn,dz}
                local key=(p.pass or 1)..':'..p.t
                if not lines[key] then lines[key]=true;nlines=nlines+1 end
            end
        end
        local result={id=q.id,returns=#pts,lines=nlines,line_spacing_m=nlines>0 and q.size/nlines or nil,
            defect_cells=0,detected=false}
        local use={}
        for i=1,#pts do use[i]=true end
        local plane
        for _=1,5 do
            plane=fitPlane(pts,use)
            if not plane then break end
            for i,p in ipairs(pts) do use[i]=p[3]-(plane[1]+plane[2]*p[1]+plane[3]*p[2])>=-V.exclude_below_m end
        end
        if plane then
            local n=math.ceil(q.size/V.cell_m)
            local cells={}
            for i,p in ipairs(pts) do
                local below=plane[1]+plane[2]*p[1]+plane[3]*p[2]-p[3]
                p[4]=below
                local ci=math.min(n-1,math.floor((p[1]+half)/V.cell_m))
                local cj=math.min(n-1,math.floor((p[2]+half)/V.cell_m))
                local key=ci*n+cj
                local cell=cells[key] or {sum=0,count=0,members={}}
                cell.sum=cell.sum+below;cell.count=cell.count+1;cell.members[#cell.members+1]=i
                cells[key]=cell
            end
            local depths={}
            for _,cell in pairs(cells) do
                if cell.count>=2 and cell.sum/cell.count>c.defect_threshold_m then
                    result.defect_cells=result.defect_cells+1
                    for _,i in ipairs(cell.members) do depths[#depths+1]=pts[i][4] end
                end
            end
            result.surface_m=plane[1]
            if result.defect_cells>=c.min_defect_cells then
                local first=median(depths)
                local deep={}
                for _,d in ipairs(depths) do if d>first/2 then deep[#deep+1]=d end end
                result.detected=true;result.depth_m=median(deep)
            end
        end
        out[#out+1]=result
    end
    return out
end
function V.evaluate(product,refs)
    local c=contract(product.contract_id)
    local squares,why=V.inspect(product,refs)
    if not squares then return {status='invalid',reason=why} end
    local covered,total,missed,false_positive,ss,n=0,0,{},{},0,0
    for i,r in ipairs(squares) do
        local truth=c.squares[i].defect
        r.covered=r.returns>=c.min_square_returns and r.line_spacing_m~=nil and r.line_spacing_m<=c.max_line_spacing_m
        if r.covered then covered=covered+1 end
        total=total+r.returns
        if r.covered and truth and not r.detected then missed[#missed+1]=r.id end
        if r.covered and r.detected and not truth then false_positive[#false_positive+1]=r.id end
        if r.covered and r.detected and truth then ss=ss+(r.depth_m-truth.depth)^2;n=n+1 end
    end
    local q={squares=squares,covered=covered,required=#squares,coverage=covered/#squares,
        mean_returns=total/#squares,missed=missed,false_defects=false_positive}
    if total==0 then q.status,q.reason='insufficient','no_returns';return q end
    if n>0 then q.depth_rmse_m=math.sqrt(ss/n) end
    if q.coverage<c.min_coverage then q.status,q.reason='rejected','coverage_limit'
    elseif #missed>0 then q.status,q.reason='rejected','missed_defect'
    elseif #false_positive>0 then q.status,q.reason='rejected','false_defect'
    elseif q.depth_rmse_m and q.depth_rmse_m>c.max_depth_rmse_m then q.status,q.reason='rejected','depth_limit'
    else
        q.status='approved'
        local metrics={{value=q.mean_returns,limit=c.min_square_returns,excellent=2*c.min_square_returns}}
        if q.depth_rmse_m then
            metrics[#metrics+1]={value=q.depth_rmse_m,limit=c.max_depth_rmse_m,excellent=V.excellent_depth_rmse_m}
        end
        q.settlement=K.settlement(c,metrics)
    end
    return q
end
function V.deliver(s,refs,calibration)
    if s.settled then return {status='already_settled',payment=s.payment} end
    local q=V.evaluate(L.process(s,calibration),refs)
    if q.status=='approved' then
        s.settled=true;s.payment=q.settlement.payment;s.stars=q.settlement.stars
        q.payment=s.payment
    end
    return q
end
