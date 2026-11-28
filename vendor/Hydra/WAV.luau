-- RIFF/WAVE PCM decoder matching the reconstructed HydraLegacy Sound::parseWAV.
local WAV = {}

function WAV.parse(data)
    local b = type(data) == "string" and buffer.fromstring(data) or data
    local size = buffer.len(b)
    assert(
        size >= 12 and buffer.readstring(b, 0, 4) == "RIFF" and buffer.readstring(b, 8, 4) == "WAVE",
        "Not RIFF WAVE"
    )
    local limit = buffer.readu32(b, 4) + 8
    assert(limit >= 12 and limit <= size, "Invalid RIFF length")
    local fmt, pcm, len
    local p = 12
    while p + 8 <= limit do
        local tag, n = buffer.readstring(b, p, 4), buffer.readu32(b, p + 4)
        assert(n <= limit - p - 8, "Truncated WAV chunk")
        if tag == "fmt " and n >= 16 then
            fmt = p + 8
        elseif tag == "data" and not pcm then
            pcm, len = p + 8, n
        end
        p += 8 + n + n % 2
    end
    assert(fmt and pcm, "Missing WAV chunks")
    local kind, channels, rate =
        buffer.readu16(b, fmt), buffer.readu16(b, fmt + 2), buffer.readu32(b, fmt + 4)
    local align, bits = buffer.readu16(b, fmt + 12), buffer.readu16(b, fmt + 14)
    assert(
        (channels == 1 or channels == 2)
            and rate >= 1000
            and rate <= 384000
            and ((kind == 1 and (bits == 8 or bits == 16 or bits == 24 or bits == 32)) or (kind == 3 and bits == 32))
            and align == channels * bits / 8
            and len % align == 0,
        "Unsupported WAV format"
    )
    local samples = table.create(len / (bits / 8))
    for i = pcm, pcm + len - 1, bits / 8 do
        local v
        if kind == 3 then
            v = buffer.readf32(b, i)
            if not (math.abs(v) < math.huge) then
                v = 0
            end
        elseif bits == 8 then
            v = (buffer.readu8(b, i) - 128) / 128
        elseif bits == 16 then
            v = buffer.readi16(b, i) / 32768
        elseif bits == 32 then
            v = buffer.readi32(b, i) / 2147483648
        else
            local n = buffer.readu16(b, i) + buffer.readu8(b, i + 2) * 65536
            if n >= 8388608 then
                n -= 16777216
            end
            v = n / 8388608
        end
        table.insert(samples, math.clamp(v, -1, 1))
    end
    return { channels = channels, sampleRate = rate, samples = samples }
end
return WAV
