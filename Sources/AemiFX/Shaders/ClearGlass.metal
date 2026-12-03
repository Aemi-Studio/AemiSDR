//
//  ClearGlass.metal
//  AemiSDR
//
//  Clear glass: the backdrop seen through a thin glass body of any shape.
//
//  Native-clear appearance is modelled by a Gaussian-mixture blur, a luminance-dependent lift, directional rim light,
//  and inward displacement following a circular arc (60 pt at the edge, zero past 20 pt). Blur and light remain
//  approximations; geometric agreement alone does not establish full native optical parity.
//
//  Everything depends on the shape only through a signed distance and its gradient. The shape is either analytic (a
//  rounded rectangle with a radius per corner and a continuous or circular curve) or an arbitrary one read from a
//  distance-field texture built from a path. Pixel units throughout: the drawable's pixels, origin top left.
//
//  The analytic distance is the one verified against Apple's own shader (AppleGlassOracleTests, ADR-0007).
//

#include <metal_stdlib>
using namespace metal;

// MARK: - Shape

constant float kContinuousExtent = 1.52866495f;

/// Distance and unit gradient of one rounded corner. `p` lies in the quadrant that owns the corner; `k` is the corner
/// radius (its sign is read by the caller, the magnitude here); `m` blends the continuous curve (0) with a circle (1).
inline float3 cornerDistance(float2 p, float2 b, float k, float2 m) {
    float r = fabs(k);
    float2 q = p - b;
    if (r == 0.0f) {
        // A single sharp corner must work among rounded ones, not only when all four radii are zero.
        float2 positive = max(q, float2(0.0f));
        float len = length(positive);
        float2 axis = (q.x > q.y) ? float2(1.0f, 0.0f) : float2(0.0f, 1.0f);
        float2 direction = len > 0.0f ? positive / len : axis;
        return float3(len + min(max(q.x, q.y), 0.0f), direction);
    }
    float R = r * kContinuousExtent;
    float inner = mix(R, r, max(m.x, m.y));
    float2 cc = q + inner;
    float2 w = fabs(max(float2(0.0f), (q + R) / R));
    float len = sqrt(dot(w, w));
    float hi = max(w.x, w.y), lo = min(w.x, w.y);
    float t = (hi == 0.0f) ? 0.0f : saturate(lo / hi);
    float fit = (((-0.926054001f * t + 3.15600991f) * t - 3.64122009f) * t + 1.26803005f) * t + 0.268530995f;
    float squircle = (len + 1.0f) - 1.0f / (1.0f - t * t * saturate(len) * fit);
    float2 wc = max(float2(0.0f), w * kContinuousExtent - 0.528665006f);
    float circle = sqrt(dot(wc, wc)) * 0.654165566f + 0.345834434f;
    float onX = mix(squircle, circle, m.x);
    float onY = mix(squircle, circle, m.y);
    float s = (w.y > w.x) ? 1.0f : -1.0f;
    float f = mix(onX, onY, saturate(0.5f - s + s * t)) - 1.0f;
    // The corner term is rounded to half precision before it is scaled, as in the reference.
    half rounded = half(f);
    float2 outside = max(float2(0.0f), cc);
    float lengthSquared = dot(outside, outside);
    float2 axis = (cc.x > cc.y) ? float2(1.0f, 0.0f) : float2(0.0f, 1.0f);
    float2 g = lengthSquared > 0.0f ? outside * rsqrt(lengthSquared) : axis;
    return float3(min(max(cc.x, cc.y), 0.0f) + R * float(rounded), g);
}

