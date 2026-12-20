return function(L,batches)
    local function append(raw,p,intensity)
        local id=#raw+1
        raw[id]={id=id,time_s=1+id/60,number=1,position_enu_m=p,intensity=intensity or 0.75}
    end
    local site=L.read()
    local lo,_,road=L.office_bounds(site)
    local catalog={}
    for name,batch in pairs(batches) do
        local positions={}
        for cell=batch.first_cell,batch.end_cell-1 do
            for j=0,19 do
                positions[#positions+1]={lo[1]+math.floor(cell/2)*2+0.125+(j%6)*0.25,
                    lo[2]+(cell%2)*2+0.125+math.floor(j/6)*0.25,road}
            end
        end
        for _,slot in ipairs(batch.panels) do
            local p=site.panels[slot+1].point
            for _,de in ipairs({-0.30,-0.15,0,0.15,0.30}) do
                positions[#positions+1]={p[1]+de,p[2],p[3]}
            end
        end
        if batch.isolated then positions[#positions+1]={lo[1]+100,lo[2]+2,road+1.8} end
        catalog[name]=positions
    end
    local function witness_view(names)
        local raw={}
        for _,name in ipairs(names) do
            for _,p in ipairs(catalog[name]) do append(raw,p) end
        end
        return raw
    end
    return witness_view
end
