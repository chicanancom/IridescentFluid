#include <metal_stdlib>
using namespace metal;

struct FluidUniforms {
    float2 resolution;
    float2 mouse;
    float time;
    float waveScale;
    float blur;
    float darkness;
    float grain;
    float iridescence;
    float audioBass;
    float audioMid;
    float4 c0;
    float4 c1;
    float4 c2;
    float4 c3;
    float4 c4;
};

struct VertexOut {
    float4 position [[position]];
    float2 texCoord;
};

vertex VertexOut vertex_main(uint vertexID [[vertex_id]]) {
    constexpr float2 positions[6] = {
        float2(-1.0, -1.0),
        float2( 1.0, -1.0),
        float2(-1.0,  1.0),
        float2(-1.0,  1.0),
        float2( 1.0, -1.0),
        float2( 1.0,  1.0)
    };
    VertexOut out;
    out.position = float4(positions[vertexID], 0.0, 1.0);
    out.texCoord = float2((positions[vertexID].x + 1.0) * 0.5, 1.0 - (positions[vertexID].y + 1.0) * 0.5);
    return out;
}

inline float3 mod289(float3 x) {
    return x - 289.0 * floor(x / 289.0);
}

inline float4 mod289(float4 x) {
    return x - 289.0 * floor(x / 289.0);
}

inline float4 permute(float4 x) {
    return mod289(((x * 34.0) + 1.0) * x);
}

inline float4 taylorInvSqrt(float4 r) {
    return 1.79284291400159 - 0.85373472095314 * r;
}

float snoise(float3 v) {
    const float2 C = float2(1.0 / 6.0, 1.0 / 3.0);
    const float4 D = float4(0.0, 0.5, 1.0, 2.0);

    float3 i  = floor(v + dot(v, C.yyy));
    float3 x0 = v - i + dot(i, C.xxx);

    float3 g = step(x0.yzx, x0.xyz);
    float3 l = 1.0 - g;
    float3 i1 = min(g.xyz, l.zxy);
    float3 i2 = max(g.xyz, l.zxy);

    float3 x1 = x0 - i1 + 1.0 * C.xxx;
    float3 x2 = x0 - i2 + 2.0 * C.xxx;
    float3 x3 = x0 - 1.0 + 3.0 * C.xxx;

    i = mod289(i);
    float4 p = permute(permute(permute(
                i.z + float4(0.0, i1.z, i2.z, 1.0))
              + i.y + float4(0.0, i1.y, i2.y, 1.0))
              + i.x + float4(0.0, i1.x, i2.x, 1.0));

    float n_ = 1.0 / 7.0;
    float3 ns = n_ * D.wyz - D.xzx;

    float4 j = p - 49.0 * floor(p * ns.z * ns.z);
    float4 x_ = floor(j * ns.z);
    float4 y_ = floor(j - 7.0 * x_);

    float4 x = x_ * ns.x + ns.yyyy;
    float4 y = y_ * ns.x + ns.yyyy;
    float4 h = 1.0 - abs(x) - abs(y);

    float4 b0 = float4(x.xy, y.xy);
    float4 b1 = float4(x.zw, y.zw);

    float4 s0 = floor(b0) * 2.0 + 1.0;
    float4 s1 = floor(b1) * 2.0 + 1.0;
    float4 sh = -step(h, float4(0.0));

    float4 a0 = b0.xzyw + s0.xzyw * sh.xxyy;
    float4 a1 = b1.xzyw + s1.xzyw * sh.zzww;

    float3 p0 = float3(a0.xy, h.x);
    float3 p1 = float3(a0.zw, h.y);
    float3 p2 = float3(a1.xy, h.z);
    float3 p3 = float3(a1.zw, h.w);

    float4 norm = taylorInvSqrt(float4(dot(p0, p0), dot(p1, p1), dot(p2, p2), dot(p3, p3)));
    p0 *= norm.x;
    p1 *= norm.y;
    p2 *= norm.z;
    p3 *= norm.w;

    float4 m = max(0.6 - float4(dot(x0, x0), dot(x1, x1), dot(x2, x2), dot(x3, x3)), 0.0);
    m = m * m;
    return 42.0 * dot(m * m, float4(dot(p0, x0), dot(p1, x1), dot(p2, x2), dot(p3, x3)));
}