/// Distance (negative inside) and unit outward gradient of a rounded rectangle centred on the origin.
/// `radii` is (topLeft, topRight, bottomLeft, bottomRight) in pixels; a negative radius asks for the continuous curve.
/// A radius of zero is a sharp corner: it is evaluated as a plain box so the corner term never divides by zero.
inline float3 roundedRectField(float2 p, float2 halfSize, float4 radii) {
    // Screen space has y down: (+x,+y) is bottom-right, (-x,-y) is top-left.
    float tl = radii.x, tr = radii.y, bl = radii.z, br = radii.w;
    if (all(radii == 0.0f)) {
        float2 q = fabs(p) - halfSize;
        float outside = length(max(q, float2(0.0f)));
        float d = outside + min(max(q.x, q.y), 0.0f);
        float2 sgn = float2(p.x >= 0.0f ? 1.0f : -1.0f, p.y >= 0.0f ? 1.0f : -1.0f);
        float2 g = (outside > 0.0f) ? normalize(max(q, float2(0.0f))) : ((q.x > q.y) ? float2(1.0f, 0.0f) : float2(0.0f, 1.0f));
        return float3(d, g * sgn);
    }
    // Edge by edge, the continuity of the curve is set by how the corner radius compares with the edge it sits on.
    float4 edge = float4(bl + br, bl + tl, tl + tr, br + tr) * 0.5f;       // bottom, left, top, right
    float4 ratio = halfSize.xyxy / edge;
    float4 mm = saturate((-kContinuousExtent - ratio) * -1.89155722f);
    mm = select(float4(1.0f), mm, edge < 0.0f);
    float3 best = cornerDistance(p, halfSize, br, float2(mm.x, mm.w));
    float3 c2 = cornerDistance(float2(-p.x, p.y), halfSize, bl, float2(mm.x, mm.y));
    if (c2.x > best.x) best = float3(c2.x, -c2.y, c2.z);
    float3 c3 = cornerDistance(float2(p.x, -p.y), halfSize, tr, float2(mm.z, mm.w));
    if (c3.x > best.x) best = float3(c3.x, c3.y, -c3.z);
    float3 c4 = cornerDistance(float2(-p.x, -p.y), halfSize, tl, float2(mm.z, mm.y));
    if (c4.x > best.x) best = float3(c4.x, -c4.y, -c4.z);
    return best;
}

// MARK: - Uniforms

struct ClearGlassUniforms {
    float2 viewSize;        // the target, in pixels
    float2 sourceOrigin;    // where the target's top-left sits inside the source texture, in pixels
    float2 sourceSize;      // the source texture, in pixels
    float2 halfSize;        // analytic shape: half extents, centred in the view
    float4 radii;           // analytic shape: (tl, tr, bl, br) corner radii, negative = continuous
    float4 sdfRect;         // path shape: x, y, width, height of the distance texture inside the view
    float rimEdge;          // the sharp part of the rim: displacement it adds at the very edge, in pixels
    float rimEdgeFalloff;   // ... and the depth over which it decays exponentially, in pixels
    float rimBody;          // the broad part: displacement it adds at the edge, in pixels
    float rimBodyWidth;     // ... and the width of its Gaussian falloff, in pixels
    float lift;             // additive lift over black, 0...1
    float lumaFalloff;      // how fast the lift fades with the luminance of the backdrop
    float outline;          // strength of the dark ring just outside the shape, 0...1 (0 turns it off)
    float outlineReach;     // how far outside the edge the ring reaches, in pixels
    float outlineDirection; // 0: the ring is the same all round; 1: it follows n.x^2 (strongest on vertical edges)
    float lightEdge;        // inner rim light, sharp part: strength at the edge (0...1 of full scale)
    float lightEdgeFalloff; // ... its exponential falloff with depth, in pixels
    float lightEdgePower;   // ... and how sharply it concentrates on horizontal edges: |n.y|^power
    float lightTail;        // inner rim light, soft tail: strength at the edge
    float lightTailFalloff; // ... falloff, in pixels
    float lightTailPower;   // ... angular power
    float lightGain;        // how much brighter backdrops raise the light: factor 1 + gain * luma
    float4 weightsEdge;     // blur: the weight of each Gaussian component at the very edge (xyz, summing to 1)
    float4 weightsInner;    // ... and deep inside, past `rampDepth`
    float4 veilColor;       // the colour of the lift over black (rgb); white is the neutral veil of native glass
    float rampDepth;        // blur: depth over which the weights move from the edge values to the inner ones, in pixels
    float rampCurve;        // ... and the shape of that move: 1 is smooth, larger holds the edge values longer
    float chromatic;        // fringing: the rim pulls red by (1 + c) and blue by (1 - c) times the green pull; 0 is off
    int rimProfile;         // 0: exponential + Gaussian; 1: native circular arc (rimEdge amplitude, rimEdgeFalloff height)
};

