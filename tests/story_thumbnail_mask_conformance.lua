-- Synthetic post-authorization replay through the server-only raster core.
local resource, fixture, output_dir = arg[1], arg[2], arg[3]
dofile(resource .. '/core/codec.lua')
dofile(resource .. '/core/authorized_thumbnail.lua')
local J = GSA.codec
local input = assert(io.open(fixture, 'rb'))
local suite = J.decode(assert(input:read('*a')))
assert(input:close())
assert(suite.suite == 'hist-01-authorized-thumbnail-mask' and suite.version == '0.1.0')

local width, height = suite.thumbnail_px[1], suite.thumbnail_px[2]
assert(width == 256 and height == 144)
local image_width, image_height = suite.image_px[1], suite.image_px[2]
assert(image_width > 0 and image_height > 0)
local raw = string.rep(string.char(suite.raw_rgb[1], suite.raw_rgb[2], suite.raw_rgb[3]), width * height)
local function write(name, content)
    local file = assert(io.open(output_dir .. '/' .. name, 'wb'))
    assert(file:write(content))
    assert(file:close())
end

for attempt = 1, 2 do
    local derived = assert(GSA.authorized_thumbnail.rasterize(raw, image_width, image_height, suite.authorized_regions_uv))
    write('source-' .. attempt .. '.rgb', raw)
    write('derived-' .. attempt .. '.rgb', derived)
end
write('runtime.txt', 'headless ' .. _VERSION .. '\n')

