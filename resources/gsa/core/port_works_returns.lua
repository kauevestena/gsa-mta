-- Original opaque detector for the dedicated worksite solids only.
-- Unregistered deck, panels and structures use the original concrete
-- fallback. This is not a detector for other objects in the native map.
GSA = GSA or {}
local R = {}
GSA.port_works_returns = R

function R.sampler(rng)
    return GSA.tunnel_returns.opaque_sampler(GSA.port_works_surfaces.cast,rng)
end
