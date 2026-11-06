#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// MARK: - Noise

static float hash21(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

static float2 hash22(float2 p) {
    float n = hash21(p);
    return float2(n, hash21(p + n + 17.17));
}

static float vnoise(float2 p) {
    float2 i = floor(p), f = fract(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash21(i), hash21(i + float2(1, 0)), u.x),
               mix(hash21(i + float2(0, 1)), hash21(i + float2(1, 1)), u.x), u.y);
}

static float fbm(float2 p) {
    float v = 0.0, a = 0.5;
    for (int i = 0; i < 5; i++) { v += a * vnoise(p); p = p * 2.03 + 17.1; a *= 0.5; }
    return v;
}

static float noise1(float x) {
    float i = floor(x), f = fract(x);
    float u = f * f * (3.0 - 2.0 * f);
    return mix(hash21(float2(i, 0.37)), hash21(float2(i + 1.0, 0.37)), u);
}

static float ridge1(float x, float seed) {
    float v = 0.0, a = 0.5;
    for (int i = 0; i < 5; i++) { v += a * noise1(x + seed); x *= 2.1; seed += 11.3; a *= 0.5; }
    return v;
}

// MARK: - Landscape (placeholder scene until we ship photoreal art)
//
// daylight: 0 night … 1 full day      dusk: 0 … 1 warm low-sun glow
// cloud:    0 … 1 cover               mist: 0 … 1 valley fog
// rain:     0 … 1

[[ stitchable ]] half4 landscape(float2 pos, half4 color, float2 size, float time,
                                 float daylight, float dusk, float cloud, float mist, float rain) {
    float2 uv = pos / size;
    float x = uv.x * (size.x / size.y);

    // Sky
    float3 nightTop = float3(0.012, 0.018, 0.040), nightHor = float3(0.045, 0.060, 0.100);
    float3 dayTop   = float3(0.30, 0.45, 0.66),    dayHor   = float3(0.72, 0.78, 0.84);
    float3 duskTop  = float3(0.18, 0.17, 0.32),    duskHor  = float3(0.96, 0.58, 0.40);
    float hz = smoothstep(0.0, 0.55, uv.y);
    float3 top = mix(mix(nightTop, dayTop, daylight), duskTop, dusk * 0.7);
    float3 hor = mix(mix(nightHor, dayHor, daylight), duskHor, dusk * 0.8);
    float3 sky = mix(top, hor, hz);
    float grey = dot(sky, float3(0.3, 0.5, 0.2));
    sky = mix(sky, float3(grey) * mix(0.85, 1.05, daylight), cloud * 0.75);

    // Clouds
    float c = fbm(float2(x * 1.6 + time * 0.006, uv.y * 3.5));
    float cl = smoothstep(0.45 - cloud * 0.35, 0.85, c) * (1.0 - hz * 0.6);
    float3 cloudCol = mix(float3(0.07, 0.08, 0.11), float3(0.86, 0.87, 0.90), daylight);
    cloudCol = mix(cloudCol, float3(0.96, 0.66, 0.55), dusk * 0.5);
    sky = mix(sky, cloudCol, cl * (0.35 + cloud * 0.6));

    // Stars on clear nights
    sky += step(0.9975, hash21(floor(pos * 0.5))) * (1.0 - daylight) * (1.0 - cloud) * (1.0 - hz) * 0.8;

    float3 fogCol = mix(hor, float3(0.78, 0.80, 0.82) * mix(0.10, 1.0, daylight), 0.5);
    float3 col = sky;

    // Ridges, far to near, with atmospheric perspective and drifting valley mist
    const int N = 5;
    for (int i = 0; i < N; i++) {
        float fi = float(i) / float(N - 1);
        float base = mix(0.44, 0.80, fi);
        float amp  = mix(0.10, 0.22, fi);
        float freq = mix(1.2, 2.6, fi);
        float trees = (noise1(x * mix(24.0, 110.0, fi) + float(i) * 5.0) - 0.5) * mix(0.002, 0.024, fi);
        float ridgeY = base - amp * ridge1(x * freq + fi * 7.0, float(i) * 31.7) + trees;

        if (uv.y > ridgeY) {
            float3 layer = mix(float3(0.11, 0.17, 0.15), float3(0.018, 0.035, 0.030), fi);
            layer *= mix(0.10, 1.0, daylight);
            layer = mix(layer, layer * float3(1.35, 0.95, 0.80), dusk * 0.4);
            float tex = fbm(float2(x, uv.y) * mix(6.0, 34.0, fi));
            layer *= 0.72 + 0.55 * tex;
            float atm = mix(0.80, 0.10, fi);
            atm = mix(atm, 1.0, mist * 0.55 * (1.0 - fi * 0.6));
            col = mix(layer, fogCol, saturate(atm));
        }

        float band = exp(-abs(uv.y - ridgeY - 0.02) * mix(30.0, 12.0, fi));
        float drift = fbm(float2(x * 3.0 - time * 0.02 * (1.0 + fi), uv.y * 8.0 + float(i)));
        col = mix(col, fogCol, saturate(band * drift * mist * 1.1));
    }

    // Rain streaks in the air. y grows downward, so subtracting time makes them fall.
    if (rain > 0.0) {
        float k = floor(x * 170.0 + uv.y * 14.0);
        float r1 = hash21(float2(k, 3.1)), r2 = hash21(float2(k, 8.3));
        float s = step(fract(uv.y * 2.5 - time * 2.4 * (0.7 + r1) + r2 * 7.0), 0.10) * step(0.80, r2);
        col += s * rain * mix(0.05, 0.18, daylight);
    }

    // Vignette + grain
    float2 d = uv - 0.5;
    col *= 1.0 - 0.45 * dot(d, d);
    col += (hash21(pos + fract(time) * 91.0) - 0.5) * 0.018;

    return half4(half3(saturate(col)), 1.0h);
}

