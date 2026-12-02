// Reel 8: the film look on the phone's graphics chip.
// Light from the camera is turned into linear light (bright lamps stay brighter than white when the camera gives HDR),
// then the film: halation round bright lights, a soft film shoulder, contrast, the film's colour table, grain and a dark edge.
#include <metal_stdlib>
using namespace metal;

struct IngestP { float hlg, ev, jx, jy, zoom, srcAspect, dstAspect, hdrWhite; };
struct BrightP { float threshold, pad0, pad1, pad2; };
struct FilmP   { float contrast, grain, halation, vignette, seed, bw, lutOn, flicker; };
struct PresentP { float sx, sy, pad0, pad1; };

static float hash12(float2 p) {
    float3 p3 = fract(float3(p.x, p.y, p.x) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

static float hlgInv(float e) {                 // HLG signal back to scene light (0..1 is the whole range)
    const float a = 0.17883277, b = 0.28466892, c = 0.55991073;
    e = clamp(e, 0.0, 1.0);
    return e <= 0.5 ? e * e / 3.0 : (exp((e - c) / a) + b) / 12.0;
}

// 1. camera picture (YUV, two planes) to linear light, cropped to the film's shape, with the gate's small sway
kernel void ingest(texture2d<float, access::sample> yTex [[texture(0)]],
                   texture2d<float, access::sample> cTex [[texture(1)]],
                   texture2d<float, access::write>  outTex [[texture(2)]],
                   constant IngestP &p [[buffer(0)]],
                   uint2 gid [[thread_position_in_grid]])
{
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) return;
    constexpr sampler s(address::clamp_to_edge, filter::linear, coord::normalized);
    float2 uv = (float2(gid) + 0.5) / float2(outTex.get_width(), outTex.get_height());
    float2 q = (uv - 0.5) / p.zoom;
    if (p.srcAspect > p.dstAspect) q.x *= p.dstAspect / p.srcAspect; else q.y *= p.srcAspect / p.dstAspect;
    q += 0.5 + float2(p.jx, p.jy);

    float y = yTex.sample(s, q).r;
    float2 c = cTex.sample(s, q).rg;
    y = (y - 16.0 / 255.0) / (219.0 / 255.0);              // video range
    c = (c - 128.0 / 255.0) / (224.0 / 255.0);
    float3 rgb;
    if (p.hlg > 0.5) {                                      // BT.2020
        rgb = float3(y + 1.4746 * c.y, y - 0.16455 * c.x - 0.57135 * c.y, y + 1.8814 * c.x);
        rgb = float3(hlgInv(rgb.r), hlgInv(rgb.g), hlgInv(rgb.b)) / p.hdrWhite;   // paper white = 1, lamps above it
        const float3x3 m = float3x3(float3(1.6605, -0.1246, -0.0182),            // 2020 to 709 colours (columns)
                                    float3(-0.5876, 1.1329, -0.1006),
                                    float3(-0.0728, -0.0083, 1.1187));
        rgb = max(m * rgb, 0.0);
    } else {                                                // BT.709, plain camera picture
        rgb = float3(y + 1.5748 * c.y, y - 0.1873 * c.x - 0.4681 * c.y, y + 1.8556 * c.x);
        rgb = pow(clamp(rgb, 0.0, 1.0), 2.2);
    }
    rgb *= exp2(p.ev);
    outTex.write(float4(rgb, 1.0), gid);
}

// 2. only the light above white, at half size: this is what bounces back through the film as halation
kernel void bright(texture2d<float, access::sample> lin [[texture(0)]],
                   texture2d<float, access::write>  outTex [[texture(1)]],
                   constant BrightP &p [[buffer(0)]],
                   uint2 gid [[thread_position_in_grid]])
{
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) return;
    constexpr sampler s(address::clamp_to_edge, filter::linear, coord::normalized);
    float2 uv = (float2(gid) + 0.5) / float2(outTex.get_width(), outTex.get_height());
    float3 c = lin.sample(s, uv).rgb;
    float l = max(c.r, max(c.g, c.b));
    float k = max(l - p.threshold, 0.0) / max(l, 1e-4);
    outTex.write(float4(min(c * k, 16.0), 1.0), gid);
}

