#include <metal_stdlib>
using namespace metal;

// Input is the published sRGB composite. Bright stars get most of the
// extra headroom. Work in linear light before applying ST 2084.
float3 grade(float3 rgb) {
    float3 linear = select(rgb/12.92f, pow((rgb+.055f)/1.055f, float3(2.4f)), rgb>.04045f);
    float3 wide = float3(dot(linear,float3(.627404,.329282,.043314)),
                         dot(linear,float3(.069097,.919540,.011363)),
                         dot(linear,float3(.016392,.088013,.895595)));
    float v = max(linear.r,max(linear.g,linear.b));
    float3 light = wide * (100.f + 115.f*v + 785.f*pow(v,5.f));
    float3 t = pow(light/10000.f, float3(2610.f/16384.f));
    return pow((.8359375f + 18.8515625f*t)/(1.f + 18.6875f*t),float3(2523.f/32.f));
}

kernel void flight(texture2d<float,access::sample> source [[texture(0)]],
                   texture2d<float,access::write> yPlane [[texture(1)]],
                   texture2d<float,access::write> uvPlane [[texture(2)]],
                   texture2d<float,access::sample> next [[texture(3)]],
                   constant float4& view [[buffer(0)]], constant float4& alt [[buffer(1)]],
                   constant float& blend [[buffer(2)]], uint2 index [[thread_position_in_grid]]) {
    constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear, mip_filter::linear);
    float2 chroma = 0;
    for (uint i=0; i<4; i++) {
        uint2 p = 2*index + uint2(i%2,i/2);
        float2 offset = float2(p)+.5f-float2(1920,1080);
        float2 uv = (view.xy + offset*view.z) / float2(source.get_width(),source.get_height());
        float3 color = source.sample(s,uv,level(view.w)).rgb;
        if (blend > 0) {
            float2 uv2 = (alt.xy + offset*alt.z) / float2(next.get_width(),next.get_height());
            color = mix(color,next.sample(s,uv2,level(alt.w)).rgb,blend);
        }
        float3 c = grade(color);
        float y = dot(c,float3(.2627,.6780,.0593));
        chroma += (c.br-y)/float2(1.8814,1.4746);
        float code = round(clamp(64.f+876.f*y,64.f,940.f));
        yPlane.write(float4(code*(64.f/65535.f)),p);
    }
    float2 codes = round(clamp(512.f + 224.f*chroma,64.f,960.f));
    uvPlane.write(float4(codes*(64.f/65535.f),0,1),index);
}
