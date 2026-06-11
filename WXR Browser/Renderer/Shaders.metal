//
//  Shaders.metal
//  WXR Browser
//
//  Created by WRL on 2021/02/19.
//  Copyright © 2021 WRL. All rights reserved.
//

#include <metal_stdlib>
#include <simd/simd.h>
#import "ShaderTypes.h"

using namespace metal;

struct VertexIn {
    float3 position [[ attribute(0) ]];
};

struct VertexOut {
    float4 position [[ position ]];
};

constant auto flipYZ = simd_float4x4(simd_float4(1, 0, 0, 0),
                                     simd_float4(0, -1, 0, 0),
                                     simd_float4(0, 0, -1, 0),
                                     simd_float4(0, 0, 0, 1));


vertex VertexOut vertex_main(const VertexIn vertexIn [[ stage_in ]],
                             constant VertexUniforms &uniforms [[ buffer(kUniformsVertexBufferIndex) ]]) {
    VertexOut out;
    out.position = uniforms.modelViewProjectionMatrix * simd_float4(vertexIn.position, 1.0);
    return out;
}

fragment float4 fragment_main(const VertexOut in [[ stage_in ]]) {
    return float4(1,0,0,1);
}



// This code is written in Metal.
// This function returns a point having 3D position and color, using a depth map from LiDAR and the z-buffer of a 3D object renderer. The determination of if the point is representing OOI is included. This function executed for each pixel of the depth map in parallel.
kernel void compute_world_point_and_color(device const int* pixelWidth,
                                          device const int* colorWidth,
                                          device const int* depthTextureWidth,
                                          device const simd_float2* depthToTextureRatio,
                                          device const simd_float4x4 *perspective,
                                          device const float* lidarRangeLimit,
                                          device const int* lidarConfidence,
                                          device const float* depthTexture,
                                          device const simd_float2* depthToImageRatio,
                                          device const float* depth,
                                          device const int* color,
                                          device simd_float3* worldPoint,
                                          device int* sampledColor,
                                          device const simd_float3x3* cameraIntrinsicsInversed,
                                          device const simd_float4x4* cameraTransform,
                                          device const uint8_t* confidenceMap,
                                          uint index [[thread_position_in_grid]])
{
    // Because the data structure of the depth map in memory is a 1-dimensional array, we need to calculate u, v index of the depth map.
    int ix = index % *pixelWidth;
    int iy = index / *pixelWidth;
    
    // We need to scale u, v index up to fit the image plane resolution. Practically, the resolution of the depth map is different from the image plane resolution. It is relatively small.
    const auto cameraPlanePoint = simd_float3(ix * depthToImageRatio->x, iy * depthToImageRatio->y, 1);
    
    // Color sampling for the reconstructed point.
    int colorIndex = (int)cameraPlanePoint.x + (int)cameraPlanePoint.y * *colorWidth;
    
    // Filter out points which over lidarRangeLimit.
    if (depth[index] > *lidarRangeLimit) {
        worldPoint[index] = float4(0,0,0,0).xyz;
        sampledColor[index] = color[colorIndex];
        return;
    }
    
    // Calculate the world position of a point. Practically, because the axis directions of the image coordinate are different from those of the world coordinate, we need to multiply the flipYZ matrix that inverses the direction of the Y and Z axis.
    const auto localPoint = *cameraIntrinsicsInversed * cameraPlanePoint * depth[index];
    float4 _wp = *cameraTransform * flipYZ * simd_float4(localPoint, 1);
    _wp /= _wp.w;
                
    // Find the z-value of the pixel corresponding to the point.
    int depthTextureIndex = int(ix * depthToTextureRatio->x) + int(iy * depthToTextureRatio->y) * *depthTextureWidth;
    auto modelDepth = depthTexture[depthTextureIndex];
    auto depthConfidence = confidenceMap[index];
    
    // Test if the z-value from the z-buffer of a 3D object is 1. If it is not 1, we discard the reconstructed point.
    // And, filter out the point whose confidence is under medium.
    if (modelDepth != 1 || depthConfidence < *lidarConfidence) {
        _wp = float4(0,0,0,0);
    }
    
    worldPoint[index] = _wp.xyz;
    sampledColor[index] = color[colorIndex];
    return;
}