// 3. the film itself
kernel void film(texture2d<float, access::sample> lin [[texture(0)]],
                 texture2d<float, access::sample> h1 [[texture(1)]],
                 texture2d<float, access::sample> h2 [[texture(2)]],
                 texture3d<float, access::sample> lut [[texture(3)]],
                 texture2d<float, access::write>  outTex [[texture(4)]],
                 constant FilmP &p [[buffer(0)]],
                 uint2 gid [[thread_position_in_grid]])
{
    uint W = outTex.get_width(), H = outTex.get_height();
    if (gid.x >= W || gid.y >= H) return;
    constexpr sampler s(address::clamp_to_edge, filter::linear, coord::normalized);
    float2 uv = (float2(gid) + 0.5) / float2(W, H);
    float3 c = lin.sample(s, uv).rgb;

    // halation: red-orange light round bright lights; a little of the wide glow keeps the light's own colour (bloom)
    float3 a = h1.sample(s, uv).rgb, b = h2.sample(s, uv).rgb;
    float hl = dot(a * 0.65 + b * 0.45, float3(0.3, 0.5, 0.2));
    c += p.halation * (hl * float3(1.0, 0.30, 0.09) * 1.5 + b * 0.10);

    // film shoulder: highlights roll off softly instead of cutting to white
    float3 sh = 0.72 + 0.28 * (1.0 - exp(-(c - 0.72) / 0.28));
    c = select(c, sh, c > 0.72);
    c *= p.flicker;

    float3 g = pow(clamp(c, 0.0, 1.0), 1.0 / 2.2);
    if (p.contrast >= 0.0) g = mix(g, smoothstep(0.0, 1.0, g), p.contrast);
    else g = mix(g, 0.5 + (g - 0.5) * 0.55, -p.contrast);

    if (p.lutOn > 0.5) g = lut.sample(s, clamp(g, 0.0, 1.0) * (32.0 / 33.0) + 0.5 / 33.0).rgb;
    if (p.bw > 0.5) {
        float l = dot(g, float3(0.30, 0.59, 0.11));
        l = mix(l, smoothstep(0.0, 1.0, l), 0.35);
        g = l * float3(1.0, 0.985, 0.95);
    }

    // grain: clumps a little bigger than a pixel, strongest in the middle tones
    float2 cell = floor(float2(gid) / 2.0);
    float n = hash12(cell + p.seed) + hash12(cell + p.seed + 17.31) - 1.0;
    float nc = hash12(cell * 1.7 + p.seed + 5.1) - 0.5;
    float l = dot(g, float3(0.3, 0.59, 0.11));
    float w = 0.25 + 3.0 * l * (1.0 - l);
    g += (n + float3(nc, -nc, nc) * 0.25 * (1.0 - p.bw)) * w * p.grain * 0.13;

    float d = length((uv - 0.5) * float2(1.0, 1.15)) * 1.35;
    g *= 1.0 - p.vignette * d * d;
    outTex.write(float4(clamp(g, 0.0, 1.0), 1.0), gid);
}

// 4. put the picture on the screen, filling it
struct VOut { float4 pos [[position]]; float2 uv; };
vertex VOut presentVS(uint vid [[vertex_id]], constant PresentP &p [[buffer(0)]]) {
    float2 pos = float2((vid << 1) & 2, vid & 2) * 2.0 - 1.0;
    VOut o;
    o.pos = float4(pos, 0.0, 1.0);
    float2 uv = float2(pos.x * 0.5 + 0.5, 1.0 - (pos.y * 0.5 + 0.5));
    o.uv = 0.5 + (uv - 0.5) * float2(p.sx, p.sy);
    return o;
}
fragment float4 presentFS(VOut in [[stage_in]], texture2d<float> tex [[texture(0)]]) {
    constexpr sampler s(address::clamp_to_edge, filter::linear);
    return float4(tex.sample(s, in.uv).rgb, 1.0);
}
