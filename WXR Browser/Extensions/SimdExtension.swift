//
//  SimdExtension.swift
//  WXR Browser
//
//  Created by WRL on 2020/05/04.
//  Copyright © 2020 WRL. All rights reserved.
//

import SceneKit

extension simd_float3 {
    func toFloatArray() -> [Float] {
        let vector = [self.x, self.y, self.z]
        return vector
    }
}

extension simd_float4x4 {
    init?(_ floats: [Float]) {
        guard floats.count == 16 else { return nil }

        let f0 = SIMD4(floats[0...3])
        let f1 = SIMD4(floats[4...7])
        let f2 = SIMD4(floats[8...11])
        let f3 = SIMD4(floats[12...15])

        self = simd_float4x4(f0, f1, f2, f3)
    }
    
    var m00: Float { return self[0][0] }
    var m01: Float { return self[0][1] }
    var m02: Float { return self[0][2] }
    var m03: Float { return self[0][3] }
    var m10: Float { return self[1][0] }
    var m11: Float { return self[1][1] }
    var m12: Float { return self[1][2] }
    var m13: Float { return self[1][3] }
    var m20: Float { return self[2][0] }
    var m21: Float { return self[2][1] }
    var m22: Float { return self[2][2] }
    var m23: Float { return self[2][3] }
    var m30: Float { return self[3][0] }
    var m31: Float { return self[3][1] }
    var m32: Float { return self[3][2] }
    var m33: Float { return self[3][3] }
    
    var translation: SIMD3<Float> {
        get {
            let translation = columns.3
            return [translation.x, translation.y, translation.z]
        }
        set(newValue) {
            columns.3 = [newValue.x, newValue.y, newValue.z, columns.3.w]
        }
    }
    
    func toFloatArray() -> [Float] {
        let matrix = [m00, m01, m02, m03,
                      m10, m11, m12, m13,
                      m20, m21, m22, m23,
                      m30, m31, m32, m33]
        return matrix
    }
    
    static func identity() -> simd_float4x4 {
        return matrix_identity_float4x4
    }
    
    static func translation(_ x: Float, _ y: Float, _ z: Float) -> simd_float4x4 {
        var mat = simd_float4x4.identity()
        mat[3][0] = x
        mat[3][1] = y
        mat[3][2] = z
        return mat
    }
    
    /// Get rotation matrix. multifly order is x-y-z. refer this(http://www.songho.ca/opengl/gl_anglestoaxes.html)
    /// - Parameters:
    ///   - x: rotate by x-axis in euler angle.
    ///   - y: rotate by y-axis in euler angle.
    ///   - z: rotate by z-axis in euler angle.
    /// - Returns: rotation matrix.
    static func rotation(_ x: Float, _ y: Float, _ z: Float) -> simd_float4x4 {
        let sx = sin(x)
        let sy = sin(y)
        let sz = sin(z)
        let cx = cos(x)
        let cy = cos(y)
        let cz = cos(z)
        
//        return simd_float4x4([simd_float4(cz*cy*cx-sz*sx, -sz*cy*cx-cz*sx, sy*cx, 0),
//                              simd_float4(cz*cy*sx+sz*cx, -sz*cy*sx+cz*cx, sy*sx, 0),
//                              simd_float4(-cz*sy, sz*sy, cy, 0),
//                              simd_float4(0, 0, 0, 1)])
        return simd_float4x4(rows: [simd_float4(cz*cy, -sz*cx+cz*sy*sx, sz*sx+cz*sy*cx, 0),
                              simd_float4(sz*cy, cz*cx+sz*sy*sx, -cz*sx+sz*sy*cx, 0),
                              simd_float4(-sy, cy*sx, cy*cx, 0),
                              simd_float4(0, 0, 0, 1)])
    }
    
    /// Get scaling matrix.
    /// - Parameters:
    ///   - x: scale with respect to x-axis.
    ///   - y: scale with respect to y-axis.
    ///   - z: scale with respect to z-axis.
    /// - Returns: scaling matrix.
    static func scale(_ x: Float, _ y: Float, _ z: Float) -> simd_float4x4 {
        var mat = simd_float4x4.identity()
        mat[0][0] = x
        mat[1][1] = y
        mat[2][2] = z
        return mat
    }
}