constant bool kShapeFromTexture [[function_constant(0)]];
constant bool useTexture = is_function_constant_defined(kShapeFromTexture) ? kShapeFromTexture : false;
constant int kBlurComponents [[function_constant(1)]];
constant int components = is_function_constant_defined(kBlurComponents) ? kBlurComponents : 1;
constant bool kChromatic [[function_constant(2)]];
constant bool chromaticOn = is_function_constant_defined(kChromatic) ? kChromatic : false;
constant bool hasSecond = components >= 2;
constant bool hasThird = components >= 3;

struct VertexOut {
    float4 position [[position]];
    float2 pixel;           // position in the target, in pixels
};

vertex VertexOut clearGlassVertex(uint vertexID [[vertex_id]], constant float2 &viewSize [[buffer(0)]]) {
    float2 corners[4] = { float2(0, 0), float2(1, 0), float2(0, 1), float2(1, 1) };
    float2 c = corners[vertexID];
    VertexOut out;
    out.position = float4(c.x * 2.0f - 1.0f, 1.0f - c.y * 2.0f, 0.0f, 1.0f);
    out.pixel = c * viewSize;
    return out;
}

// MARK: - Blur

/// The blur is a sum of up to three isotropic Gaussians. Each is separable, so each is two passes: the first computes the
/// horizontal blur of every component at once into one target each, the second the vertical blur. They stay separate
/// because the glass mixes them by depth. (A separable product of a mixed one-dimensional kernel would not do: its cross
/// terms are wide in one direction and narrow in the other and streak along the axes.)
///
/// Each kernel arrives as paired taps: element 0 is the centre (weight in `.y`), every other element is a fetch at
/// `.x` texels from the centre, weighted `.y`, taken on both sides. A fetch between two texels is the bilinear blend of
/// both, so one fetch applies the weights of two neighbouring taps.
struct BlurUniforms {
    float2 step;            // one texel, in texture coordinates: (1/width, 0) or (0, 1/height)
    int tapsA;              // paired taps after the centre, for each component
    int tapsB;
    int tapsC;
    float pad;
};

struct BlurOut {
    half4 a [[color(0)]];
    half4 b [[color(1), function_constant(hasSecond)]];
    half4 c [[color(2), function_constant(hasThird)]];
};

/// Jimenez (SIGGRAPH 2014) 13-tap overlapping box downsample with Karis luma-average on mip-0.
/// Eliminates single-pixel HDR/bright-highlight fireflies & shimmering during 120 Hz scrolling under
/// translucent glass while preserving exact uniform-field energy in native `half4` arithmetic.
fragment half4 clearGlassKarisDownsample(
    VertexOut in [[stage_in]], texture2d<half> source [[texture(0)]], constant float2 &targetSize [[buffer(0)]],
    constant float2 &halfPixel [[buffer(1)]]
) {
    constexpr sampler smp(filter::linear, address::clamp_to_edge);
    float2 uv = in.pixel / targetSize;
    float2 d = halfPixel * 2.0f;

    half4 a = source.sample(smp, uv + float2(-d.x, d.y));
    half4 b = source.sample(smp, uv + float2(0.0f, d.y));
    half4 c = source.sample(smp, uv + float2(d.x, d.y));
    half4 d0 = source.sample(smp, uv + float2(-d.x, 0.0f));
    half4 e = source.sample(smp, uv);
    half4 f = source.sample(smp, uv + float2(d.x, 0.0f));
    half4 g = source.sample(smp, uv + float2(-d.x, -d.y));
    half4 h = source.sample(smp, uv + float2(0.0f, -d.y));
    half4 i = source.sample(smp, uv + float2(d.x, -d.y));

    half4 j = source.sample(smp, uv + float2(-halfPixel.x, halfPixel.y));
    half4 k = source.sample(smp, uv + float2(halfPixel.x, halfPixel.y));
    half4 l = source.sample(smp, uv + float2(-halfPixel.x, -halfPixel.y));
    half4 m = source.sample(smp, uv + float2(halfPixel.x, -halfPixel.y));

    half4 g0 = (j + k + l + m) * half(0.25h);
    half4 g1 = (a + b + d0 + e) * half(0.25h);
    half4 g2 = (b + c + e + f) * half(0.25h);
    half4 g3 = (d0 + e + g + h) * half(0.25h);
    half4 g4 = (e + f + h + i) * half(0.25h);

    constexpr half3 lumaW = half3(0.2126h, 0.7152h, 0.0722h);
    half w0 = half(0.5h) / (half(1.0h) + max(dot(g0.rgb, lumaW), half(0.0h)));
    half w1 = half(0.125h) / (half(1.0h) + max(dot(g1.rgb, lumaW), half(0.0h)));
    half w2 = half(0.125h) / (half(1.0h) + max(dot(g2.rgb, lumaW), half(0.0h)));
    half w3 = half(0.125h) / (half(1.0h) + max(dot(g3.rgb, lumaW), half(0.0h)));
    half w4 = half(0.125h) / (half(1.0h) + max(dot(g4.rgb, lumaW), half(0.0h)));
    return (g0 * w0 + g1 * w1 + g2 * w2 + g3 * w3 + g4 * w4) / (w0 + w1 + w2 + w3 + w4);
}

