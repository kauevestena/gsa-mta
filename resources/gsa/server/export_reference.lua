-- F20 is a planned E1 expansion, not an implemented exporter.
-- Only three invented local offsets are available; no live observations,
-- saves, file I/O, real geographic claim, or campaign effects.
GSA = GSA or {}
local P = {}
GSA.exportReference = P
local a, f = 6378137, 1/298.257223563
local b = a*(1-f)
local e2 = f*(2-f)
local ep2 = (a*a-b*b)/(b*b)
local l0 = math.rad(-30)
local atan2 = math.atan2 or math.atan
local points = {{0,0,0,-1.75},{100,200,5,3.25},{-120.125,80.5,-2.25,-4}}
function P.example(index)
    local p = points[index]
    if not p then return nil end
    local e,n,u = p[1],p[2],p[3]
    local x = (a+u)*math.cos(l0)-e*math.sin(l0)
    local y = (a+u)*math.sin(l0)+e*math.cos(l0)
    local rho = math.sqrt(x*x+y*y)
    local theta = atan2(n*a,rho*b)
    local phi = atan2(n+ep2*b*math.sin(theta)^3,rho-e2*a*math.cos(theta)^3)
    local lambda = atan2(y,x)
    local rn = a/math.sqrt(1-e2*math.sin(phi)^2)
    local h = rho/math.cos(phi)-rn
    local dx = (rn+h)*math.cos(phi)*math.cos(lambda)-a*math.cos(l0)
    local dy = (rn+h)*math.cos(phi)*math.sin(lambda)-a*math.sin(l0)
    local dz = (rn*(1-e2)+h)*math.sin(phi)
    local recovered = {-math.sin(l0)*dx+math.cos(l0)*dy,dz,math.cos(l0)*dx+math.sin(l0)*dy}
    local residual = math.sqrt((recovered[1]-e)^2+(recovered[2]-n)^2+(recovered[3]-u)^2)
    return {enu={e,n,u},lon_lat_h={math.deg(lambda),math.deg(phi),h},H=p[4],
        residual_m=residual,synthetic_world=true}
end
local words={
    en={title='Planned F20 export reference (E1, after 1.0). No files are created.',
        anchor='Fictional opt-in anchor: longitude -30°, latitude 0°, ellipsoidal height 0 m. Not a real São Datum location.',
        row='Local ENU (%.0f, %.0f, %.0f) m -> synthetic longitude %.10f°, latitude %.10f°, h %.8f m; H %.2f m is a property.',
        residual='Inverse round trip: %.6f mm. These are invented offsets, not a survey product.',
        las='Planned LAS 1.4 format 6: 0.001 m XYZ scale, local offsets, synthetic GPS Week Time. LAZ preserves integers and attributes.',
        caution='Use only protected processed estimates, never reference truth. No exporter, approval, payment or campaign change.'},
    pt={title='Referência da exportação F20 planejada (E1, após 1.0). Nenhum arquivo é criado.',
        anchor='Âncora fictícia opcional: longitude -30°, latitude 0°, altura elipsoidal 0 m. Não é localização real de São Datum.',
        row='ENU local (%.0f, %.0f, %.0f) m -> longitude sintética %.10f°, latitude %.10f°, h %.8f m; H %.2f m é propriedade.',
        residual='Retorno pela transformação inversa: %.6f mm. Deslocamentos inventados, não produto de levantamento.',
        las='LAS 1.4 formato 6 planejado: escala XYZ 0,001 m, offsets locais, tempo semanal GPS sintético. LAZ preserva inteiros e atributos.',
        caution='Use apenas estimativas processadas protegidas, nunca a verdade de referência. Sem exportador, aprovação, pagamento ou progresso.'}
}
local function tell(p,s) outputChatBox('[GSA Export Reference] '..s,p,180,230,255) end
addCommandHandler('gsaexportreference',function(p,_,lang,extra)
    if not isElement(p) or getElementType(p)~='player' then return end
    local w=words[lang or 'en']
    if not w or extra then return tell(p,'/gsaexportreference [en|pt]') end
    local r=P.example(2)
    tell(p,w.title);tell(p,w.anchor)
    tell(p,w.row:format(r.enu[1],r.enu[2],r.enu[3],r.lon_lat_h[1],r.lon_lat_h[2],r.lon_lat_h[3],r.H))
    tell(p,w.residual:format(r.residual_m*1000))
    tell(p,w.las);tell(p,w.caution)
end)
