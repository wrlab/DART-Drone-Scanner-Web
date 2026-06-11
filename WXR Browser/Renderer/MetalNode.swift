//
//  MetalModel.swift
//  WXR Browser
//
//  Created by WRL on 2021/03/04.
//  Copyright © 2021 WRL. All rights reserved.
//
//  From https://github.com/danielrosero/ios-touchingMetal
//

import Foundation
import MetalKit

// Wrapper class of mdlmesh holding an information about 3D world.
class MetalNode: NSCopying {
    
    var name: String?
    var transform: simd_float4x4
    var mdlMesh: MDLMesh? = nil
    var mtkMesh: MTKMesh? = nil
    var children = [MetalNode]()
    
    init(name: String?, transform: simd_float4x4 = simd_float4x4.identity()) {
        self.name = name
        self.transform = transform
    }
    
    init?(name: String?, mdlMesh: MDLMesh, transform: simd_float4x4 = simd_float4x4.identity()) {
        guard let mtkMesh = try? MTKMesh(mesh: mdlMesh, device: Renderer.device) else {
            return nil
        }

        self.name = name
        self.transform = transform
        self.mdlMesh = mdlMesh
        self.mtkMesh = mtkMesh
    }
    
    func copy(with zone: NSZone? = nil) -> Any {
        let copy = MetalNode(name: name, transform: transform)
        copy.mdlMesh = mdlMesh
        copy.mtkMesh = mtkMesh
        copy.children = children.map { $0.copy() as! MetalNode }
        return copy
    }
}

class MetalCamera: MetalNode {
    
    var near: Float
    var far: Float
    var fov: Float
    var aspect: Float
    var viewMatrix: simd_float4x4 {
        get { return self.transform.inverse }
    }
    var projectionMatrix: simd_float4x4 {
        get { return makeProjectionMatrix() }
    }
    var projectionMatrix2: simd_float4x4 = simd_float4x4.identity()
    
    init(name: String?, transform: simd_float4x4 = simd_float4x4.identity(), near: Float = 0.001, far: Float = 1000, fov: Float, aspect: Float) {
        self.near = near
        self.far = far
        self.fov = fov
        self.aspect = aspect
        
        super.init(name: name, transform: transform)
    }
    
    // From https://github.com/metal-by-example/modelio-materials/blob/master/Shared/MathUtilities.swift
    private func makeProjectionMatrix() -> simd_float4x4 {
        let yScale = 1 / tan(fov * 0.5 * Float.pi / 180)
        let xScale = yScale / aspect
        let zRange = far - near
        let zScale = -far / zRange
        let wzScale = -far * near / zRange
        
        let xx = xScale
        let yy = yScale
        let zz = zScale
        let zw = Float(-1)
        let wz = wzScale
        
        return simd_float4x4([simd_float4(xx,  0,  0,  0),
                             simd_float4( 0, yy,  0,  0),
                             simd_float4( 0,  0, zz, zw),
                             simd_float4( 0,  0, wz,  1)])
    }
    
    override func copy(with zone: NSZone? = nil) -> Any {
        let copy = MetalCamera(name: name, transform: transform, near: near, far: far, fov: fov, aspect: aspect)
        copy.projectionMatrix2 = projectionMatrix2
        return copy
    }
}