/// Dual Kawase downsample (SIGGRAPH 2015, Marius Bjørge): 5 bilinear taps on a half-resolution target.
/// Gives an isotropic, alias-free wide-radius blur pyramid with constant 5+8=13 fetches per level regardless of sigma.
fragment half4 clearGlassKawaseDownsample(
    VertexOut in [[stage_in]], texture2d<half> source [[texture(0)]], constant float2 &targetSize [[buffer(0)]],
    constant float2 &halfPixel [[buffer(1)]]
) {
    constexpr sampler smp(filter::linear, address::clamp_to_edge);
    float2 uv = in.pixel / targetSize;
    half4 sum = source.sample(smp, uv) * half(4.0h);
    sum += source.sample(smp, uv - halfPixel);
    sum += source.sample(smp, uv + halfPixel);
    sum += source.sample(smp, uv + float2(halfPixel.x, -halfPixel.y));
    sum += source.sample(smp, uv - float2(halfPixel.x, -halfPixel.y));
    return sum * half(0.125h);
}

/// Dual Kawase upsample (SIGGRAPH 2015): 8 bilinear taps reconstructing the next higher resolution level.
fragment half4 clearGlassKawaseUpsample(
    VertexOut in [[stage_in]], texture2d<half> source [[texture(0)]], constant float2 &targetSize [[buffer(0)]],
    constant float2 &halfPixel [[buffer(1)]]
) {
    constexpr sampler smp(filter::linear, address::clamp_to_edge);
    float2 uv = in.pixel / targetSize;
    half4 sum = source.sample(smp, uv + float2(-halfPixel.x * 2.0f, 0.0f));
    sum += source.sample(smp, uv + float2(-halfPixel.x, halfPixel.y)) * half(2.0h);
    sum += source.sample(smp, uv + float2(0.0f, halfPixel.y * 2.0f));
    sum += source.sample(smp, uv + float2(halfPixel.x, halfPixel.y)) * half(2.0h);
    sum += source.sample(smp, uv + float2(halfPixel.x * 2.0f, 0.0f));
    sum += source.sample(smp, uv + float2(halfPixel.x, -halfPixel.y)) * half(2.0h);
    sum += source.sample(smp, uv + float2(0.0f, -halfPixel.y * 2.0f));
    sum += source.sample(smp, uv + float2(-halfPixel.x, -halfPixel.y)) * half(2.0h);
    return sum * half(1.0h / 12.0h);
}