// MARK: - Live atmosphere over a painting
//
// Keeps a still painting breathing: drifting mist banks and falling rain on top of it.

[[ stitchable ]] half4 paintingAtmosphere(float2 pos, SwiftUI::Layer layer, float2 size, float time,
                                          float daylight, float mist, float rain) {
    float3 col = float3(layer.sample(pos).rgb);
    float2 uv = pos / size;

    // Mist banks drifting sideways, densest around the skyline band
    float bandY = exp(-pow((uv.y - 0.5) * 3.2, 2.0));
    float drift = fbm(float2(uv.x * 2.2 - time * 0.015, uv.y * 5.0 + time * 0.004));
    float3 mistCol = mix(float3(0.10, 0.11, 0.14), float3(0.82, 0.84, 0.86), daylight);
    col = mix(col, mistCol, saturate(smoothstep(0.35, 0.85, drift) * bandY * mist * 0.55));

    // Rain, falling: y grows downward, so the phase subtracts time.
    if (rain > 0.0) {
        float x = uv.x * (size.x / size.y);
        float k = floor(x * 170.0 + uv.y * 14.0);
        float r1 = hash21(float2(k, 3.1)), r2 = hash21(float2(k, 8.3));
        float s = step(fract(uv.y * 2.5 - time * 2.4 * (0.7 + r1) + r2 * 7.0), 0.10) * step(0.80, r2);
        col += s * rain * mix(0.06, 0.16, daylight);
    }
    return half4(half3(saturate(col)), 1.0h);
}

// MARK: - Foggy glass
//
// fog:   0 … 1 how steamed-up the glass is
// drops: 0 … 1 density of condensation beads
// rain:  0 … 1 sliding raindrops with clear trails
// frost: 0 … 1 ice crystals (below freezing)
// wipes: [x, y, ageSeconds] × n, finger trail. Fog creeps back as age grows.

static float sampleDrop(float2 dv, float rad, thread float2 &offset, thread float &rim, thread float &hl) {
    dv.y *= dv.y > 0.0 ? 0.85 : 1.05;           // gravity: slightly heavier bottom
    float d = length(dv) / rad;
    if (d >= 1.0) return 0.0;
    float2 n = dv / rad;
    float z = sqrt(max(0.0, 1.0 - d * d));
    offset = -n * rad * 1.4 * (1.0 - z * 0.3); // lens flips the world behind it
    rim = smoothstep(0.65, 1.0, d);
    hl = max(hl, smoothstep(0.35, 0.0, length(n - float2(-0.35, -0.42))));
    return smoothstep(1.0, 0.82, d);
}

