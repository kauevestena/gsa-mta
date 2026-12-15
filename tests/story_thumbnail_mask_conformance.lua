-- Synthetic post-authorization raster replay only; never loaded by the MTA resource.
local resource, fixture, output_dir = arg[1], arg[2], arg[3]
dofile(resource .. '/core/codec.lua')
local J = GSA.codec
local input = assert(io.open(fixture, 'rb'))
local suite = J.decode(assert(input:read('*a')))
assert(input:close())
assert(suite.suite == 'hist-01-authorized-thumbnail-mask' and suite.version == '0.1.0')

local width, height = suite.thumbnail_px[1], suite.thumbnail_px[2]
assert(width == 256 and height == 144)
local image_width, image_height = suite.image_px[1], suite.image_px[2]
assert(image_width > 0 and image_height > 0)
local sx, sy = width / image_width, height / image_height
local raw = string.rep(string.char(suite.raw_rgb[1], suite.raw_rgb[2], suite.raw_rgb[3]), width * height)
local mask_rgb = string.char(32, 32, 32)

local function clamp(value, maximum)
    return math.max(0, math.min(value, maximum))
end
local function finite(value)
    return type(value) == 'number' and math.abs(value) < math.huge
end

local function rasterize(source, rectangles)
    assert(#source == width * height * 3)
    local masked, derivative = {}, {}
    for _, rect in ipairs(rectangles) do
        for i = 1, 4 do assert(finite(rect[i]), 'expected finite synthetic region') end
        assert(rect[1] <= rect[3] and rect[2] <= rect[4], 'expected an ordered synthetic region')
        local x0 = clamp(math.floor(rect[1] * sx), width - 1)
        local x1 = clamp(math.ceil(rect[3] * sx), width - 1)
        local y0 = clamp(math.floor(rect[2] * sy), height - 1)
        local y1 = clamp(math.ceil(rect[4] * sy), height - 1)
        for y = y0, y1 do
            for x = x0, x1 do masked[y * width + x] = true end
        end
    end
    for index = 0, width * height - 1 do
        local offset = 3 * index
        derivative[index + 1] = masked[index] and mask_rgb or source:sub(offset + 1, offset + 3)
    end
    return table.concat(derivative)
end

local function write(name, content)
    local file = assert(io.open(output_dir .. '/' .. name, 'wb'))
    assert(file:write(content))
    assert(file:close())
end

for attempt = 1, 2 do
    local derived = rasterize(raw, suite.authorized_regions_uv)
    write('source-' .. attempt .. '.rgb', raw)
    write('derived-' .. attempt .. '.rgb', derived)
end
write('runtime.txt', 'headless ' .. _VERSION .. '\n')
