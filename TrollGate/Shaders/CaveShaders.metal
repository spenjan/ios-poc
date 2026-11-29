#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// MARK: - Noise

static float hash21(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

static float vnoise(float2 p) {
    float2 i = floor(p), f = fract(p);
    float a = hash21(i), b = hash21(i + float2(1, 0));
    float c = hash21(i + float2(0, 1)), d = hash21(i + float2(1, 1));
    float2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

static float fbm(float2 p) {
    float v = 0.0, a = 0.5;
    for (int i = 0; i < 5; i++) {
        v += a * vnoise(p);
        p = p * 2.03 + float2(1.7, 9.2);
        a *= 0.5;
    }
    return v;
}

static float rockHeight(float2 uv) {
    float warp = fbm(uv * 2.0);
    return fbm(uv * 5.0 + warp * 1.8);
}

// MARK: - Cave wall: procedural rock, bump-mapped and lit by a flickering torch.

[[ stitchable ]] half4 caveWall(float2 pos, half4 color, float2 size, float time, float2 light, float flicker, float open) {
    float2 uv = pos / size.y;
    float aspect = size.x / size.y;
    float floorY = 0.8;

    float3 albedo;
    float3 normal;
    float h = rockHeight(uv);

    if (uv.y < floorY) {
        // Bump-mapped wall: normal from finite differences of the height field.
        float e = 0.0025;
        float hx = rockHeight(uv + float2(e, 0));
        float hy = rockHeight(uv + float2(0, e));
        normal = normalize(float3((h - hx) / e * 0.035, (h - hy) / e * 0.035, 1.0));
        float strata = 0.5 + 0.5 * sin(uv.y * 40.0 + h * 8.0);
        albedo = mix(float3(0.16, 0.12, 0.1), float3(0.42, 0.34, 0.28), h) * (0.85 + 0.15 * strata);
        // Cracks.
        float crack = smoothstep(0.03, 0.0, abs(vnoise(uv * 7.0 + h) - 0.5));
        albedo *= 1.0 - crack * 0.6;
        // Wet streaks under the stalactites glisten.
        float wet = smoothstep(0.6, 1.0, vnoise(float2(uv.x * 22.0, uv.y * 1.5)));
        albedo = mix(albedo, albedo * 0.6, wet * 0.5);
    } else {
        // Floor: flatter, receding.
        float depth = (uv.y - floorY) / (1.0 - floorY);
        float2 fuv = float2(uv.x / (0.3 + depth), depth * 4.0);
        float fh = fbm(fuv * 3.0);
        normal = normalize(float3(0.0, -0.8, 0.6) + float3(fh - 0.5, 0, 0) * 0.6);
        albedo = mix(float3(0.12, 0.09, 0.08), float3(0.3, 0.24, 0.2), fh);
    }

    // Distant exit opens when the troll relents: cool daylight from the back.
    float2 exitC = float2(aspect * 0.5, 0.48);
    float exitD = length((uv - exitC) * float2(1.0, 0.7));
    float exitMask = smoothstep(0.22, 0.16, exitD + (vnoise(uv * 12.0) - 0.5) * 0.05) * open;

    // Torch: point light slightly in front of the wall.
    float2 lp = light / size.y;
    float3 L = float3(lp - uv, 0.18);
    float dist = length(L);
    L /= dist;
    float diffuse = max(dot(normal, float3(L.x, L.y, L.z)), 0.0);
    float atten = flicker / (1.0 + dist * dist * 9.0);
    float3 torchColor = float3(1.0, 0.62, 0.3);
    float3 col = albedo * (0.05 + diffuse * atten * 2.4 * torchColor);
    // Specular glints on wet rock.
    float3 H = normalize(L + float3(0, 0, 1));
    col += pow(max(dot(normal, H), 0.0), 40.0) * atten * 0.5 * torchColor;

    // Daylight from the exit spills across everything.
    col += albedo * float3(0.5, 0.7, 1.0) * open * 0.6 / (1.0 + exitD * exitD * 20.0);
    col = mix(col, float3(0.85, 0.92, 1.0), exitMask);

    // Stalactites: dark teeth hanging from the ceiling.
    float column = uv.x * 9.0;
    float tooth = 1.0 - abs(fract(column) - 0.5) * 2.0;
    float len = 0.05 + 0.13 * pow(hash21(float2(floor(column), 3.0)), 2.0);
    float stal = step(uv.y, len * pow(tooth, 1.6));
    col = mix(col, float3(0.04, 0.03, 0.03) + albedo * atten * 0.4, stal);

    // Vignette.
    float2 vc = pos / size - 0.5;
    col *= 1.0 - dot(vc, vc) * 1.4;
    return half4(half3(col), 1.0);
}

// MARK: - Relighting a flat vector troll

// The troll is drawn flat; this shader samples its alpha around each pixel to derive an
// edge normal, then adds warm rim light from the torch side and darkens the far side.
[[ stitchable ]] half4 torchRelight(float2 pos, SwiftUI::Layer layer, float2 light, float flicker, float rimBoost) {
    half4 c = layer.sample(pos);
    if (c.a < 0.004) return c;

    float r = 5.0;
    float ax = layer.sample(pos + float2(r, 0)).a - layer.sample(pos - float2(r, 0)).a;
    float ay = layer.sample(pos + float2(0, r)).a - layer.sample(pos - float2(0, r)).a;
    float R = 16.0;
    float bx = layer.sample(pos + float2(R, 0)).a - layer.sample(pos - float2(R, 0)).a;
    float by = layer.sample(pos + float2(0, R)).a - layer.sample(pos - float2(0, R)).a;

    float2 toLight = normalize(light - pos);
    float2 edgeN = -float2(ax, ay);
    float edge = length(edgeN);
    float rim = edge > 0.001 ? saturate(dot(edgeN / edge, toLight)) * saturate(edge * 1.6) : 0.0;
    // Broad form shading from the wider kernel gives the head some roundness.
    float2 formN = -float2(bx, by);
    float form = 0.5 + 0.5 * dot(formN, toLight);

    float dist = length(light - pos) / 600.0;
    float atten = flicker / (1.0 + dist * dist * 2.5);
    float3 base = float3(c.rgb);
    float3 lit = base * (0.22 + atten * (0.55 + 0.65 * form)) * float3(1.0, 0.78, 0.58);
    lit += float3(1.0, 0.55, 0.2) * rim * atten * (1.1 + rimBoost) * float(c.a);
    return half4(half3(lit), c.a);
}

// MARK: - Flame

[[ stitchable ]] half4 flame(float2 pos, half4 color, float2 size, float time, float intensity) {
    float2 uv = pos / size;
    float2 p = float2((uv.x - 0.5) * 2.0, 1.0 - uv.y);
    float n = fbm(float2(p.x * 3.0, p.y * 3.5 - time * 3.8));
    float n2 = vnoise(float2(p.x * 6.0, p.y * 5.0 - time * 6.0));
    float width = (1.0 - p.y) * 0.5 + 0.06;
    float x = p.x + (n - 0.5) * 0.7 * p.y;
    float shape = 1.0 - smoothstep(0.0, width, abs(x));
    shape *= smoothstep(1.05, 0.25, p.y + (n2 - 0.5) * 0.45) * smoothstep(0.0, 0.1, p.y);
    float3 col = mix(float3(0.85, 0.15, 0.02), float3(1.0, 0.75, 0.25), pow(shape, 1.2));
    col = mix(col, float3(1.0, 1.0, 0.85), pow(shape, 4.0));
    float a = saturate(shape * 1.5) * intensity;
    return half4(half3(col * a), half(a));
}

// MARK: - Heat haze above the flame

[[ stitchable ]] float2 heatHaze(float2 pos, float2 source, float time, float strength) {
    float2 d = pos - source;
    float above = smoothstep(30.0, -40.0, d.y);   // only above (and a bit beside) the flame
    float fall = exp(-(d.x * d.x) / (2.0 * 55.0 * 55.0)) * exp(-(d.y * d.y) / (2.0 * 150.0 * 150.0)) * above;
    float wave = sin(pos.y * 0.09 + time * 9.0) * cos(pos.x * 0.04 + time * 4.0);
    return pos + float2(wave * strength * fall, wave * strength * 0.4 * fall);
}
