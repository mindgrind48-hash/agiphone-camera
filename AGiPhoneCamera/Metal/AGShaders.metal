#include <metal_stdlib>
using namespace metal;

// MARK: - Helpers

static inline float agLuma(float3 c) {
    return dot(c, float3(0.2126f, 0.7152f, 0.0722f));
}

static inline float agHash21(float2 p) {
    p = fract(p * float2(123.34f, 456.21f));
    p += dot(p, p + 45.32f);
    return fract(p.x * p.y);
}

static inline float agSkinProbability(float3 rgb) {
    float r = clamp(rgb.r, 0.0f, 1.0f) * 255.0f;
    float g = clamp(rgb.g, 0.0f, 1.0f) * 255.0f;
    float b = clamp(rgb.b, 0.0f, 1.0f) * 255.0f;
    float y  =  0.299f * r + 0.587f * g + 0.114f * b;
    float cb = 128.0f - 0.168736f * r - 0.331264f * g + 0.5f * b;
    float cr = 128.0f + 0.5f * r - 0.418688f * g - 0.081312f * b;
    float cbW = smoothstep(70.0f, 86.0f, cb) * (1.0f - smoothstep(122.0f, 138.0f, cb));
    float crW = smoothstep(127.0f, 139.0f, cr) * (1.0f - smoothstep(170.0f, 186.0f, cr));
    float lumW = smoothstep(22.0f, 55.0f, y);
    return clamp(cbW * crW * lumW, 0.0f, 1.0f);
}

// MARK: - 1. Focus Peaking (Sobel Edge Overlay)

struct AGOverlayParams {
    float peakingEnabled;
    float peakingThreshold;
    float zebraEnabled;
    float zebraThreshold;
    float clippingEnabled;
    float phase;
};

