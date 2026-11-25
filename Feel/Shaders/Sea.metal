#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// The sea under the moon: one ray-traced picture per pixel, per frame.
//
// A camera stands on a ledge 4.7 m above the lowest tide, looking out to sea. In front of it:
//   the water     four swell trains at the real height and period, with wind chop on top
//   a sea stack   11 m tall, 36 m out, for scale: a 13 ft swell climbs it, a 2 ft one laps its foot
//   a low rock    2.4 m tall: bare at low tide, awash at a king tide
//   the sky       the moon at its real phase and brightness (or the sun by day), stars, thin cloud
// Lengths are metres. x is right, y is up, z is out to sea.

struct SeaP {
    float time;
    float hs;            // significant wave height
    float period;        // seconds between crests
    float4 phase;        // where each swell train is in its cycle (kept by the app, so a change of
                         // period while the dial turns doesn't make the sea jump)
    float level;         // tide: water level above the lowest tide
    float wet;           // how high today's water reaches on the rocks
    float3 light;        // towards the moon (or sun)
    float3 lightCol;     // its colour times its strength
    float3 zenith, horizon, deep;
    float stars;
    float disc;          // 0 nothing in the sky, 1 moon, 2 sun
    float3 phaseDir;     // moon: where the sun is, seen from the moon's face
};

// MARK: Noise

