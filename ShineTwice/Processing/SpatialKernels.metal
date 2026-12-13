// Core Image kernels (compiled with -fcikernel, linked with -cikernel; see build settings).
#include <metal_stdlib>
#include <CoreImage/CoreImage.h>
using namespace metal;

extern "C" {
namespace coreimage {

/// Depth-aware parallax. Each output pixel looks back to where its content came from:
/// far pixels (depth 0) shift opposite to near pixels (depth 1), around the `focus` plane.
/// A few fixed-point steps make the inverse warp follow depth edges cleanly.
float4 spatialWarp(sampler src, sampler depth, float2 offset, float focus, destination dest) {
    float2 p = dest.coord();
    float2 q = p;
    for (int i = 0; i < 4; i++) {
        float d = depth.sample(depth.transform(q)).r;
        q = p - offset * (d - focus);
    }
    return src.sample(src.transform(q));
}

}
}
