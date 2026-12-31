/// Kept as source so the same shader runs in the tvOS app, the tests and the Mac snapshot tool.
let shaderSource = """
#include <metal_stdlib>
using namespace metal;

struct Leaf {
    float4 tile;       // x, y, width, height of the whole flap, in pixels
    float4 glyph;      // atlas coordinates: left, top, right, bottom
    float4 fill;       // flap color
    float4 ink;        // text color, or a < 0 to use the atlas colors (emoji)
    float side;        // 0 = top half, 1 = bottom half
    float angle;       // fold toward the viewer, in radians
    float hasGlyph;
    float shade;       // 1 = fully lit
};

struct Varyings {
    float4 position [[position]];
    float2 local;                  // 0...1 across the whole flap
    uint leaf [[flat]];
};

vertex Varyings leafVertex(uint vertexID [[vertex_id]], uint leafID [[instance_id]],
                           constant Leaf *leaves [[buffer(0)]],
                           constant float2 &viewport [[buffer(1)]]) {
    constant Leaf &leaf = leaves[leafID];
    float2 corner = float2(vertexID & 1, vertexID >> 1);
    float2 local = float2(corner.x, (corner.y + leaf.side) * 0.5);

    // Fold around the hinge, which runs across the middle of the flap.
    float reach = (local.y - 0.5) * leaf.tile.w;
    float2 offset = float2((local.x - 0.5) * leaf.tile.z, reach * cos(leaf.angle));
    float lift = abs(reach) * sin(leaf.angle);
    float w = 1.0 - lift / (leaf.tile.w * 3.0);

    float2 center = leaf.tile.xy + leaf.tile.zw * 0.5;
    float2 pixel = center + offset / w;
    float2 ndc = float2(pixel.x / viewport.x * 2 - 1, 1 - pixel.y / viewport.y * 2);

    Varyings out;
    out.position = float4(ndc * w, 0, w);   // w keeps the glyph in perspective as it folds
    out.local = local;
    out.leaf = leafID;
    return out;
}

fragment float4 leafFragment(Varyings in [[stage_in]],
                             constant Leaf *leaves [[buffer(0)]],
                             texture2d<float> atlas [[texture(0)]]) {
    constexpr sampler linear(filter::linear, address::clamp_to_edge);
    constant Leaf &leaf = leaves[in.leaf];
    float3 color = leaf.fill.rgb;

    // A soft split: the top half catches a little light, the bottom falls away.
    color *= in.local.y < 0.5 ? mix(1.22, 1.06, in.local.y * 2) : mix(0.90, 0.99, in.local.y * 2 - 1);

    if (leaf.hasGlyph > 0) {
        float2 uv = mix(leaf.glyph.xy, leaf.glyph.zw, in.local);
        float4 texel = atlas.sample(linear, uv);
        float3 ink = leaf.ink.a < 0 ? texel.rgb : leaf.ink.rgb * texel.a;
        color = color * (1 - texel.a) + ink;
    }

    // Hinge: a dark hairline across the middle, drawn over the character.
    float fromHinge = abs(in.local.y - 0.5) * leaf.tile.w;
    float hairline = max(1.0, leaf.tile.w * 0.011);
    color *= mix(0.25, 1.0, smoothstep(hairline * 0.5, hairline * 0.5 + 1.0, fromHinge));
    color *= leaf.shade;

    // Rounded corners.
    float radius = leaf.tile.z * 0.055;
    float2 edge = abs((in.local - 0.5) * leaf.tile.zw) - (leaf.tile.zw * 0.5 - radius);
    float outside = length(max(edge, 0.0)) - radius;
    float alpha = clamp(0.5 - outside, 0.0, 1.0);
    return float4(color * alpha, alpha);
}
"""
