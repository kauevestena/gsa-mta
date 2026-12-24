-- Private prepared lesson; no native auto shutter, storage or progression.
local A=GSA.originalAutoCameraCoverageReference
local locales={en='en',['en-us']='en',pt='pt',['pt-br']='pt'}
local function tell(p,line) outputChatBox('[GSA Geopédia] '..line,p) end
addCommandHandler('gsaautocoverage',function(player,_,locale,extra)
    if not isElement(player) or getElementType(player)~='player' then return end
    local lang=locale and locales[locale:lower()] or 'en'
    if extra or (locale and not locales[locale:lower()]) then return tell(player,'Usage: /gsaautocoverage [en|pt]') end
    local function probe(x,h)
        return {operation='probe',position_enu={x,0,0},heading_rad=h,incomplete_target_in_view=true,current_lens_obstruction=0}
    end
    local t=assert(A.sequence({steps={
        {operation='record',position_enu={0,0,0},heading_rad=0,passed=true,lens_exceeded=false},
        probe(1,0),probe(1.75,0),probe(0,.30),
        {operation='record',position_enu={0,0,0},heading_rad=0,passed=false,lens_exceeded=true},
        {operation='step',dt_s=2,lens_obstruction=.35},probe(5,0),
        {operation='step',dt_s=0,lens_obstruction=.2},probe(5,0)}}))
    assert(not t[2].trigger and t[3].trigger and t[4].trigger and not t[7].trigger and t[9].trigger)
    if lang=='pt' then
        tell(player,'Disparo de cobertura original: modo manual bloqueia; exige alvo incompleto visível.')
        tell(player,'Após disparo registrado: 1 m não basta; 1,75 m horizontal ou giro de 0,24 rad permite novo disparo.')
        tell(player,'Falha: pausa de 2 s. Se a lente falhou, uma etapa de verificação deve registrar obstrução <=20% para liberar.')
        tell(player,'Traço preparado; não aciona câmera, não usa estéreo e não altera missão ou progresso.')
    else
        tell(player,'Original coverage trigger: manual mode blocks; an incomplete visible target is required.')
        tell(player,'After a recorded shot: 1 m is insufficient; 1.75 m horizontally or a 0.24 rad turn allows the next shot.')
        tell(player,'Failure: a 2 s cooldown. After a lens failure, a check step must see obstruction <=20% to release the latch.')
        tell(player,'Prepared trace; no camera activation, stereo, mission or progress change.')
    end
end)