/// First pass: the horizontal Gaussian of every component in native Apple GPU `half4` arithmetic.
fragment BlurOut clearGlassBlurHorizontal(
    VertexOut in [[stage_in]], texture2d<half> source [[texture(0)]], constant float2 &viewSize [[buffer(0)]],
    constant BlurUniforms &u [[buffer(1)]], constant float2 *ka [[buffer(2)]], constant float2 *kb [[buffer(3)]],
    constant float2 *kc [[buffer(4)]]
) {
    constexpr sampler smp(filter::linear, address::clamp_to_edge);
    float2 uv = in.pixel / viewSize;
    half4 centre = source.sample(smp, uv);
    half4 sumA = centre * half(ka[0].y);
    half4 sumB = hasSecond ? centre * half(kb[0].y) : half4(0.0h);
    half4 sumC = hasThird ? centre * half(kc[0].y) : half4(0.0h);
    int reach = max(u.tapsA, max(hasSecond ? u.tapsB : 0, hasThird ? u.tapsC : 0));
    for (int i = 1; i <= reach; i++) {
        if (i <= u.tapsA) {
            float2 offset = u.step * ka[i].x;
            sumA += (source.sample(smp, uv + offset) + source.sample(smp, uv - offset)) * half(ka[i].y);
        }
        if (hasSecond && i <= u.tapsB) {
            float2 offset = u.step * kb[i].x;
            sumB += (source.sample(smp, uv + offset) + source.sample(smp, uv - offset)) * half(kb[i].y);
        }
        if (hasThird && i <= u.tapsC) {
            float2 offset = u.step * kc[i].x;
            sumC += (source.sample(smp, uv + offset) + source.sample(smp, uv - offset)) * half(kc[i].y);
        }
    }
    BlurOut out;
    out.a = sumA;
    if (hasSecond) out.b = sumB;
    if (hasThird) out.c = sumC;
    return out;
}

/// Second pass: the vertical Gaussian of every component's horizontal result in native `half4` arithmetic.
fragment BlurOut clearGlassBlurVertical(
    VertexOut in [[stage_in]], texture2d<half> horizontalA [[texture(0)]], texture2d<half> horizontalB [[texture(1)]],
    texture2d<half> horizontalC [[texture(2)]], constant float2 &viewSize [[buffer(0)]],
    constant BlurUniforms &u [[buffer(1)]], constant float2 *ka [[buffer(2)]], constant float2 *kb [[buffer(3)]],
    constant float2 *kc [[buffer(4)]]
) {
    constexpr sampler smp(filter::linear, address::clamp_to_edge);
    float2 uv = in.pixel / viewSize;
    half4 sumA = horizontalA.sample(smp, uv) * half(ka[0].y);
    half4 sumB = hasSecond ? horizontalB.sample(smp, uv) * half(kb[0].y) : half4(0.0h);
    half4 sumC = hasThird ? horizontalC.sample(smp, uv) * half(kc[0].y) : half4(0.0h);
    int reach = max(u.tapsA, max(hasSecond ? u.tapsB : 0, hasThird ? u.tapsC : 0));
    for (int i = 1; i <= reach; i++) {
        if (i <= u.tapsA) {
            float2 offset = u.step * ka[i].x;
            sumA += (horizontalA.sample(smp, uv + offset) + horizontalA.sample(smp, uv - offset)) * half(ka[i].y);
        }
        if (hasSecond && i <= u.tapsB) {
            float2 offset = u.step * kb[i].x;
            sumB += (horizontalB.sample(smp, uv + offset) + horizontalB.sample(smp, uv - offset)) * half(kb[i].y);
        }
        if (hasThird && i <= u.tapsC) {
            float2 offset = u.step * kc[i].x;
            sumC += (horizontalC.sample(smp, uv + offset) + horizontalC.sample(smp, uv - offset)) * half(kc[i].y);
        }
    }
    BlurOut out;
    out.a = sumA;
    if (hasSecond) out.b = sumB;
    if (hasThird) out.c = sumC;
    return out;
}

// MARK: - Glass