kernel void agFocusPeakingAndZebra(
    texture2d<float, access::read> inTex [[texture(0)]],
    texture2d<float, access::write> outTex [[texture(1)]],
    constant AGOverlayParams &params [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    uint w = outTex.get_width();
    uint h = outTex.get_height();
    if (gid.x >= w || gid.y >= h) return;

    float4 base = inTex.read(gid);
    float3 color = base.rgb;
    float lum = agLuma(color);

    // Sobel focus peaking
    if (params.peakingEnabled > 0.5f && gid.x > 0 && gid.y > 0 && gid.x + 1 < w && gid.y + 1 < h) {
        float tl = agLuma(inTex.read(uint2(gid.x - 1, gid.y - 1)).rgb);
        float tc = agLuma(inTex.read(uint2(gid.x,     gid.y - 1)).rgb);
        float tr = agLuma(inTex.read(uint2(gid.x + 1, gid.y - 1)).rgb);
        float ml = agLuma(inTex.read(uint2(gid.x - 1, gid.y)).rgb);
        float mr = agLuma(inTex.read(uint2(gid.x + 1, gid.y)).rgb);
        float bl = agLuma(inTex.read(uint2(gid.x - 1, gid.y + 1)).rgb);
        float bc = agLuma(inTex.read(uint2(gid.x,     gid.y + 1)).rgb);
        float br = agLuma(inTex.read(uint2(gid.x + 1, gid.y + 1)).rgb);
        float gx = -tl - 2.0f * ml - bl + tr + 2.0f * mr + br;
        float gy = -tl - 2.0f * tc - tr + bl + 2.0f * bc + br;
        float grad = sqrt(gx * gx + gy * gy);
        if (grad > params.peakingThreshold) {
            float alpha = clamp((grad - params.peakingThreshold) * 3.0f, 0.0f, 0.9f);
            color = mix(color, float3(0.96f, 0.72f, 0.28f), alpha);
        }
    }

    // Zebra stripes on overexposure
    if (params.zebraEnabled > 0.5f && lum >= params.zebraThreshold) {
        float stripe = fmod(float(gid.x + gid.y) + params.phase * 12.0f, 16.0f);
        if (stripe < 6.0f) {
            color = mix(color, float3(1.0f, 0.30f, 0.25f), 0.58f);
        }
    }

    // Highlight / shadow clipping warning tint
    if (params.clippingEnabled > 0.5f) {
        if (lum >= 0.985f) {
            color = mix(color, float3(1.0f, 0.16f, 0.16f), 0.65f);
        } else if (lum <= 0.015f) {
            color = mix(color, float3(0.18f, 0.55f, 1.0f), 0.65f);
        }
    }

    outTex.write(float4(color, base.a), gid);
}

// MARK: - 2. Filmic Tone Mapping & Dynamic Range Enhancer

struct AGToneParams {
    float shoulderStrength;
    float shadowLift;
    float highlightRecover;
    float midtoneContrast;
};

kernel void agFilmicToneMap(
    texture2d<float, access::read> inTex [[texture(0)]],
    texture2d<float, access::write> outTex [[texture(1)]],
    constant AGToneParams &p [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) return;
    float4 px = inTex.read(gid);
    float3 c = max(px.rgb, float3(0.0f));
    float luma = agLuma(c);

    // Filmic ACES-inspired highlight roll-off (colour-preserving ratio)
    float3 aces = clamp((c * (2.51f * c + 0.03f)) / (c * (2.43f * c + 0.59f) + 0.14f), 0.0f, 1.0f);
    c = mix(clamp(c, 0.0f, 1.0f), aces, clamp(p.shoulderStrength, 0.0f, 1.0f));

    // Shadow recovery curve weighted smoothly toward dark pixels
    float shadowMask = pow(clamp(1.0f - luma, 0.0f, 1.0f), 2.1f);
    c += c * (p.shadowLift * shadowMask * 0.85f) + float3(p.shadowLift * shadowMask * 0.045f);

    // Highlight compression preserving saturation
    float hiMask = smoothstep(0.55f, 1.0f, luma);
    c = mix(c, c * (1.0f - 0.24f * p.highlightRecover), hiMask);

    // Subtle midtone S-curve contrast
    c = clamp((c - 0.5f) * (1.0f + p.midtoneContrast * 0.35f) + 0.5f, 0.0f, 1.0f);

    outTex.write(float4(c, px.a), gid);
}

// MARK: - 3. Bilateral Frequency-Separation Skin Smoother (Pore-Preserving)

struct AGSkinParams {
    float smoothStrength;    // 0...1
    float textureRetention;  // 0...1 (higher = keep pores/detail)
    float rednessCorrection; // 0...1
    float warmth;            // -1...1
};

kernel void agBilateralSkinSmooth(
    texture2d<float, access::read> inTex [[texture(0)]],
    texture2d<float, access::read> maskTex [[texture(1)]],
    texture2d<float, access::write> outTex [[texture(2)]],
    constant AGSkinParams &p [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    uint w = outTex.get_width();
    uint h = outTex.get_height();
    if (gid.x >= w || gid.y >= h) return;

    float4 center = inTex.read(gid);
    float maskVal = maskTex.read(gid).r;
    float skinWeight = maskVal * agSkinProbability(center.rgb);
    if (skinWeight < 0.02f || (p.smoothStrength < 0.005f && p.rednessCorrection < 0.005f && abs(p.warmth) < 0.005f)) {
        outTex.write(center, gid);
        return;
    }

    float3 sum = float3(0.0f);
    float wSum = 0.0f;
    int radius = 3;
    float sigmaColor = 0.085f + 0.04f * p.smoothStrength;
    float invSigmaC = 1.0f / (2.0f * sigmaColor * sigmaColor);

    for (int dy = -radius; dy <= radius; dy++) {
        int sy = clamp(int(gid.y) + dy * 2, 0, int(h) - 1);
        for (int dx = -radius; dx <= radius; dx++) {
            int sx = clamp(int(gid.x) + dx * 2, 0, int(w) - 1);
            float3 s = inTex.read(uint2(sx, sy)).rgb;
            float3 diff = s - center.rgb;
            float rangeW = exp(-dot(diff, diff) * invSigmaC);
            float spatialW = exp(-float(dx * dx + dy * dy) * 0.14f);
            float ww = rangeW * spatialW;
            sum += s * ww;
            wSum += ww;
        }
    }

    float3 lowFreq = sum / max(wSum, 1e-5f);
    float3 highFreq = center.rgb - lowFreq;
    float3 blended = lowFreq + highFreq * clamp(p.textureRetention, 0.0f, 1.0f);
    float3 result = mix(center.rgb, blended, clamp(skinWeight * p.smoothStrength, 0.0f, 0.92f));

    // Gentle redness evening (reduces localized excess R-G variance in skin)
    if (p.rednessCorrection > 0.005f) {
        float redExcess = max(0.0f, result.r - max(result.g, result.b) * 1.18f);
        result.r -= redExcess * p.rednessCorrection * skinWeight * 0.55f;
        result.g += redExcess * p.rednessCorrection * skinWeight * 0.12f;
    }

    // Subtle skin warmth balance
    if (abs(p.warmth) > 0.005f) {
        result.r += p.warmth * skinWeight * 0.035f;
        result.b -= p.warmth * skinWeight * 0.025f;
    }

    outTex.write(float4(clamp(result, 0.0f, 1.0f), center.a), gid);
}

// MARK: - 4. Procedural Film Grain & Halation

struct AGGrainParams {
    float strength;
    float size;
    float chroma;
    float halation;
    float fade;
    float seed;
};

kernel void agFilmGrainAndHalation(
    texture2d<float, access::read> inTex [[texture(0)]],
    texture2d<float, access::write> outTex [[texture(1)]],
    constant AGGrainParams &p [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    uint w = outTex.get_width();
    uint h = outTex.get_height();
    if (gid.x >= w || gid.y >= h) return;

    float4 px = inTex.read(gid);
    float3 c = px.rgb;

    // Warm halation bleed around bright highlights
    if (p.halation > 0.005f) {
        float3 halo = float3(0.0f);
        int r = 2;
        for (int dy = -r; dy <= r; dy++) {
            int sy = clamp(int(gid.y) + dy * 3, 0, int(h) - 1);
            for (int dx = -r; dx <= r; dx++) {
                int sx = clamp(int(gid.x) + dx * 3, 0, int(w) - 1);
                float3 n = inTex.read(uint2(sx, sy)).rgb;
                float excess = smoothstep(0.76f, 1.0f, agLuma(n));
                halo += n * excess;
            }
        }
        halo /= 25.0f;
        c += halo * float3(1.0f, 0.38f, 0.16f) * p.halation * 0.55f;
    }

    // Film fade (lifted blacks)
    if (p.fade > 0.005f) {
        float lift = p.fade * 0.12f;
        c = lift + c * (1.0f - lift * 0.85f);
    }

    // Organic luminance-weighted grain
    if (p.strength > 0.005f) {
        float2 cell = floor(float2(gid) / max(p.size, 0.5f));
        float gL = (agHash21(cell + p.seed) + agHash21(cell * 1.7f + p.seed + 3.1f) - 1.0f);
        float gR = agHash21(cell + float2(17.3f, 9.1f) + p.seed) - 0.5f;
        float gB = agHash21(cell + float2(4.7f, 23.9f) + p.seed) - 0.5f;
        float lum = agLuma(c);
        float midWeight = 4.0f * lum * (1.0f - lum) + 0.25f;
        float amp = p.strength * 0.085f * midWeight;
        c += float3(gL + gR * p.chroma, gL, gL + gB * p.chroma) * amp;
    }

    outTex.write(float4(clamp(c, 0.0f, 1.0f), px.a), gid);
}

// MARK: - 5. Long Exposure Temporal Accumulator

struct AGStackParams {
    uint frameIndex;
    uint mode; // 0 = mean (water/cloud/motion), 1 = max (light trails/traffic), 2 = running dampened blend (crowd)
};

kernel void agLongExposureAccumulate(
    texture2d<float, access::read> accTex [[texture(0)]],
    texture2d<float, access::read> frameTex [[texture(1)]],
    texture2d<float, access::write> outTex [[texture(2)]],
    constant AGStackParams &p [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) return;
    float4 cur = frameTex.read(gid);
    if (p.frameIndex == 0) {
        outTex.write(cur, gid);
        return;
    }
    float4 acc = accTex.read(gid);
    float4 res;
    if (p.mode == 1) {
        // Light trails: preserve brightest luminance peaks
        float accL = agLuma(acc.rgb);
        float curL = agLuma(cur.rgb);
        res = (curL > accL) ? cur : acc;
    } else if (p.mode == 2) {
        // Crowd resistance: reject transient outliers far from running average
        float diff = length(cur.rgb - acc.rgb);
        float alpha = (diff > 0.22f) ? 0.02f : (1.0f / float(p.frameIndex + 1));
        res = mix(acc, cur, alpha);
    } else {
        float w = 1.0f / float(p.frameIndex + 1);
        res = mix(acc, cur, w);
    }
    outTex.write(res, gid);
}
