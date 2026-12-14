// Reel 8: the film look on the phone's graphics chip.
// Light from the camera is turned into linear light (bright lamps stay brighter than white when the camera gives HDR),
// then the film: halation round bright lights, a soft film shoulder, contrast, the film's colour table, grain and a dark edge.
#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

struct IngestP { float hlg, ev, jx, jy, mirror, srcAspect, dstAspect, hdrWhite; };
struct BrightP { float threshold, pad0, pad1, pad2; };
struct FilmP   { float contrast, grain, halation, vignette, seed, bw, lutOn, flicker,
                 diffusion, bloom, temp, dust, smudge, leak, leakSide, pad,
                 split, splitLeft, lutOnB, bwB,
                 cyan, magenta, yellow, pad2; };
struct PresentP { float sx, sy, pad0, pad1; };
struct GrainP { float4 rot; float4 offs; float4 misc; float4 misc2; };   // rot: turn/flip; offs: off1.xy off2.xy; misc: jitter.xy, size, amount; misc2: rho, skew, k
struct DamageP { float4 dp[4]; float4 dq[4]; float4 sc[6]; float4 sd[6]; float4 hr; float4 hq; float4 hp[8]; };

static float hash12(float2 p) {
    float3 p3 = fract(float3(p.x, p.y, p.x) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

// (11 Dec) HDR light (white = 1 after the 0.234 scale) to the plain picture's brightness, from one still view read both
// ways on Pulkit's phone at 15 places from dark to bright (16mm, half-times lens, daylight balcony: plain ISO 206 1/50,
// HDR ISO 61 1/76). Straight lines between the points on doubling scales; above the last measured point the real light.
static float hdrToPlain(float x) {
    const float xs[9] = { 3.1e-4, 2.1e-3, 0.0134, 0.0318, 0.0556, 0.1096, 0.384, 1.0, 4.27 };
    const float ys[9] = { 0.0116, 0.0395, 0.1095, 0.1746, 0.2705, 0.3613, 0.497, 0.971, 4.15 };
    if (x <= xs[0]) return ys[0] * x / xs[0];
    for (int i = 0; i < 8; i++) {
        if (x <= xs[i + 1]) { float t = log(x / xs[i]) / log(xs[i + 1] / xs[i]); return ys[i] * pow(ys[i + 1] / ys[i], t); }
    }
    return ys[8] * x / xs[8];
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
    float2 q = uv - 0.5;
    if (p.mirror > 0.5) q.x = -q.x;                          // the front camera shows you as in a mirror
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

// 2b. the whole picture at half size, to be blurred for diffusion and the lens smudge
kernel void half_(texture2d<float, access::sample> lin [[texture(0)]],
                  texture2d<float, access::write>  outTex [[texture(1)]],
                  uint2 gid [[thread_position_in_grid]])
{
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) return;
    constexpr sampler s(address::clamp_to_edge, filter::linear, coord::normalized);
    float2 uv = (float2(gid) + 0.5) / float2(outTex.get_width(), outTex.get_height());
    outTex.write(float4(min(lin.sample(s, uv).rgb, 4.0), 1.0), gid);
}

static float vnoise(float2 p) {                 // soft value noise, for the smudge's shape
    float2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
    float a = hash12(i), b = hash12(i + float2(1, 0)), c = hash12(i + float2(0, 1)), d = hash12(i + float2(1, 1));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// 3. the film itself
kernel void film(texture2d<float, access::sample> lin [[texture(0)]],
                 texture2d<float, access::sample> h1 [[texture(1)]],
                 texture2d<float, access::sample> h2 [[texture(2)]],
                 texture3d<float, access::sample> lut [[texture(3)]],
                 texture2d<float, access::write>  outTex [[texture(4)]],
                 texture2d<float, access::sample> soft [[texture(5)]],
                 texture3d<float, access::sample> lutB [[texture(6)]],
                 texture2d<float, access::sample> dustTex [[texture(7)]],
                 texture2d<float, access::sample> noiseTex [[texture(8)]],
                 constant DamageP &dm [[buffer(1)]],
                 texture2d<float, access::sample> grainTex [[texture(9)]],
                 constant GrainP &gr [[buffer(2)]],
                 constant FilmP &p [[buffer(0)]],
                 uint2 gid [[thread_position_in_grid]])
{
    uint W = outTex.get_width(), H = outTex.get_height();
    if (gid.x >= W || gid.y >= H) return;
    constexpr sampler s(address::clamp_to_edge, filter::linear, coord::normalized);
    float2 uv = (float2(gid) + 0.5) / float2(W, H);
    // the web's grain (model 2): looked up first, because it nudges where the picture is read (edges a hair ragged, as on film)
    constexpr sampler sg(address::repeat, filter::linear, coord::normalized);
    float2 P = float2(gid);
    float2 gp = P / (1024.0 * gr.misc.z);
    float2 wq = (grainTex.sample(sg, gp / 53.0 + gr.offs.zw).rg - 0.5) * (18.0 / 1024.0);
    float2 q0 = float2(dot(gr.rot.xy, gp), dot(gr.rot.zw, gp)) + gr.offs.xy + wq;
    float3 f1 = grainTex.sample(sg, q0).rgb - 0.5;
    float3 f2 = grainTex.sample(sg, q0.yx * 0.59 + gr.offs.wz).rgb - 0.5;
    float3 f3 = grainTex.sample(sg, q0 * 1.19 + float2(0.613, 0.237)).rgb - 0.5;
    float mtl = grainTex.sample(sg, gp / 7.3 + gr.offs.zw * 1.7).g - 0.5;
    float2 jit = float2(f1.r, f1.b) * gr.misc.xy;

    float3 c = lin.sample(s, uv + jit).rgb;
    float3 sf = soft.sample(s, uv).rgb;

    // diffusion: a filter on the lens that lets light spread into the dark round it
    c = mix(c, max(c, sf), p.diffusion * 0.55) + sf * p.diffusion * 0.12;
    // lens smudge: a greasy patch that blurs and veils part of the picture
    float m = smoothstep(0.45, 0.85, vnoise(uv * float2(2.2, 2.9) + 7.3)) * smoothstep(0.9, 0.2, length(uv - float2(0.25, 0.7)));
    c = mix(c, sf * 1.04 + 0.015, clamp(p.smudge * m * 1.2, 0.0, 0.9));

    // halation: red-orange light round bright lights; a little of the wide glow keeps the light's own colour (bloom)
    float3 a = h1.sample(s, uv).rgb, b = h2.sample(s, uv).rgb;
    float hl = dot(a * 0.65 + b * 0.45, float3(0.3, 0.5, 0.2));
    c += p.halation * hl * float3(1.0, 0.30, 0.09) * 1.5;
    c += p.bloom * (a * 0.35 + b * 0.55);                  // bloom: the light's own colour spilling round it

    // dark corners, as on the web: in light, before the film
    float2 cu = uv - 0.5;
    c *= clamp(1.0 - p.vignette * pow(min(dot(cu, cu) * 2.0, 1.0), 0.55), 0.0, 1.0);

    // the colour head (CMY printer lights): more cyan takes red light away, more magenta takes green, more yellow takes blue.
    // Up to half a stop each way, before the print's colour, as in a darkroom.
    c *= exp2(-0.5 * float3(p.cyan, p.magenta, p.yellow));

    // film shoulder: highlights roll off softly instead of cutting to white
    // only light above white is rolled off (the film's own colour table does the rest, as on the web)
    // (with the plain camera picture nothing is above white, so nothing changes: the colour matches the web exactly)
    if (p.pad > 0.5) {
        float3 sh = 0.9 + 0.1 * (1.0 - exp(-(c - 0.9) / 0.1));
        c = select(c, sh, c > 0.9);
    }
    c *= p.flicker;

    float3 g = pow(clamp(c, 0.0, 1.0), 1.0 / 2.2);

    // while choosing a film, part of the picture shows the next film (a split, like Photographic Styles)
    bool inB = p.split < 1.0 && (p.splitLeft > 0.5 ? uv.x < p.split : uv.x > p.split);
    float lutOn = inB ? p.lutOnB : p.lutOn, bwOn = inB ? p.bwB : p.bw;
    float3 gc = clamp(g, 0.0, 1.0) * (32.0 / 33.0) + 0.5 / 33.0;
    if (lutOn > 0.5) g = inB ? lutB.sample(s, gc).rgb : lut.sample(s, gc).rgb;
    g = clamp(mix(float3(0.46), g, 1.0 + p.contrast * 0.55), 0.0, 1.0);   // contrast, as on the web (slide on the left of the picture)

    // colour filter on the lens: cool (blue) to warm (amber)
    float3 tint = p.temp > 0.0 ? float3(1.07, 1.0, 0.84) : float3(0.88, 0.98, 1.10);
    g *= mix(float3(1.0), tint, abs(p.temp));
    if (bwOn > 0.5 && lutOn < 0.5) {
        float l = dot(g, float3(0.30, 0.59, 0.11));
        l = mix(l, smoothstep(0.0, 1.0, l), 0.35);
        g = l * float3(1.0, 0.985, 0.95);
    }

    // grain, as on the web: one clumpy pattern shared by the three colours, a slow unevenness, soft colour clouds on top;
    // strongest in the middle tones, fading towards black and white
    {
        const float iS = 5.32;
        float Ls = (0.80 * f1.g + 0.52 * f2.g + 0.30 * f3.g + 0.30 * mtl) * iS;
        float3 Ic = float3(0.80 * f1.r + 0.60 * f2.r, 0.80 * f3.r + 0.60 * f3.b, 0.74 * f1.b + 0.67 * f2.b) * iS;
        float3 nn = mix(sqrt(gr.misc2.x) * float3(Ls) + sqrt(1.0 - gr.misc2.x) * Ic, float3(Ls), bwOn);
        float le = dot(g, float3(0.299, 0.587, 0.114));
        float3 v = clamp(mix(g, float3(le), bwOn), 0.0, 1.0);
        float3 A = 2.296 * pow(v, float3(0.62)) * pow(1.0 - v, float3(0.58));
        float3 ak = clamp(gr.misc2.y * (1.0 - 2.0 * v) / sqrt(v * (1.0 - v) + 0.02) / 5.5, -0.3, 0.3);
        nn = (nn + ak * (nn * nn - 1.0)) / sqrt(1.0 + 2.0 * ak * ak);
        g += nn * A * gr.misc.w * gr.misc2.z;
    }


    // film damage, a copy of the web app's: a few light hairs and specks, a hair caught in the gate, and hair-thin scratches
    {
        constexpr sampler sr(address::repeat, filter::linear, coord::normalized);
        constexpr sampler sm(address::clamp_to_edge, filter::linear, mip_filter::linear, coord::normalized);
        float2 rsz = float2(W, H), lp = uv * rsz;
        float mm = min(rsz.x, rsz.y), u1 = mm / 1080.0;
        float3 lc = float3(0.0); float dk = 0.0;
        for (int i = 0; i < 4; i++) {
            float4 a = dm.dp[i], b = dm.dq[i];
            float2 q = lp - a.xy * rsz;
            float hs = a.w * 0.0445 * mm;
            float cs = cos(a.z), sn = sin(a.z);
            float2 r = float2(q.x * cs + q.y * sn, -q.x * sn + q.y * cs) / hs;
            float ins = step(abs(r.x), 0.98) * step(abs(r.y), 0.98);
            float2 cell = float2(fmod(b.x, 8.0), floor(b.x / 8.0));
            float3 tx = dustTex.sample(sm, (cell + clamp(r, -0.98, 0.98) * 0.5 + 0.5) / float2(8.0, 4.0)).rgb * ins;
            lc = max(lc, tx * max(b.y, 0.0));
            dk = max(dk, dot(tx, float3(0.3333)) * max(-b.y, 0.0));
        }
        if (dm.hq.z > 0.0) {                       // a hair caught in the gate: pokes in from the edge, curls, thins to its tip
            float2 o = lp - dm.hr.xy * rsz;
            float bd = 1e5, bt = 0.0;
            for (int k = 0; k < 8; k++) {
                float4 v = dm.hp[k]; float2 b1 = v.zw * mm;
                for (int e = 0; e < 2; e++) {
                    float2 bb = e == 0 ? b1 : (k < 7 ? dm.hp[k + 1].xy * mm : b1);
                    float2 aa = e == 0 ? v.xy * mm : b1, ab = bb - aa;
                    float h = clamp(dot(o - aa, ab) / max(dot(ab, ab), 1e-4), 0.0, 1.0);
                    float dd = length(o - aa - ab * h);
                    if (dd < bd) { bd = dd; bt = (float(k * 2 + e) + h) / 15.0; }
                }
            }
            float wv = 0.75 + 0.25 * sin(bt * 23.0 + dm.hq.w * 5.0) * sin(bt * 7.3 + dm.hq.w);
            float wd = dm.hq.y * mm * (1.0 - 0.6 * bt) * wv + 0.3;
            float core = 1.0 - smoothstep(wd - 0.9, wd + 0.9, bd);
            float softh = 0.3 * (1.0 - smoothstep(wd, wd * 3.0 + 2.5, bd));
            float hairA = max(core, softh) * (1.0 - smoothstep(0.88, 1.0, bt));
            dk = max(dk, hairA * dm.hq.z);
        }
        float la = max(lc.r, max(lc.g, lc.b));
        float da = 0.0, dl = 0.0;
        for (int i = 0; i < 6; i++) {
            float4 a = dm.sc[i], b = dm.sd[i];
            float yy = lp.y - a.y * rsz.y, len = a.z * mm, dx = lp.x - a.x * rsz.x;
            if (a.w > 0.0 && abs(dx) < 4.0 * u1 && yy > -3.0 * u1 && yy < len + 3.0 * u1) {
                float3 w1 = noiseTex.sample(sr, float2(b.y * 0.37, yy / (u1 * 22.0 * 512.0) + b.y)).rgb;
                float3 w2 = noiseTex.sample(sr, float2(b.y * 0.61 + 0.2, yy / (u1 * 1.8 * 512.0) + b.y * 1.7)).rgb;
                float cx = dx - (w1.r - 0.5) * 1.6 * u1 - (w2.b - 0.5) * 1.5 * u1 * b.x;
                float bead = max(smoothstep(0.53, 0.61, w2.g), smoothstep(0.66, 0.72, w1.r));
                float wd = u1 * b.z * mix(0.26 + 0.28 * w1.g, 0.42 + 0.7 * smoothstep(0.50, 0.72, w2.r), b.x);
                float line = 1.0 - smoothstep(wd - 0.45 * u1, wd + 0.45 * u1, abs(cx));
                float seg = smoothstep(-1.5 * u1, 2.0 * u1, yy) * (1.0 - smoothstep(len - 3.0 * u1, len + 1.5 * u1, yy));
                float dens = mix(0.55 + 0.9 * w1.b, bead * (0.8 + 0.6 * w1.b), b.x);
                float sv = line * seg * a.w * clamp(dens, 0.0, 1.2);
                if (b.w > 0.5) dl = max(dl, sv); else da = max(da, sv);
            }
        }
        g *= mix(float3(1.0), mix(float3(0.45, 0.42, 0.30), float3(0.4), bwOn), min(da, 1.0));
        g = mix(g, mix(float3(0.86, 0.97, 0.93), float3(0.95), bwOn), min(dl * 0.85, 1.0));
        g = g * (1.0 - la) + mix(lc * float3(0.97, 0.95, 0.90), float3(la * 0.95), bwOn);
        g *= 1.0 - 0.88 * min(dk * 1.6, 1.0);
    }
    // light leak: an orange flare that washes in from one side as a shot starts
    float side = p.leakSide > 0.5 ? uv.x : 1.0 - uv.x;
    g += p.leak * float3(1.0, 0.42, 0.10) * smoothstep(0.75, 0.0, side) * (0.8 + 0.2 * sin(uv.y * 5.0));
    outTex.write(float4(clamp(g, 0.0, 1.0), 1.0), gid);
}

// 4. put the picture on the screen, filling it
struct VOut { float4 pos [[position]]; float2 uv; };
// The finished picture on the whole screen (3 Dec): the shot is drawn sharp inside its rectangle (shot.xy = top-left,
// shot.zw = size, both as parts of the screen); around it the same picture, enlarged to fill the screen, softened and dimmed,
// so the screen is all picture while it stays plain what is in the shot.
struct ScreenP { float4 shot; float4 fill; float4 frame; };   // frame.x: frame width over height; frame.y: corner radius (part of height)    // fill.xy: how much of the picture the full screen spans (aspect fill); fill.z: dim
vertex VOut presentVS(uint vid [[vertex_id]]) {
    float2 pos = float2((vid << 1) & 2, vid & 2) * 2.0 - 1.0;
    VOut o;
    o.pos = float4(pos, 0.0, 1.0);
    o.uv = float2(pos.x * 0.5 + 0.5, 1.0 - (pos.y * 0.5 + 0.5));     // place on the screen, 0..1, top-left first
    return o;
}
fragment float4 presentFS(VOut in [[stage_in]], texture2d<float> tex [[texture(0)]], constant ScreenP &p [[buffer(0)]]) {
    constexpr sampler s(address::clamp_to_edge, filter::linear);
    // (7 Dec, quality of life) bright-spot warning, on the screen only: near-white parts get moving stripes. frame.z on, frame.w time
    if (p.fill.w > 0.5) {
        float3 c = tex.sample(s, 0.5 + (in.uv - 0.5) * p.fill.xy).rgb;
        if (p.frame.z > 0.5 && min(min(c.r, c.g), c.b) > 0.97) {
            float st = fract((in.uv.x * p.frame.x + in.uv.y) * 36.0 - p.frame.w * 1.5);
            c = st < 0.5 ? c * 0.45 : c;
        }
        return float4(c, 1.0);
    }
    // The shot (3 Dec): sharp, with rounded corners (fill.z = corner radius as a part of the frame's height);
    // what the chosen shape trims off is the picture, dimmed.
    float2 q = (in.uv - p.shot.xy) / p.shot.zw;
    float aspect = p.frame.x;                                     // frame width over height, to keep the corners round
    float2 hs = p.shot.zw * 0.5, cen = p.shot.xy + hs;
    float2 d = abs(in.uv - cen) - hs;                             // in frame parts
    d.x *= aspect;                                                // measure across in the same units as down
    float rad = p.frame.y;
    float2 dc = max(d + rad, 0.0);
    float sd = length(dc) + min(max(d.x + rad, d.y + rad), 0.0) - rad;    // < 0 inside the rounded shot
    float px = max(fwidth(in.uv.y), 1e-5);
    float inside = 1.0 - smoothstep(-px, px, sd);
    // Beyond the shot the picture carries on, sharp but dimmed: the camera has nothing there, so it is the shot's edge
    // reflected outward, which runs on from the shot with no break at its rounded edge.
    constexpr sampler m(address::mirrored_repeat, filter::linear);
    float3 pic = tex.sample(m, q).rgb;
    if (p.frame.z > 0.5 && inside > 0.5 && min(min(pic.r, pic.g), pic.b) > 0.97) {
        float st = fract((in.uv.x * p.frame.x + in.uv.y) * 36.0 - p.frame.w * 1.5);
        pic = st < 0.5 ? pic * 0.45 : pic;
    }
    return float4(pic * mix(p.fill.z, 1.0, inside), 1.0);          // fill.z: how bright the picture is outside the shot (0: black)
}

// ---------- for the web app's own shaders (WebGPU.swift) ----------
// The web draws a strip of four corners (-1..1) and passes vUv = a*.5+.5. Here the same, drawn upside down (flip -1) for every pass
// but the last, so pictures are kept bottom row first, as WebGL keeps them, and every shader reads them exactly as on the web.
struct WebV { float4 pos [[position]]; float2 vUv [[user(locn0)]]; };
vertex WebV web_vs(uint vid [[vertex_id]], constant float &flip [[buffer(0)]]) {
    float2 a = float2((vid & 1) ? 1.0 : -1.0, (vid & 2) ? 1.0 : -1.0);
    WebV o; o.vUv = a * 0.5 + 0.5; o.pos = float4(a.x, a.y * flip, 0.0, 1.0); return o;
}
// The camera picture as a browser hands it to WebGL: plain 8-bit RGB (BT.709, video range), top of the picture at vUv.y = 1.
fragment float4 web_ingest(WebV in [[stage_in]], texture2d<float> yTex [[texture(0)]], texture2d<float> cTex [[texture(1)]], constant float &fullIn [[buffer(0)]], constant float &hdrGain [[buffer(1)]], constant float3 &wbMul [[buffer(2)]], constant float &lift [[buffer(3)]]) {
    bool darkSmooth = fullIn < 9.0;                       // (11 Dec) 10 added: test only, the dark smoothing off
    float full = darkSmooth ? fullIn : fullIn - 10.0;
    constexpr sampler s(address::clamp_to_edge, filter::linear);
    float2 q = float2(in.vUv.x, 1.0 - in.vUv.y);
    float y = yTex.sample(s, q).r;
    if (full > 1.5) {
        // (8 Dec, HDR test) the 10-bit HLG picture: back to scene light, BT.2020 to 709, then the light above white is
        // folded softly into the top of the range (film's shoulder) instead of being cut off, and the result is handed on
        // in the same form as the plain picture, so every look reads it the same way.
        // (11 Dec, Pulkit: HDR on, the dark carpet came out in hard blotches) near black the camera's own noise clean-up
        // leaves flat patches a few codes apart, and the lift into the plain picture's shadows (20-40 times) turns them into
        // hard-edged blotches. In the darkest part the brightness (not just the colour) is now taken from a patch about
        // 12 dots wide, so the patches blend into each other; the film's own grain goes on later. (full 10 and up: test, off)
        float yy = (y - 64.0 / 1023.0) / (876.0 / 1023.0);
        if (darkSmooth && yy < 0.09) {
            float2 yt = 3.0 / float2(yTex.get_width(), yTex.get_height());
            float acc = 0.0, wsum = 0.0;
            for (int j = -2; j <= 2; j++) { for (int i = -2; i <= 2; i++) {
                float w = exp(-0.35 * float(i * i + j * j));
                acc += yTex.sample(s, q + float2(float(i), float(j)) * yt).r * w; wsum += w;
            } }
            float ys = acc / wsum;
            y = mix(y, ys, smoothstep(0.09, 0.03, yy));
            yy = (y - 64.0 / 1023.0) / (876.0 / 1023.0);
        }
        float2 c2 = cTex.sample(s, q).rg;
        // (11 Dec, measured indoors at 1.5 stops under: the camera's shade neutral, ours pink-purple, red 41 / green 21 /
        // blue 39, with halation, bloom and mist each switched off in turn and the pink staying) in the dark the colour
        // planes are mostly noise, strongest in red and blue, and the film's curve turns noise into a lean: red and blue
        // both rise, which reads pink-purple. In the shade the colour (not the detail) is now taken from a small patch
        // around the dot, nine samples each blending four, so the noise mostly cancels before the film sees it.
        if (yy < 0.2) {
            float2 ct = 1.5 / float2(cTex.get_width(), cTex.get_height());
            float2 acc = float2(0.0);
            for (int j = -1; j <= 1; j++) { for (int i = -1; i <= 1; i++) { acc += cTex.sample(s, q + float2(i, j) * ct).rg; } }
            c2 = mix(c2, acc / 9.0, smoothstep(0.2, 0.06, yy));
        }
        c2 -= 512.0 / 1023.0;
        c2 = c2 / (896.0 / 1023.0);
        // (11 Dec, Pulkit: HDR + real film gave a pink-purple cast in a dim room) near black the HDR picture's colour is
        // mostly noise, and every value below zero used to be cut to zero: half the noise was thrown away, always on the low
        // side, so red and blue (which carry the most of it) came out raised, and the shade turned pink. Measured indoors:
        // the camera's own shadows were neutral, ours read red 14 / green 6 / blue 4 (and 44/12/9 at 1.5 stops under).
        // Below zero is now kept (the curve mirrored), so the noise averages out to the true colour.
        float3 e = min(float3(yy + 1.4746 * c2.y, yy - 0.16455 * c2.x - 0.57135 * c2.y, yy + 1.8814 * c2.x), 1.0);
        const float a = 0.17883277, b = 0.28466892, cc = 0.55991073;
        float3 lin = select((exp((e - cc) / a) + b) / 12.0, sign(e) * e * e / 3.0, e <= 0.5);
        // (8 Dec, developer sessions at E0 and E-1.5) the old fold squashed white to mid-grey into one level, and the top
        // patches were already at the very top of the HDR picture: the camera now aims 2 stops under (CameraModel), and
        // this scale brings the middle back to where the plain picture puts it (fitted to his HDR-off sheets)
        lin = lin / 0.468;   // (14 Dec) the camera now aims 1 stop under, not 2 (CameraModel.hdrBias, hdrScale): the stop taken back out
        const float3x3 m = float3x3(float3(1.6605, -0.1246, -0.0182), float3(-0.5876, 1.1329, -0.1006), float3(-0.0728, -0.0083, 1.1187));
        lin = m * lin;
        lin *= wbMul;                     // (11 Dec) the light chosen, where the camera could not be locked to it
        // a colour still below zero is not cut (that tints): it is taken toward grey just enough, its brightness kept
        {
            float Yn = max(dot(lin, float3(0.2126, 0.7152, 0.0722)), 0.0), lo = min(lin.r, min(lin.g, lin.b));
            if (lo < 0.0) lin = Yn + (lin - Yn) * (Yn / max(Yn - lo, 1e-9));
            lin = max(lin, 0.0);
        }
        if (full > 2.5) {
            // (11 Dec, Pulkit's lamp: real film fed the lamp's full light keeps its tone and glow; fed a cut-off picture it
            // is a flat shape) for a real-film stock the light above white is handed on whole, up to 4.3 times white: each
            // colour by itself, plain up to half, then packed evenly into the top half. The film step unpacks it
            // (web_film.msl) and reads its table, which reaches 8 times white. No lift, no squeeze of bright colours.
            // (11 Dec, measured on Pulkit's phone, one still view, 16mm, plain then HDR) the plain picture is not the scene's
            // light: against the HDR picture it is lifted 5 times in the middle and 20 to 40 times in the shadows . The
            // film was always judged on that lifted picture, so on the HDR picture's truer light the same film went black in
            // the shade. Brightness is put on the plain picture's own curve (hdrToPlain: the seven measured points) up to
            // half the plain picture's range; above that it follows the real light, which the plain picture cannot hold:
            // the brightest the HDR picture carries lands near 4 times white. (11 Dec, indoors) each colour by itself, see below.
            float Y3 = dot(lin, float3(0.2126, 0.7152, 0.0722));
            // (11 Dec, first look at it on the phone: the window held its detail, the middle matched the plain picture, but the
            // darkest corners were black with purple blotches) down there the HDR picture has only a handful of steps and
            // its colour is mostly noise, and its black is a hard zero where the plain picture's darkest is about 0.003. So
            // the colour fades to grey over the bottom steps, and the same small floor is put under everything.
            lin = mix(float3(Y3), lin, smoothstep(1.5e-4, 3e-3, Y3));
            // (11 Dec, measured indoors: a barely warm shade, camera red 4 thousandths over neutral, came out red 27 / green 6
            // / blue 5; the plain picture gives the same spot 10/8/8) the lift used to keep each colour's share of the light,
            // so a lift of 20 times in the shade kept a faint tint whole and the film then deepened it: pink, red, purple. The
            // plain picture lifts each colour by its own curve, which softens colour in the dark, and every film was tuned on
            // that. Each colour now goes through the same measured curve by itself. Above half (where the curve is all but
            // straight) nothing changes, so bright colours and lamps keep their colour.
            float3 Lc = float3(hdrToPlain(max(lin.r, 1e-7)), hdrToPlain(max(lin.g, 1e-7)), hdrToPlain(max(lin.b, 1e-7)));
            // (11 Dec, Pulkit's lamp: the shade still read red 36 / green 14 / blue 12 where the plain picture gives 19/10/9)
            // the plain picture also takes some colour out of the dark (a camera does, as its colour there is mostly noise);
            // the HDR picture keeps it all. So does this now: in the shade a third of the colour goes, none from mid-grey up.
            float Yc = dot(Lc, float3(0.2126, 0.7152, 0.0722));
            Lc = max(float3(Yc) + (Lc - float3(Yc)) * mix(0.65, 1.0, smoothstep(0.01, 0.15, Yc)), float3(0.0));
            // (11 Dec, Pulkit: "auto-match") with a bright window or lamp in view the plain picture darkens the whole frame,
            // the fixed curve did not: HDR ran up to 3/4 stop brighter (window 121 vs 91, lamp 106 vs 84; dim room 86 vs 91).
            // The app reads how much of the HDR picture is above white and eases this exposure to match (FilmRenderer).
            Lc *= hdrGain;
            lin = min(Lc + float3(0.0025), float3(4.3));
            float3 gy3 = pow(lin, float3(1.0 / 2.2));
            float3 gv3 = select(0.5 + 0.48 * log(1.0 + 4.0 * (gy3 - 0.5)) / log(1.0 + 4.0 * 1.44), gy3, gy3 < float3(0.5));
            return float4(clamp(gv3, 0.0, 1.0), 1.0);
        }
        // shoulder on brightness only (colour carried along, so skin keeps its red): straight up to half, then the rest
        // eases toward white the way the plain picture's own top does; the brightest the HDR picture holds lands near 0.97
        float Y = dot(lin, float3(0.2126, 0.7152, 0.0722));
        float gy = pow(max(Y, 0.0), 1.0 / 2.2);
        // (8 Dec, window session: buildings outside half as clear as the plain picture's) the top bends slowly and evenly to
        // the very brightest the HDR picture holds, so a window several stops over keeps about twice the steps it had
        float gv = gy < 0.5 ? gy : 0.5 + 0.48 * log(1.0 + 4.0 * (gy - 0.5)) / log(1.0 + 4.0 * 1.44);
        // (8 Dec, session at 2 stops under: whites now matched, but grey 3.5 sat 50 levels under the plain picture's) a lift
        // in the lower middle, nothing at black, nothing at mid-grey and above: the HDR picture's shadows run darker than the plain one's
        const float K = 0.716;
        // (window session: faces came out a third brighter than the plain picture's) the lift is half what the chart asked for
        if (gv < K) gv += 4.45 * gv * gv * (K - gv) * (K - gv);
        float Yc = pow(gv, 2.2);
        lin *= Yc / max(Y, 1e-5);
        // a bright colour past white (the yellow patch) is scaled down whole instead of mixed toward grey, so it keeps its
        // colour: (same session) yellow came out cream
        float top = max(lin.r, max(lin.g, lin.b));
        if (top > 1.0) lin /= top;
        float3 g = pow(clamp(lin, 0.0, 1.0), 1.0 / 2.2);               // as the plain picture arrives: gamma, 0..1
        return float4(g, 1.0);
    }
    float2 c = cTex.sample(s, q).rg - 128.0 / 255.0;
    if (full < 0.5) { y = (y - 16.0 / 255.0) / (219.0 / 255.0); c = c / (224.0 / 255.0); }     // video range; Safari on iPhone gets full range
    float3 rgb = float3(y + 1.5748 * c.y, y - 0.1873 * c.x - 0.4681 * c.y, y + 1.8556 * c.x);
    // (12 Dec, headroom) the camera took this picture darker by `lift` stops so a lamp's glow is not cut off at white; it is
    // brought back up in light, straight to just over half, then bending softly so the camera's white lands just under
    // white: the middle as before, the top fading instead of flat (FilmRenderer.headroomOn)
    if (lift > 0.01) {
        float3 x = pow(clamp(rgb, 0.0, 1.0), float3(2.2)) * exp2(lift);
        const float kn = 0.55;
        x = select(x, kn + (1.0 - kn) * (1.0 - exp(-(x - kn) / (1.0 - kn))), x > kn);
        rgb = pow(clamp(x, 0.0, 1.0), float3(1.0 / 2.2));
    }
    // (11 Dec) the light chosen, done here where the camera could not be locked to it: in light, then back to screen values
    // (11 Dec 19:40, Pulkit: "build this fix in today's colour") the washed-out look was the lamp blob, so today's colour is back
    // (11 Dec, Pulkit: "look at the blown out highlights" on Lamp, then "it's only happening on lamp white balance") the
    // light's colour is done here on a picture that is already cut off at white, so a boosted colour had no room: a white
    // desk went flat cyan. Now the brightness stays the camera's own (the colour shift moves no light up or down), and the
    // brightest part fades back to the camera's white, as a print's brightest parts run to clean paper white.
    if (any(wbMul != float3(1.0))) {
        const float3 L = float3(0.2126, 0.7152, 0.0722);
        float3 l = pow(clamp(rgb, 0.0, 1.0), float3(2.2));
        float3 v = l * wbMul;
        v *= dot(l, L) / max(dot(v, L), 1e-6);
        // (11 Dec 19:05, Pulkit: "highlights are washing off") the fade to white began at 0.55, so every bright part lost
        // the film's light colour and looked washed out. Now only what the camera itself cut off at white (the top tenth)
        // fades to white; everything below keeps its colour.
        v = mix(v, l, smoothstep(0.88, 1.0, max(l.r, max(l.g, l.b))));
        float top = max(v.r, max(v.g, v.b));
        if (top > 1.0) v /= top;
        rgb = pow(clamp(v, 0.0, 1.0), float3(1.0 / 2.2));
    }
    return float4(clamp(rgb, 0.0, 1.0), 1.0);
}
// The finished picture on the screen, fitted inside it.


// ---------- the film strip's glass lens (3 Dec), as the Camera app's mode lens ----------
// Applied to the strip's names. pill = centre x, centre y, half width, half height (points).
// Inside the pill the names are seen slightly enlarged; in a band along its rim, what lies just outside is drawn in and
// bent around the rim's curve, so a letter crossing the edge stretches and curls the way it does under real glass.
[[ stitchable ]] half4 r8Lens(float2 p, SwiftUI::Layer layer, float4 pill, float band, float press) {
    // press (0..1): a finger is on it. Then, as the Health app's tab bar, the lens swells past the strip, magnifies more,
    // bends harder at its rim and splits the light there into a faint rainbow.
    float2 c = pill.xy;
    float2 hsz = pill.zw * float2(1.0 + 0.12 * press, 1.0 + 0.32 * press);
    float2 q = p - c;
    float a = max(hsz.x - hsz.y, 0.0);
    float qx = max(abs(q.x) - a, 0.0);
    float2 e = float2(sign(q.x) * qx, q.y);
    float d = length(e) - hsz.y;                            // < 0 inside the lens
    if (d >= 0.0) return layer.sample(p);
    float2 n = length(e) > 0.001 ? normalize(e) : float2(0.0, sign(q.y));
    float bd = band * (1.0 + 0.6 * press);
    float2 s = c + q / (1.06 + 0.16 * press);               // magnification
    float t = clamp(1.0 + d / bd, 0.0, 1.0);                // 0 deep inside, 1 at the rim
    s += n * bd * t * t * (1.15 + 0.5 * press);             // the rim bends what lies just outside inward
    float disp = press * 2.2 * t;                           // a faint rainbow at the rim while pressed
    half4 g = layer.sample(s);
    half4 r = layer.sample(s + n * disp);
    half4 b = layer.sample(s - n * disp);
    return half4(r.r, g.g, b.b, max(max(r.a, g.a), b.a));
}


// (6 Dec) Easy's split and echo, on the finished picture (styleFS, after presentVS). p.x: 1 split, 2 echo
fragment float4 styleFS(VOut in [[stage_in]], texture2d<float> cur [[texture(0)]], texture2d<float> held [[texture(1)]],
                        texture2d<float> held2 [[texture(2)]], constant float4 &p [[buffer(0)]]) {
    constexpr sampler s(address::clamp_to_edge, filter::linear);
    float2 uv = in.uv;
    // (6 Dec, Pulkit's crystal clips, and the sample he saw) 6 crystal: as if shot through cut crystal. Only the bright
    // points do anything: each facet of the slowly turning crystal bends them somewhere new, split into a pale rainbow,
    // and they spread into soft round blurs; the whole picture gets a light milky haze. p.y: seconds, p.w: height / width
    if (p.x > 5.5) {
        const float3 Y3 = float3(0.2126, 0.7152, 0.0722);
        float t = p.y;
        float2 A = float2(1.0, p.w);                        // offsets in even steps across and down
        float3 c = cur.sample(s, uv).rgb;
        float2 q = uv * A * 2.4, cell = floor(q), bend = float2(0.0);
        float best = 9.0;
        for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
            float2 id = cell + float2(i, j);
            float2 h = fract(sin(float2(dot(id, float2(127.1, 311.7)), dot(id, float2(269.5, 183.3)))) * 43758.5453);
            float2 pt = id + 0.5 + 0.35 * float2(sin(t * 0.5 + h.x * 6.283), cos(t * 0.4 + h.y * 6.283));
            float d = length(q - pt);
            if (d < best) { best = d; bend = (h - 0.5) * 0.18; }
        }
        float3 ghost = float3(0.0);
        for (int k = 0; k < 6; k++) {
            float sc = 1.0 + (float(k) - 2.5) * 0.05;
            float3 g = cur.sample(s, uv + bend * sc / A).rgb;
            float gl = smoothstep(0.72, 1.0, dot(g, Y3));
            float3 hue = mix(float3(1.0), 0.5 + 0.5 * cos(6.283 * (float(k) / 6.0 + float3(0.0, 0.33, 0.67))), 0.55);
            ghost += g * gl * hue;
        }
        ghost /= 3.0;
        float3 bok = float3(0.0), avg = float3(0.0);
        for (int k = 0; k < 12; k++) {
            float a = float(k) * 0.5236;
            float3 g = cur.sample(s, uv + float2(cos(a), sin(a)) * 0.028 / A).rgb;
            bok += g * smoothstep(0.75, 1.0, dot(g, Y3));
            avg += g;
        }
        bok /= 12.0; avg /= 12.0;
        float3 o = c * 0.9 + avg * 0.1 + ghost * 0.9 + bok * 0.8 + 0.01;
        return float4(min(o, float3(1.0)), 1.0);
    }
    // (6 Dec) 3 prism: red now, green and blue from two moments before; still things look normal, moving edges turn rainbow
    if (p.x > 2.5 && p.x < 3.5) {
        return float4(cur.sample(s, uv).r, held.sample(s, uv).g, held2.sample(s, uv).b, 1.0);
    }
    // 4 beat: the frame holds and jumps on the beat; a warm light leak from the corner pulses with each kick (p.z)
    if (p.x > 3.5 && p.x < 4.5) {
        float3 c = held.sample(s, uv).rgb;
        float2 d = (uv - float2(1.05, -0.05)) * float2(1.0, 0.8);
        c += float3(1.0, 0.45, 0.12) * exp(-dot(d, d) * 3.0) * p.z * 0.9;
        return float4(min(c, 1.0), 1.0);
    }
    // 5 burn: the held frame browns, then a hole bubbles open from the middle (p.y seconds since it stuck, p.w height / width)
    if (p.x > 4.5 && p.x < 5.5) {
        if (p.y < 0.0) { return float4(cur.sample(s, uv).rgb, 1.0); }
        float t = p.y;
        float3 c = held.sample(s, uv).rgb;
        float2 a = float2(uv.x - 0.5, (uv.y - 0.5) * p.w);
        float ang = atan2(a.y, a.x);
        float wob = 0.035 * sin(ang * 9.0 + t * 7.0) + 0.02 * sin(ang * 23.0 - t * 11.0);
        float g = max(t - 0.3, 0.0) / 1.6;
        float rad = g * g * 1.3 + (g > 0.0 ? wob * min(g * 4.0, 1.0) : -1.0);
        float d = length(a);
        c = mix(c, c * float3(1.1, 0.72, 0.42), (1.0 - smoothstep(rad, rad + 0.16, d)) * min(t * 2.0, 1.0) * 0.85);
        c = mix(c, float3(1.0, 0.55, 0.1), (1.0 - smoothstep(rad, rad + 0.03, d)));
        c = mix(c, float3(1.0, 0.97, 0.9), (1.0 - smoothstep(rad - 0.045, rad - 0.01, d)));
        return float4(c, 1.0);
    }
    if (p.x < 1.5) {
        // split: the middle of the picture twice, side by side; now on the left, a moment ago on the right, a thin dark seam between
        bool right = uv.x > 0.5;
        float2 q = float2((right ? uv.x - 0.5 : uv.x) + 0.25, uv.y);
        float3 c = right ? held.sample(s, q).rgb : cur.sample(s, q).rgb;
        float seam = smoothstep(0.002, 0.005, abs(uv.x - 0.5));
        return float4(c * seam, 1.0);
    }
    // echo: bright things leave trails that fade, and moving shapes leave a soft ghost
    float3 c = cur.sample(s, uv).rgb, h = held.sample(s, uv).rgb;
    float3 trail = max(c, h * 0.9);
    float3 ghost = mix(c, h, 0.6);
    return float4(mix(trail, ghost, 0.35), 1.0);
}