static float sea_hash(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

static float sea_noise(float2 p) {
    float2 i = floor(p), f = fract(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(sea_hash(i), sea_hash(i + float2(1, 0)), u.x),
               mix(sea_hash(i + float2(0, 1)), sea_hash(i + float2(1, 1)), u.x), u.y);
}

static float sea_fbm(float2 p) {
    float v = 0.0, a = 0.5;
    for (int i = 0; i < 4; i++) { v += a * sea_noise(p); p = p * 2.03 + 17.1; a *= 0.5; }
    return v;
}

// MARK: Water

// How the four swell trains differ from the forecast one: period, heading (radians off straight
// in), and share of the height. Scaled so together they add up to the forecast height.
constant float sea_per[4] = {1.00, 0.88, 1.13, 0.78};
constant float sea_ang[4] = {0.26, 0.47, 0.10, 0.64};
constant float sea_wt[4] = {1.00, 0.60, 0.50, 0.35};

/// Swell height at a spot, and (out) how near it is to a crest, 0...1.
static float sea_swell(float2 p, SeaP s, thread float &crest) {
    float h = 0.0, total = 0.0, ridge = 0.0;
    for (int i = 0; i < 4; i++) {
        float T = s.period * sea_per[i];
        // Deep-water wavelength, shortened as the swell feels the bottom near shore (about 5 m
        // deep). Slowing down, it also grows: long-period swell most of all.
        float L = min(1.56 * T * T, T * 7.0);
        float k = 6.2832 / L;
        float a = sea_wt[i] * s.hs / 3.72 * clamp(1.0 + 0.07 * (T - 6.0), 1.0, 2.0);
        float2 d = float2(sin(sea_ang[i]), -cos(sea_ang[i]));       // rolling in towards the camera
        float c = 0.5 + 0.5 * sin(dot(p, d) * k - s.phase[i]);
        // Shoaling swell stands up: narrow, tall crests and long flat troughs, about a level mean.
        float sharp = 1.0 + clamp(a * k * 24.0, 0.0, 2.6);
        float peak = pow(c, sharp);
        h += a * (2.0 * peak - 1.0 + 0.26 * (sharp - 1.0));
        total += a * (1.0 + 0.26 * (sharp - 1.0));
        ridge = max(ridge, peak * sea_wt[i]);
    }
    // The swell has spent itself by the time it reaches the ledge the camera stands on.
    float spent = mix(0.3, 1.0, smoothstep(3.0, 16.0, p.y));
    // Near 1 on the ridge of the main swell, and wherever trains pile up on each other.
    crest = clamp(max(h / max(total, 0.01) * 1.5, ridge * ridge), 0.0, 1.0);
    return h * spent;
}

/// Wind chop: `n` octaves from 19 m waves down to ripples. `grain` is the size of a pixel on the
/// water here, so octaves too fine to see are faded out and don't shimmer.
static float sea_chop(float2 p, SeaP s, int n, float grain) {
    float h = 0.0, L = 19.0;
    float amount = clamp(0.45 + 0.22 * s.hs, 0.45, 1.6);
    for (int i = 0; i < n; i++) {
        float fi = float(i);
        float ang = 0.3 + (sea_hash(float2(fi, 3.7)) - 0.5) * 2.4;
        float2 d = float2(sin(ang), -cos(ang));
        float k = 6.2832 / L;
        float w = sqrt(9.81 * k);
        float fade = smoothstep(0.0, 1.0, L / (grain * 5.0) - 0.3);
        float c = 0.5 + 0.5 * sin(dot(p, d) * k - w * s.time + fi * 1.7);
        h += L * 0.011 * amount * fade * (2.0 * pow(c, 1.4) - 1.0);
        L *= 0.62;
    }
    return h;
}

static float sea_height(float2 p, SeaP s, int octaves, float grain, thread float &crest) {
    return s.level + sea_swell(p, s, crest) + sea_chop(p, s, octaves, grain);
}

// MARK: Rocks

static float sea_stack(float3 p, float3 at, float foot, float top, float girth) {
    float3 q = p - at;
    float up = clamp((q.y - foot) / (top - foot), 0.0, 1.0);
    float r = girth * pow(1.0 - up, 0.55) + 0.35;
    float lumps = (sea_noise(float2(atan2(q.z, q.x) * 2.4, q.y * 0.45) + at.xz) - 0.5) * 1.5
                + (sea_noise(q.xy * 1.6 + q.z * 0.9) - 0.5) * 0.45;
    float d = length(q.xz) - r - lumps * (0.35 + 0.65 * (1.0 - up));
    return max(d, q.y - top) * 0.6;
}

static float sea_rocks(float3 p) {
    float tall = sea_stack(p, float3(-8.5, 0.0, 36.0), -5.0, 11.0, 5.0);
    float low = sea_stack(p, float3(-13.0, 0.0, 24.0), -5.0, 2.4, 3.0);
    return min(tall, low);
}

static float sea_rockHit(float3 ro, float3 rd, float far) {
    float t = 12.0;
    for (int i = 0; i < 56; i++) {
        if (t > far || t > 70.0) return -1.0;
        float d = sea_rocks(ro + rd * t);
        if (d < 0.012 * t * 0.05 + 0.01) return t;
        t += d;
    }
    return -1.0;
}

// MARK: Sky

/// The sky without the disc itself: gradient, glow round the moon or sun, thin cloud, stars.
static float3 sea_sky(float3 rd, SeaP s, bool withStars) {
    float y = max(rd.y, 0.0);
    float3 col = mix(s.horizon, s.zenith, pow(y, 0.42));
    float towards = max(dot(rd, s.light), 0.0);
    col += s.lightCol * (0.22 * pow(towards, 140.0) + 0.035 * pow(towards, 16.0) + 0.006 * pow(towards, 3.0));
    // Thin cloud, catching the light on the side nearest it.
    float2 cp = rd.xz / (y + 0.14) * 1.25 + float2(s.time * 0.006, 0.0);
    float cloud = smoothstep(0.52, 0.92, sea_fbm(cp)) * smoothstep(0.0, 0.16, rd.y);
    float3 cloudCol = s.horizon * 0.9 + s.lightCol * (0.05 + 0.5 * pow(towards, 6.0));
    col = mix(col, cloudCol, cloud * 0.5);
    if (withStars && s.stars > 0.01) {
        float2 sp = rd.xz / (rd.y + 0.35) * 46.0;
        float2 cell = floor(sp);
        float star = sea_hash(cell);
        float2 at = fract(sp) - 0.5 - (float2(sea_hash(cell + 3.1), sea_hash(cell + 7.7)) - 0.5) * 0.7;
        float twinkle = 0.7 + 0.3 * sin(s.time * (1.5 + star * 4.0) + star * 40.0);
        float glint = smoothstep(0.985, 1.0, star) * smoothstep(0.11, 0.0, length(at)) * twinkle;
        col += glint * s.stars * (1.0 - cloud) * smoothstep(0.02, 0.2, rd.y) * float3(0.9, 0.95, 1.0) * 1.6;
    }
    return col;
}

/// The moon (with its phase) or the sun, drawn into the sky.
static float3 sea_disc(float3 rd, float3 col, SeaP s) {
    if (s.disc < 0.5) return col;
    float size = s.disc < 1.5 ? 0.030 : 0.018;                  // a touch larger than life
    float3 right = normalize(cross(float3(0, 1, 0), s.light));
    float3 up = cross(s.light, right);
    float2 uv = float2(dot(rd, right), dot(rd, up)) / size;
    float r2 = dot(uv, uv);
    if (dot(rd, s.light) < 0.0 || r2 > 1.2) return col;
    float edge = smoothstep(1.0, 0.86, r2);
    if (s.disc > 1.5) return mix(col, s.lightCol * 14.0, edge);
    float3 n = float3(uv, sqrt(max(1.0 - r2, 0.0)));
    float lit = smoothstep(-0.03, 0.10, dot(n, s.phaseDir));
    float seas = 0.55 + 0.45 * smoothstep(0.38, 0.62, sea_fbm(uv * 1.7 + 4.0));
    float limb = 0.75 + 0.25 * n.z;
    float3 face = float3(1.0, 0.96, 0.88) * seas * limb * (lit * 1.25 + 0.01);
    return mix(col, face, edge);
}

// MARK: The picture

static float3 sea_render(float2 position, float2 size, SeaP s) {
    // Camera: on a ledge, looking a little down and out to sea.
    float2 uv = (position - 0.5 * size) / size.y;
    float3 ro = float3(0.0, 4.7, 0.0);
    float3 fw = normalize(float3(0.0, -0.06, 1.0));
    float3 rt = normalize(cross(float3(0, 1, 0), fw));
    float3 up = cross(fw, rt);
    // The card is wide; filling a whole portrait screen, the view opens out so the stack, the moon
    // and its path on the water all stay in the picture.
    float fov = 0.78 * clamp(1.25 * size.y / size.x, 1.0, 2.05);
    float3 rd = normalize(fw + (uv.x * rt - uv.y * up) * fov);
    float pixel = fov / size.y;                                   // radians a pixel covers

    float reach = s.hs * 1.8 + 0.6;                              // the tallest the water gets
    float crest = 0.0;

    // Find the water.
    float tw = -1.0;
    if (rd.y < -0.002) {
        float top = s.level + reach;
        float t = max((ro.y - top) / -rd.y, 0.0);
        float above = ro.y + rd.y * t - sea_height((ro + rd * t).xz, s, 3, 1.0, crest);
        for (int i = 0; i < 84; i++) {
            if (t > 330.0) break;
            float step = 0.22 + 0.034 * t;
            float t2 = t + step;
            float3 p2 = ro + rd * t2;
            float h2 = p2.y - sea_height(p2.xz, s, 3, 1.0, crest);
            if (h2 < 0.0) {
                float a = t, b = t2;
                for (int j = 0; j < 6; j++) {
                    float m = 0.5 * (a + b);
                    float3 pm = ro + rd * m;
                    if (pm.y - sea_height(pm.xz, s, 3, 1.0, crest) < 0.0) b = m; else a = m;
                }
                tw = 0.5 * (a + b);
                break;
            }
            t = t2;
            above = h2;
        }
        if (tw < 0.0) tw = (ro.y - s.level) / -rd.y;             // far water: flat to the horizon
    }

    float tr = sea_rockHit(ro, rd, tw > 0.0 ? tw : 1e5);
    float3 col;
    float dist = 0.0;
    float3 ambient = mix(s.horizon, s.zenith, 0.5);

    if (tr > 0.0) {
        // Rock: dark basalt, wet and glossy up to today's high-water mark.
        float3 p = ro + rd * tr;
        float2 e = float2(0.03, 0.0);
        float3 n = normalize(float3(sea_rocks(p + e.xyy) - sea_rocks(p - e.xyy),
                                    sea_rocks(p + e.yxy) - sea_rocks(p - e.yxy),
                                    sea_rocks(p + e.yyx) - sea_rocks(p - e.yyx)));
        float grain = sea_fbm(p.xy * 1.3 + p.z);
        float3 rock = float3(0.050, 0.046, 0.044) * (0.6 + 0.8 * grain);
        float wetLine = s.wet + (sea_noise(p.xz * 0.8) - 0.5) * 0.7;
        float wet = smoothstep(wetLine + 0.5, wetLine - 0.3, p.y);
        rock *= mix(1.0, 0.45, wet);
        float diffuse = max(dot(n, s.light), 0.0);
        col = rock * (s.lightCol * diffuse * 1.6 + ambient * (0.55 + 0.45 * n.y));
        float3 r = reflect(rd, n);
        col += s.lightCol * pow(max(dot(r, s.light), 0.0), 36.0) * (0.05 + 0.55 * wet);
        col += sea_sky(float3(r.x, abs(r.y), r.z), s, false) * 0.05 * wet;
        // White water climbing the rock where the swell meets it.
        float c2 = 0.0;
        float surf = sea_height(p.xz, s, 3, 1.0, c2);
        float wash = smoothstep(surf + 0.5 + 1.6 * c2 * s.hs, surf, p.y) * smoothstep(0.4, 2.2, s.hs)
                   * (0.45 + 0.55 * sea_fbm(p.xy * 1.2 + float2(0.0, -s.time * 1.5)));
        col = mix(col, (s.lightCol * 0.55 + ambient) * 0.8, clamp(wash, 0.0, 1.0) * 0.85);
        dist = tr;
    } else if (tw > 0.0) {
        // Water.
        float3 p = ro + rd * tw;
        float grain = max(tw * pixel, 0.012);
        // Seen at a low angle, a pixel covers a long strip of water: fade detail finer than that.
        float strip = grain / max(-rd.y, 0.07) * 0.45;
        float e = grain * 1.5;
        float c0, c1;
        float hx = sea_height(p.xz + float2(e, 0), s, 10, strip, c0) - sea_height(p.xz - float2(e, 0), s, 10, strip, c1);
        float hz = sea_height(p.xz + float2(0, e), s, 10, strip, c0) - sea_height(p.xz - float2(0, e), s, 10, strip, c1);
        float3 n = normalize(float3(-hx, 2.0 * e, -hz));
        sea_swell(p.xz, s, crest);

        float facing = clamp(dot(n, -rd), 0.0, 1.0);
        float fresnel = 0.02 + 0.98 * pow(1.0 - facing, 5.0);
        float3 r = reflect(rd, n);
        r.y = abs(r.y);
        float3 mirror = sea_sky(r, s, false);
        // The rocks, dark in the mirror.
        float3 rp = p + r * 1.0;
        float shade = 1.0;
        for (int i = 0; i < 5; i++) { shade = min(shade, smoothstep(0.0, 1.6, sea_rocks(rp))); rp += r * 4.0; }
        mirror *= 0.15 + 0.85 * shade;

        // Light inside the water: deep colour, and a green glow through the thin crests facing the light.
        float3 body = s.deep * (0.5 + 0.5 * max(dot(n, s.light), 0.0)) + s.deep * ambient * 2.0;
        float3 flat = normalize(float3(s.light.x, 0.0, s.light.z));
        float through = pow(max(dot(rd, flat), 0.0), 3.0) * crest * crest;
        body += float3(0.03, 0.16, 0.14) * s.lightCol * through * 0.8;
        col = mix(body, mirror, fresnel);
        col *= 1.0 - 0.35 * crest * smoothstep(0.5, 3.0, s.hs) * (1.0 - fresnel);

        // The glitter path: the moon broken into a thousand sparks by the chop.
        float glint = max(dot(r, s.light), 0.0);
        float sparkle = 0.6 + 0.8 * sea_noise(p.xz * 3.1 + s.time * 1.3) * smoothstep(0.5, 0.05, grain);
        col += s.lightCol * shade * (pow(glint, 520.0) * 26.0 * sparkle + pow(glint, 70.0) * 1.3 + pow(glint, 12.0) * 0.10);

        // Foam: on the crests of big swell, and churning round the rocks.
        float big = smoothstep(0.9, 3.2, s.hs);
        float lace = sea_fbm(p.xz * 0.38 + float2(0.0, s.time * 0.35));
        float fine = sea_fbm(p.xz * 1.9 + float2(s.time * 0.2, -s.time * 0.3));
        float cap = smoothstep(0.70, 0.96, crest) * smoothstep(0.36, 0.60, lace) * smoothstep(0.25, 0.55, fine);
        float streaks = smoothstep(0.35, 0.75, crest) * smoothstep(0.54, 0.72, sea_fbm(p.xz * float2(0.9, 0.22) + float2(1.7, s.time * 0.5)))
                      * smoothstep(0.30, 0.60, fine);
        float foam = (0.85 * cap + 0.4 * streaks) * big;
        float nearRock = sea_rocks(float3(p.x, p.y + 0.3, p.z));
        float churn = smoothstep(2.2 + 1.3 * s.hs, 0.0, nearRock) * smoothstep(0.25, 1.6, s.hs)
                    * smoothstep(0.30, 0.62, sea_fbm(p.xz * 0.8 + float2(s.time * 0.5, -s.time * 0.7)));
        foam = clamp(foam + churn * smoothstep(0.2, 0.6, fine + 0.15), 0.0, 1.0);
        float3 white = (s.lightCol * 0.55 * (0.3 + 0.7 * max(dot(n, s.light), 0.0)) + ambient * 0.9) * (0.65 + 0.5 * fine);
        col = mix(col, white, foam * 0.85);
        dist = tw;
    } else {
        col = sea_disc(rd, sea_sky(rd, s, true), s);
    }

    // Spray thrown up where the swell breaks on the seaward face of the stack.
    float3 front = float3(-7.2, s.level, 39.5);
    float cR = 0.0;
    sea_swell(front.xz, s, cR);
    float burst = smoothstep(0.30, 0.85, cR) * smoothstep(0.9, 3.0, s.hs);
    if (burst > 0.001) {
        float tc = dot(front - ro, rd);
        if (dist <= 0.0 || tc < dist + 3.0) {
            float3 q = ro + rd * tc - front;
            float tallness = 3.0 + s.hs * 3.2 * burst;
            float wide = 2.4 + 2.6 * burst;
            float puff = sea_fbm(q.xy * 0.55 + float2(0.0, -s.time * 2.2));
            float mist = exp(-dot(q.xz, q.xz) / (wide * wide)) * pow(smoothstep(tallness, 0.0, q.y), 1.6) * smoothstep(-1.5, 0.5, q.y)
                       * smoothstep(0.22, 0.65, puff);
            col = mix(col, s.lightCol * 0.7 + ambient * 1.2, clamp(mist * burst * 1.3, 0.0, 0.8));
        }
    }

    // Sea haze: far water melts into the horizon.
    if (dist > 0.0) col = mix(col, s.horizon * 1.02, 1.0 - exp(-dist * 0.0011));
    return col;
}

[[ stitchable ]] half4 moonlitSea(float2 position, half4 color, float2 size, float time,
                                  float hs, float period, float4 phase, float level, float wet,
                                  float3 light, float3 lightCol, float3 zenith, float3 horizon, float3 deep,
                                  float stars, float disc, float3 phaseDir, float exposure) {
    SeaP s;
    s.time = time; s.hs = hs; s.period = period; s.phase = phase; s.level = level; s.wet = wet;
    s.light = normalize(light); s.lightCol = lightCol;
    s.zenith = zenith; s.horizon = horizon; s.deep = deep;
    s.stars = stars; s.disc = disc; s.phaseDir = normalize(phaseDir);

    float3 col = sea_render(position, size, s);
    // Film response, a soft vignette, and a breath of grain so the dark isn't flat.
    col = 1.0 - exp(-col * exposure);
    col = pow(col, float3(1.0 / 2.2));
    float2 v = position / size - 0.5;
    col *= 1.0 - 0.35 * dot(v, v);
    col += (sea_hash(position + fract(time) * 91.7) - 0.5) * 0.012;
    return half4(half3(clamp(col, 0.0, 1.0)), 1.0) * color.a;
}