[[ stitchable ]] half4 foggyGlass(float2 pos, SwiftUI::Layer layer, float2 size, float time,
                                  float fog, float drops, float rain, float frost,
                                  device const float *wipes, int count) {
    float3 clear = float3(layer.sample(pos).rgb);

    // Frosted look: golden-angle spiral blur + milky scatter
    float3 acc = float3(0.0);
    float jitter = hash21(pos) * 6.2831;
    const int TAPS = 14;
    for (int i = 0; i < TAPS; i++) {
        float fi = float(i);
        float r = sqrt((fi + 0.5) / float(TAPS)) * 16.0;
        float a = fi * 2.39996 + jitter;
        acc += float3(layer.sample(pos + float2(cos(a), sin(a)) * r).rgb);
    }
    float3 blurred = acc / float(TAPS);
    float lum = dot(blurred, float3(0.30, 0.59, 0.11));
    float3 frosted = blurred * 0.72 + float3(0.80, 0.84, 0.88) * (0.05 + lum * 0.55);

    // Patchy fog field with fine speckle
    float n = fbm(pos * 0.006 + float2(0.0, time * 0.01));
    float m = fog * smoothstep(0.15, 0.75, n * 0.6 + 0.45);
    m *= 0.86 + 0.28 * vnoise(pos * 0.9);

    // Finger wipes
    float wiped = 0.0;
    for (int i = 0; i + 2 < count; i += 3) {
        float age = wipes[i + 2];
        if (age > 30.0) continue;
        float d = distance(pos, float2(wipes[i], wipes[i + 1]));
        float edge = 34.0 + 8.0 * vnoise(pos * 0.08);
        float k = 1.0 - smoothstep(edge * 0.55, edge, d);
        float regrow = smoothstep(3.0, 14.0, age + n * 5.0);
        wiped = max(wiped, k * (1.0 - regrow));
    }
    m *= 1.0 - wiped;

    // Drops
    float2 offset = float2(0.0);
    float dropMask = 0.0, rim = 0.0, hl = 0.0, trail = 0.0;

    // Condensation beads (static)
    float cell = 26.0;
    float2 gi = floor(pos / cell);
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            float2 id = gi + float2(x, y);
            if (hash21(id + 3.7) < 1.0 - drops * 0.75) continue;
            float rad = mix(2.5, 9.0, pow(hash21(id + 9.1), 2.0)) * (0.7 + drops * 0.5);
            float2 c = (id + 0.2 + hash22(id) * 0.6) * cell;
            float2 o; float r0 = 0.0;
            float mk = sampleDrop(pos - c, rad, o, r0, hl);
            if (mk > dropMask) { dropMask = mk; offset = o; rim = r0; }
        }
    }

    // Sliding raindrops with clear trails
    if (rain > 0.0) {
        float colW = 34.0;
        float ci = floor(pos.x / colW);
        for (int k = -1; k <= 1; k++) {
            float cidx = ci + float(k);
            float r1 = hash21(float2(cidx, 1.3)), r2 = hash21(float2(cidx, 7.7));
            if (r1 > rain * 0.8 + 0.1) continue;
            float speed = mix(60.0, 220.0, r2);
            float period = size.y + 300.0;
            float cy = fmod(time * speed + r1 * period * 3.0, period) - 150.0;
            float cx = (cidx + 0.5) * colW + (r2 - 0.5) * colW * 0.5;
            float rad = mix(4.0, 8.0, r2);
            float2 dv = pos - float2(cx, cy);

            float trailLen = mix(80.0, 260.0, r1);
            if (dv.y < 0.0 && dv.y > -trailLen) {
                float along = 1.0 + dv.y / trailLen;                 // 1 at drop … 0 at tail
                float w = rad * 0.5 * (0.5 + 0.5 * along);
                float wob = (vnoise(float2(cidx, pos.y * 0.05)) - 0.5) * 4.0;
                trail = max(trail, (1.0 - smoothstep(w * 0.5, w, abs(dv.x - wob))) * along);
            }
            float2 o; float r0 = 0.0;
            float mk = sampleDrop(dv, rad, o, r0, hl);
            if (mk > dropMask) { dropMask = mk; offset = o; rim = r0; }
        }
    }
    m *= 1.0 - trail * 0.9;

    float3 col = mix(clear, frosted, saturate(m));

    // Frost crystals
    if (frost > 0.0) {
        float f = pow(1.0 - abs(vnoise(pos * 0.035) * 2.0 - 1.0), 6.0)
                + pow(1.0 - abs(vnoise(pos * 0.09 + 5.0) * 2.0 - 1.0), 8.0) * 0.6;
        col = mix(col, float3(0.86, 0.91, 0.96) * (0.25 + lum), saturate(f * frost * 0.55 * (0.4 + m)));
    }

    // Water: clear lens onto the scene, dark edge, specular glint
    if (dropMask > 0.0) {
        float3 through = float3(layer.sample(pos + offset).rgb) * 1.08 + 0.025;
        float3 dcol = mix(through, through * 0.6, rim * 0.6) + hl * 0.5;
        col = mix(col, dcol, dropMask);
    }

    return half4(half3(saturate(col)), 1.0h);
}