/// Signed distance and gradient at a pixel of the target, from the shape.
inline float3 shapeAt(float2 pixel, constant ClearGlassUniforms &u, texture2d<float> field) {
    if (useTexture) {
        constexpr sampler smp(filter::linear, address::clamp_to_edge);
        float2 local = (pixel - u.sdfRect.xy) / u.sdfRect.zw;
        // Outside the texture the shape is absent: a large positive distance.
        if (any(local < 0.0f) || any(local > 1.0f)) return float3(1.0e4f, 0.0f, 0.0f);
        // Distance and the exact outward gradient, both written by the CPU: no finite differences to band.
        float4 f = field.sample(smp, local);
        return float3(f.r, f.g, f.b);
    }
    return roundedRectField(pixel - u.viewSize * 0.5f, u.halfSize, u.radii);
}

inline half srgbToLinear(half c) { return c <= half(0.04045h) ? c * half(1.0h / 12.92h) : half(pow((float(c) + 0.055f) * (1.0f / 1.055f), 2.4f)); }

/// The additive lift: strongest over black, fading with the linear luminance of the (blurred) backdrop behind it.
inline half3 clearTone(half3 rgb, half lift, half falloff, half3 veil) {
    half L = half(0.2126h) * srgbToLinear(rgb.r) + half(0.7152h) * srgbToLinear(rgb.g) + half(0.0722h) * srgbToLinear(rgb.b);
    return saturate(rgb + lift * (half(1.0h) - falloff * L) * veil);
}

/// The backdrop as the glass sees it: isotropic blur components mixed by this pixel's depth-dependent weights.
/// Keep vertical convolution at integer texels: bilinear tap pairing and fractional displaced lookup do not commute.
inline half3 lookThrough(
    float2 sourcePixel, float2 sourceSize, half3 weights, texture2d<half> a, texture2d<half> b, texture2d<half> c
) {
    constexpr sampler smp(filter::linear, address::clamp_to_edge);
    float2 uv = sourcePixel / sourceSize;
    half3 sum = a.sample(smp, uv).rgb * weights.x;
    if (hasSecond) sum += b.sample(smp, uv).rgb * weights.y;
    if (hasThird) sum += c.sample(smp, uv).rgb * weights.z;
    return sum;
}

/// Interleaved gradient noise (Jimenez, SIGGRAPH 2014) mapped to a zero-mean triangular-PDF dither
/// (Georgiev & Fajardo, SIGGRAPH 2016) at the 8-bit quantization floor (±0.5 / 255) to eliminate
/// smooth gradient banding on translucent glass without measurably shifting oracle pixel means.
inline half triangularDither8Bit(float2 pixel) {
    float n1 = fract(52.9829189f * fract(dot(pixel, float2(0.06711056f, 0.00583715f))));
    float n2 = fract(52.9829189f * fract(dot(pixel + float2(1.0f, 1.0f), float2(0.06711056f, 0.00583715f))));
    // Triangular distribution in [-0.5, +0.5] scaled to 1 LSB of 8-bit sRGB (1/255).
    return half((n1 - n2) * (0.5f / 255.0f));
}