float hash12(float2 p) {
    float3 p3 = fract(float3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

float3 evalWaveColor(float2 p, float t, constant FluidUniforms& u) {
    float softness = clamp(u.blur - u.audioBass * 0.03, 0.25, 1.0);
    float effectiveScale = (u.waveScale + u.audioBass * 0.06) * mix(1.05, 0.55, softness);

    float2 q = float2(
        snoise(float3(p * 0.55 * effectiveScale, t * 0.50)),
        snoise(float3(p * 0.55 * effectiveScale + float2(5.2, 1.3), t * 0.50))
    );

    float warpBoost = 1.0 + u.audioBass * 0.18;
    float2 r = float2(
        snoise(float3(p * 0.68 * effectiveScale + 1.45 * warpBoost * q + float2(1.7, 9.2), t * 0.65)),
        snoise(float3(p * 0.68 * effectiveScale + 1.45 * warpBoost * q + float2(8.3, 2.8), t * 0.62))
    );

    float waveField = sin((p.x * 1.1 - p.y * 1.65 + r.x * 1.4 * warpBoost + q.y * 0.75 * warpBoost) * 1.75);
    float ridge = 1.0 - abs(waveField);
    ridge = smoothstep(0.0, 1.0 + softness * 0.85, pow(clamp(ridge, 0.0, 1.0), mix(1.4, 0.75, softness)));

    float accentField = snoise(float3(p * 0.72 * effectiveScale + r * 0.85, t * 0.32));

    float spread = 0.45 + softness * 0.85;
    float3 col = mix(u.c0.rgb, u.c2.rgb, smoothstep(-0.75 - spread, 0.75 + spread, r.y + p.x * 0.35));
    col = mix(col, u.c1.rgb, smoothstep(0.05 - softness * 0.25, 1.05, ridge));

    float emeraldMask = smoothstep(-0.05 - softness * 0.40, 0.75 + softness * 0.55, accentField + p.x * 0.32 + p.y * 0.22);
    col = mix(col, u.c3.rgb, emeraldMask * 0.85);

    float coralMask = smoothstep(0.25 - softness * 0.40, 1.0 + softness * 0.45, accentField + p.x * 0.50 + p.y * 0.40);
    col = mix(col, u.c4.rgb, coralMask * 0.88);

    float shadowField = snoise(float3(p * 0.62 * effectiveScale - r * 0.95, t * 0.28 + 3.1));
    float valleyMask = smoothstep(0.75, 0.05 - softness * 0.25, ridge);
    float blackRegion = smoothstep(-0.25, 0.55, shadowField + valleyMask * 0.45 - p.y * 0.15);
    float darkMix = clamp(blackRegion * u.darkness * 1.35, 0.0, 0.96);
    col = mix(col, float3(0.035, 0.035, 0.045), darkMix);

    if (u.iridescence > 0.5) {
        float sheen = smoothstep(0.35, 1.0, ridge) * (0.10 + u.audioMid * 0.12) * (1.0 - darkMix * 0.8);
        col += float3(0.85, 0.96, 1.0) * sheen;
    }

    return col;
}

fragment float4 fragment_wave(VertexOut in [[stage_in]],
                            constant FluidUniforms& u [[buffer(0)]]) {
    float2 fragCoord = float2(in.position.x, u.resolution.y - in.position.y);
    float2 uv = fragCoord / u.resolution;
    float aspect = u.resolution.x / max(u.resolution.y, 1.0);
    float2 p = (uv - 0.5) * float2(aspect, 1.0);

    p += u.mouse * 0.45;
    p *= (1.0 - u.audioBass * 0.03);

    float t = u.time * 0.26;
    float3 col = evalWaveColor(p, t, u);
    return float4(clamp(col, 0.0, 1.0), 1.0);
}

fragment float4 fragment_composite(VertexOut in [[stage_in]],
                                 texture2d<float> waveTex [[texture(0)]],
                                 constant FluidUniforms& u [[buffer(0)]]) {
    constexpr sampler texSampler(mag_filter::linear, min_filter::linear, address::clamp_to_edge);
    float3 col = waveTex.sample(texSampler, in.texCoord).rgb;

    if (u.grain > 0.001) {
        float2 fragCoord = float2(in.position.x, u.resolution.y - in.position.y);
        float dynamicGrain = hash12(fragCoord + fract(u.time * 10.0) * 100.0);
        float grainStrength = u.grain + u.audioMid * 0.05;
        float grain = (dynamicGrain - 0.5) * grainStrength;
        col += float3(grain);
    }

    return float4(clamp(col, 0.0, 1.0), 1.0);
}
