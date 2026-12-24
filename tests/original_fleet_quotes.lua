local root,filename=assert(arg[1]),assert(arg[2])
dofile(root..'/core/codec.lua')
dofile(root..'/core/original_fleet_quotes.lua')
local Q,J=GSA.originalFleetQuote,GSA.codec
local f=assert(io.open(filename,'rb'));local shared=J.decode(f:read('*a'));f:close()
assert(shared.scope=='original_fleet_quote_and_city_gate_not_port_purchase')
assert(shared.source.original_revision=='bb4b6fc15fde66c893e6b1059a47b3425388e0f4')
assert(#shared.platforms==7 and #shared.cases==25)
for _,row in ipairs(shared.platforms) do
    assert(Q.basePrice(row.id)==row.base_price_coords)
    -- Match the established runtime quote exactly for every reachable or
    -- capped integer rep, including double products just below a midpoint.
    for reputation=-10,200 do
        local prior=math.floor(row.base_price_coords*math.min(math.max(0,reputation)/1000,0.15)+0.5)
        local final,discount=Q.price(row.id,reputation)
        assert(discount==prior and final==row.base_price_coords-prior)
    end
end
for _,case in ipairs(shared.cases) do
    local before=J.encode(case)
    assert(J.encode(Q.reference(case))==J.encode(case.expected),case.id)
    assert(J.encode(case)==before)
end
assert(not Q.price('missing',10) and not Q.price('car',1.5) and not Q.price('car',math.huge))
assert(Q.price('car',16)==4428 and Q.price('kombi',0)==14000 and Q.price('van',150)==51000)
print('GSA_MTA_ORIGINAL_FLEET_QUOTES_PASS 7 25 1477')