fragment half4 clearGlassFragment(
    VertexOut in [[stage_in]], texture2d<half> blurred [[texture(0)]], texture2d<half> original [[texture(1)]],
    texture2d<float> field [[texture(2)]], texture2d<half> blurredB [[texture(3)]], texture2d<half> blurredC [[texture(4)]],
    constant ClearGlassUniforms &u [[buffer(1)]]
) {
    constexpr sampler smp(filter::linear, address::clamp_to_edge);
    float3 shape = shapeAt(in.pixel, u, field);
    float d = shape.x;
    // Outline coverage: one pixel of antialiasing centred on the edge.
    float coverage = saturate(0.5f - d);
    // The ring outside the edge: native glass darkens what is just beyond it by a constant that falls off linearly.
    bool ring = u.outline > 0.0f && d > 0.0f && d < u.outlineReach + 1.0f;
    if (coverage <= 0.0f && !ring) return half4(0.0h);

    float2 sourcePixel = in.pixel + u.sourceOrigin;
    half3 rgb = half3(0.0h);
    if (coverage > 0.0f) {
        float depth = max(-d, 0.0f);
        // Native AIR's inner refraction is a circular arc: A * (1 - sqrt(t * (2 - t))), t = clamp(depth / H).
        // The former exponential/Gaussian approximation missed up to 11 px of pull at the first half-pixel (diary 15).
        float pull;
        if (u.rimProfile == 1) {
            float t = saturate(depth / max(u.rimEdgeFalloff, 1.0e-3f));
            pull = u.rimEdge * (1.0f - sqrt(t * (2.0f - t)));
        } else {
            pull = u.rimEdge * exp(-depth / max(u.rimEdgeFalloff, 1.0e-3f))
                + u.rimBody * exp(-(depth * depth) / (u.rimBodyWidth * u.rimBodyWidth));
        }
        // Inward is against the outward gradient: the glass shows what lies further inside.
        // How much of each blur component this depth takes: edge weights at the edge, inner weights past the ramp.
        float ramp = u.rampDepth > 0.0f ? pow(saturate(depth / u.rampDepth), max(u.rampCurve, 1.0e-3f)) : 1.0f;
        ramp = ramp * ramp * (3.0f - 2.0f * ramp);
        half3 weights = half3(mix(u.weightsEdge.xyz, u.weightsInner.xyz, ramp));
        float2 inward = -shape.yz;
        half3 seen;
        if (chromaticOn) {
            // Fringing: each channel looks through a slightly different pull.
            seen = half3(
                lookThrough(sourcePixel + inward * (pull * (1.0f + u.chromatic)), u.sourceSize, weights, blurred, blurredB, blurredC).r,
                lookThrough(sourcePixel + inward * pull, u.sourceSize, weights, blurred, blurredB, blurredC).g,
                lookThrough(sourcePixel + inward * (pull * (1.0f - u.chromatic)), u.sourceSize, weights, blurred, blurredB, blurredC).b);
        } else {
            seen = lookThrough(sourcePixel + inward * pull, u.sourceSize, weights, blurred, blurredB, blurredC);
        }
        rgb = clearTone(seen, half(u.lift), half(u.lumaFalloff), half3(u.veilColor.rgb));
        // The light bouncing around the rim: native glass adds it where the edge faces up or down (n.y^2), not on the
        // vertical edges, and more over bright backdrops. A sharp spike at the edge plus a soft tail.
        float vertical = max(abs(shape.z), 1.0e-4f);
        half light = half(
            u.lightEdge * exp(-depth / max(u.lightEdgeFalloff, 1.0e-3f)) * pow(vertical, u.lightEdgePower)
            + u.lightTail * exp(-depth / max(u.lightTailFalloff, 1.0e-3f)) * pow(vertical, u.lightTailPower));
        half luma = dot(rgb, half3(0.2126h, 0.7152h, 0.0722h));
        rgb = saturate(rgb + light * (half(1.0h) + half(u.lightGain) * luma));
    }
    half alpha = half(coverage);
    if (ring) {
        half3 behind = original.sample(smp, sourcePixel / u.sourceSize).rgb;
        // The ring is darkest where the edge faces left or right (n.x^2) and absent on the horizontal edges.
        float sideways = mix(1.0f, shape.y * shape.y, u.outlineDirection);
        half darkening = half(u.outline * sideways * saturate(1.0f - d / max(u.outlineReach, 1.0e-3f)));
        half3 darkened = saturate(behind - darkening);
        rgb = (coverage > 0.0f) ? mix(darkened, rgb, half(coverage)) : darkened;
        // Opaque where the ring is, fading over the last pixel; the colour there already equals the backdrop.
        alpha = max(alpha, half(saturate(u.outlineReach + 1.0f - d)));
    }
    // Apply zero-bias triangular-PDF dither strictly in the interior (0, 1) when smooth glass
    // tone-lift or rim-light gradients are active, preserving bit-exact impulse energy in blur-only mode.
    if (u.lift > 0.0f || u.lightEdge > 0.0f || u.lightTail > 0.0f) {
        half dither = triangularDither8Bit(in.pixel);
        half3 interior = step(half3(0.5h / 255.0h), rgb) * step(rgb, half3(254.5h / 255.0h));
        rgb = saturate(rgb + dither * interior);
    }
    return half4(rgb * alpha, alpha);
}
