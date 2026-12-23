local resource,fixture=assert(arg[1]),assert(arg[2])
GSA={};dofile(resource..'/core/codec.lua')
local f=assert(io.open(fixture,'rb'));local data=GSA.codec.decode(f:read('*a'));f:close()
assert(data.source_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4' and data.offer_seed==0)
assert(data.relative_rmse_limit_m==.15 and #data.cases==6)
local p,q,v={},{},{};local command;local calls={}
function addCommandHandler(n,fn) assert(n=='gsasignpairs');command=fn end
function isElement(x) return x==p or x==q or x==v end
function getElementType(x) return x==v and 'vehicle' or 'player' end
function outputChatBox(s,x) assert(x==p or x==q);calls[#calls+1]={s,x} end
local function forbidden() error('Touched real state') end
getPlayerAccount,getAccountData,setAccountData,givePlayerMoney,triggerEvent=forbidden,forbidden,forbidden,forbidden,forbidden
dofile(resource..'/server/sign_pair_practice.lua')
for i,case in ipairs(data.cases) do
    local a=GSA.signPairPractice.evaluate(i);local b=case.expected
    assert(GSA.codec.encode(a.reference_enu_m)==GSA.codec.encode(data.reference_enu_m))
    assert(GSA.codec.encode(a.measured_enu_m)==GSA.codec.encode(case.measured_enu_m))
    assert(a.evaluated_pairs==b.evaluated_pairs and a.relative_status==b.relative_status)
    assert(a.all_assigned_present==b.all_assigned_present and a.review_pass_if_other_gates_pass==b.review_pass_if_other_gates_pass)
    for _,k in ipairs({'relative_rmse_m','horizontal_diagnostic_rmse_m'}) do
        if a[k]~=nil then assert(math.abs(a[k]-b[k])<1e-12) else assert(b[k]==nil or b[k]==GSA.codec.null) end
    end
    for j,pair in ipairs(a.pairs) do
        local expected=b.pairs[j];assert(pair.first==expected.first and pair.second==expected.second)
        assert(math.abs(pair.distance_3d_m-expected.distance_3d_m)<1e-12 and math.abs(pair.horizontal_m-expected.horizontal_m)<1e-12)
    end
end
command(v,nil,'en','1');command(false,nil,'en','1');assert(#calls==0)
local function verify(player,lang,i,term)
    local n=#calls;command(player,nil,lang,tostring(i))
    local result={}
    for j=n+1,#calls do assert(calls[j][2]==player);result[#result+1]=calls[j][1] end
    local out=table.concat(result,'\n');assert(out:find(term,1,true),out);return out
end
assert(verify(p,'en',2,'3D RMSE 0.272 m (fail); horizontal diagnostic 0.000 m'):find('Signs 04–05: 3D 5.385 m',1,true))
assert(verify(q,'pt',2,'RMSE 3D 0,272 m (não passa); diagnóstico horizontal 0,000 m'):find('Placas 04–05',1,true))
local missing=verify(p,'en',3,'0 adjacent pair(s).');assert(not missing:find('Signs 02–05',1,true) and missing:find('Sign 04:',1,true) and missing:find('observed (unavailable)',1,true))
assert(verify(q,'pt',4,'RMSE 3D 0,000 m (passa)'):find('Inventário incompleto',1,true))
verify(p,'en',1,'Practice conditions pass');verify(q,'pt',1,'Condições da prática atendidas')
verify(p,'en',5,'3D RMSE 0.149 m (pass)');verify(p,'en',6,'3D RMSE 0.151 m (fail)')
verify(q,'pt',5,'RMSE 3D 0,149 m (passa)');verify(q,'pt',6,'RMSE 3D 0,151 m (não passa)')
verify(q,'pt',3,'0 par(es) adjacentes');verify(p,'en',4,'Incomplete inventory')
command(p,nil,'en','0');assert(calls[#calls][1]:find('Use /gsasignpairs',1,true))
print('GSA_MTA_SIGN_PAIR_PRACTICE_PASS 6 2')
