//
//  ShaderTypes.h
//  WXR Browser
//
//  Created by WRL on 2021/03/05.
//  Copyright © 2021 WRL. All rights reserved.
//

#ifndef ShaderTypes_h
#define ShaderTypes_h

#include <simd/simd.h>

enum BufferIndex {
    kAttributesVertexBufferIndex = 0,
    kUniformsVertexBufferIndex = 1
};

struct VertexUniforms {
    simd_float4x4 modelViewProjectionMatrix;
};

#endif /* ShaderTypes_h */