kernel void resize_and_filter_image(device const int* depthWidth [[ buffer(0) ]],
                                    device const int* depthHeight [[ buffer(1) ]],
                                    device const int* colorWidth [[ buffer(2) ]],
                                    device const int* colorHeight [[ buffer(3) ]],
                                    device const simd_float2* imageResizeRatio [[ buffer(4) ]],
                                    device const int* confidenceThreshold [[ buffer(5) ]],
                                    device const uchar4* colorMap [[ buffer(6) ]],
                                    device const float* depthMap [[ buffer(7) ]],
                                    device const uint8_t* confidenceMap [[ buffer(8) ]],
                                    device uchar4* resizedImage [[ buffer(9) ]],
                                    device float* filteredDepthMap [[ buffer(10) ]],
                                    uint2 gid [[thread_position_in_grid]])
{
    // 현재 스레드의 픽셀 좌표
    int x = gid.x;
    int y = gid.y;

    // Confidence map에서 픽셀 신뢰도 확인
    int confidenceIndex = y * *depthWidth + x;
    uint8_t confidence = confidenceMap[confidenceIndex];
    
    // 신뢰도가 낮다면 깊이 값을 0으로 처리 (필터링된 깊이 맵에 저장)
//    if (confidence < *confidenceThreshold) {
//        filteredDepthMap[confidenceIndex] = 0.0;
//    } else {
//        filteredDepthMap[confidenceIndex] = depthMap[confidenceIndex]; // 신뢰도가 높으면 원래 깊이 값 유지
//    }
    filteredDepthMap[confidenceIndex] = (confidence < *confidenceThreshold) ? 0.0 : depthMap[confidenceIndex];
    
    // depthMap의 좌표에 대응하는 inputImage의 좌표 계산
    int imageX = int(float(x) * imageResizeRatio->x);
    int imageY = int(float(y) * imageResizeRatio->y);

    // 리사이징된 이미지에 대응하는 픽셀 데이터 저장
    int imageIndex = imageY * *colorWidth + imageX;
    uchar4 pixel = colorMap[imageIndex];
    resizedImage[confidenceIndex] = pixel;
}

kernel void resize_and_filter_yuv_image(constant uint &depthWidth [[ buffer(0) ]],
                                        constant uint &depthHeight [[ buffer(1) ]],
                                        constant int &colorWidth [[ buffer(2) ]],
                                        constant int &colorHeight [[ buffer(3) ]],
                                        constant float2 &resizeRatio [[ buffer(4) ]],
                                        constant int &threshold [[ buffer(5) ]],
                                        device float *depthMap [[ buffer(6) ]],
                                        device uchar *confidenceMap [[ buffer(7) ]],
                                        device uchar4 *resizedImage [[ buffer(8) ]],
                                        device float *filteredDepth [[ buffer(9) ]],
                                        texture2d<half, access::sample> yTex [[ texture(0) ]],
                                        texture2d<half, access::sample> cbcrTex [[ texture(1) ]],
                                        uint2 gid [[ thread_position_in_grid ]])
{
    if (gid.x >= depthWidth || gid.y >= depthHeight) return;

    int idx = gid.y * depthWidth + gid.x;

    // Depth + Confidence map 읽기
    float depth = depthMap[idx];
    uchar conf = confidenceMap[idx];

    if (conf < threshold || depth <= 0.01) {
        filteredDepth[idx] = 0.0;
        resizedImage[idx] = uchar4(0, 0, 0, 255);
        return;
    }

    // 해당 위치에 매핑되는 color 이미지 좌표 계산
    float2 colorCoord = float2(gid) * resizeRatio;
    float2 normCoord = colorCoord / float2(colorWidth, colorHeight);

    constexpr sampler s(address::clamp_to_edge, filter::linear);

    float y = yTex.sample(s, normCoord).r;
    half4 cbcrSample = cbcrTex.sample(s, normCoord);
    float cb = float(cbcrSample.r) - 0.5;
    float cr = float(cbcrSample.g) - 0.5;

    float r = saturate(y + 1.402 * cr);
    float g = saturate(y - 0.344136 * cb - 0.714136 * cr);
    float b = saturate(y + 1.772 * cb);

    resizedImage[idx] = uchar4(r * 255, g * 255, b * 255, 255);
    filteredDepth[idx] = depth;
}
