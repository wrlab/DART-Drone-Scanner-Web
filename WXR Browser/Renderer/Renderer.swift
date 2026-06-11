//
//  Renderer.swift
//  WXR Browser
//
//  Created by WRL on 2021/03/02.
//  Copyright © 2021 WRL. All rights reserved.
//
//  From https://www.raywenderlich.com/5493-metal-rendering-pipeline-tutorial
//

import Foundation
import ModelIO
import MetalKit

class Renderer: NSObject, MTKViewDelegate {
    
    static var device: MTLDevice = MTLCreateSystemDefaultDevice()!
    static var commandQueue: MTLCommandQueue = Renderer.device.makeCommandQueue()!
    static var library: MTLLibrary = Renderer.device.makeDefaultLibrary()!
    
    var renderPipelineState: MTLRenderPipelineState!
    var depthStencilState: MTLDepthStencilState!
    
    let scene: MetalNode!
    let camera: MetalCamera!
    var targetStorage: TargetStorage?

    lazy var flipXY: simd_float4x4 = {
        var tmp = simd_float4x4.identity()
        tmp[0][0] = -1
        tmp[1][1] = -1
        return tmp
    }()
    
    init(metalView: MTKView) {
        // Create a scene root
        self.scene = MetalNode(name: "sceneNode")
        self.camera = MetalCamera(name: "camera", fov: 60, aspect: 4.0/3.0)
        
        super.init()
        
        // Create states
        self.renderPipelineState = makeRenderPipelineState(metalView)
        self.depthStencilState = makeDepthStencilState()
    }
    
    // Updates the view’s contents upon receiving a change in layout, resolution, or size.
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
    }
    
    // Draw the scene with the camera that this renderer instance is holding.
    func draw(in view: MTKView) { }
    
//    func draw(in view: MTKView) {
    func drawDepth(commandBuffer: MTLCommandBuffer, colorAttachment: MTLTexture, depthAttachment: MTLTexture, camera: MetalCamera, targetStorage: TargetStorage) {
        let renderPassDescriptor = MTLRenderPassDescriptor()

        renderPassDescriptor.colorAttachments[0].texture = colorAttachment
        renderPassDescriptor.colorAttachments[0].loadAction = .clear
        renderPassDescriptor.colorAttachments[0].clearColor = MTLClearColorMake(1, 1, 1, 1.0)
        renderPassDescriptor.colorAttachments[0].storeAction = .dontCare

        renderPassDescriptor.depthAttachment.texture = depthAttachment
        renderPassDescriptor.depthAttachment.loadAction = .clear
        renderPassDescriptor.depthAttachment.storeAction = .store
        
        let renderEncoder = commandBuffer.makeRenderCommandEncoder(descriptor: renderPassDescriptor)!

        
        // Set up pipeline
        renderEncoder.setRenderPipelineState(renderPipelineState)
        renderEncoder.setDepthStencilState(depthStencilState)
        drawTargetStorage(encoder: renderEncoder, for: targetStorage, with: camera)
        renderEncoder.endEncoding()

    }
    
    func drawTargetStorage(encoder renderEncoder: MTLRenderCommandEncoder, for storage: TargetStorage, with camera: MetalCamera) {
        for target in storage.getTargets() {
            if target.isHidden {
                continue
            }
            
            for object in target.bindedObjects {
                
                // Bind uniforms to vertex buffer at kVertexUniformsBufferIndex (==1)
                let mvp = camera.projectionMatrix2 * camera.viewMatrix * target.transform * object.transform
                var uniforms = VertexUniforms(modelViewProjectionMatrix: mvp)
                renderEncoder.setVertexBytes(&uniforms,
                                             length: MemoryLayout<VertexUniforms>.size,
                                             index: Int(kUniformsVertexBufferIndex.rawValue))
                
                // VertexBuffer and subMeshes have same index???
                for (index, vertexBuffer) in object.mtkMesh!.vertexBuffers.enumerated() {
                    renderEncoder.setVertexBuffer(vertexBuffer.buffer, offset:vertexBuffer.offset, index: index)
                    // Int(kAttributesVertexBufferIndex.rawValue)
                }
                
                for (_, submesh) in object.mtkMesh!.submeshes.enumerated() {
                    // draw call
                    renderEncoder.drawIndexedPrimitives(type: .triangle,
                                                        indexCount: submesh.indexCount,
                                                        indexType: submesh.indexType,
                                                        indexBuffer: submesh.indexBuffer.buffer,
                                                        indexBufferOffset: submesh.indexBuffer.offset)
                }
            }
        }
    }
    
    func drawMetalNode(encoder renderEncoder: MTLRenderCommandEncoder, for node: MetalNode, with camera: MetalCamera) {
    
        if let mesh = node.mtkMesh {
            
            // Bind uniforms to vertex buffer at kVertexUniformsBufferIndex (==1)
            let mvp = camera.projectionMatrix * camera.viewMatrix * node.transform
            var uniforms = VertexUniforms(modelViewProjectionMatrix: mvp)
            renderEncoder.setVertexBytes(&uniforms,
                                         length: MemoryLayout<VertexUniforms>.size,
                                         index: Int(kUniformsVertexBufferIndex.rawValue))
            
            // VertexBuffer and subMeshes have same index???
            for (index, vertexBuffer) in mesh.vertexBuffers.enumerated() {
                renderEncoder.setVertexBuffer(vertexBuffer.buffer, offset:vertexBuffer.offset, index: index)
                // Int(kAttributesVertexBufferIndex.rawValue)
            }
            
            for (_, submesh) in mesh.submeshes.enumerated() {
                // draw call
                renderEncoder.drawIndexedPrimitives(type: .triangle,
                                                    indexCount: submesh.indexCount,
                                                    indexType: submesh.indexType,
                                                    indexBuffer: submesh.indexBuffer.buffer,
                                                    indexBufferOffset: submesh.indexBuffer.offset)
            }
        }
        
        for child in node.children {
            drawMetalNode(encoder: renderEncoder, for: child, with: camera)
        }
    }
}

// MARK: - Metal Helpers

extension Renderer {
    
    func makeRenderPipelineState(_ metalView: MTKView) -> MTLRenderPipelineState? {
        guard let vertexFunction = Renderer.library.makeFunction(name: "vertex_main"),
              let fragmentFunction = Renderer.library.makeFunction(name: "fragment_main") else {
                return nil
        }
        
        // Render pipelines have more stages to configure.
        // Use a MTLRenderPipelineDescriptor to configure the pipeline.
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertexFunction
        descriptor.fragmentFunction = fragmentFunction
        descriptor.vertexDescriptor = MTKMetalVertexDescriptorFromModelIO(makeBasicMDLVertexDescriptor())
        descriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
        descriptor.depthAttachmentPixelFormat = .depth32Float
        
        
        return try? Renderer.device.makeRenderPipelineState(descriptor: descriptor)
    }
    
    func makeDepthStencilState() -> MTLDepthStencilState? {
        let descriptor = MTLDepthStencilDescriptor()
        descriptor.depthCompareFunction = .less
        descriptor.isDepthWriteEnabled = true
        return Renderer.device.makeDepthStencilState(descriptor: descriptor)
    }
    
    func makeBasicMDLVertexDescriptor() -> MDLVertexDescriptor {
        let descriptor = MDLVertexDescriptor()
        // MDLVertexAttributePosition = 각 정점의 위치 값, float3 = 3개의 float값, offset = 각 정점의 시작 위치 (0)
        descriptor.attributes[0] = MDLVertexAttribute(name: MDLVertexAttributePosition,
                                                      format: .float3,
                                                      offset: 0,
                                                      bufferIndex: Int(kAttributesVertexBufferIndex.rawValue))
        descriptor.layouts[0] = MDLVertexBufferLayout(stride: MemoryLayout<Float>.size * 3) //  X, Y, Z가 float이므로 float(4) * 3 -> 한 정점의 Layout을 12byte로 지정 (다음 정점으로 이동하는 간격을 12byte로 설정)
        
        return descriptor
    }
}

// MARK: - Metal Helpers (meshes)

extension Renderer {
    func makeCube() -> MDLMesh {
        let vertices: [Float] = [1.0, 1.0, 1.0,
                                 1.0, 1.0, -1.0,
                                 -1.0, 1.0, -1.0,
                                 -1.0, 1.0, 1.0,
                                 1.0, -1.0, 1.0,
                                 1.0, -1.0, -1.0,
                                 -1.0, -1.0, -1.0,
                                 -1.0, -1.0, 1.0]
        let indices: [UInt16] = [0, 1, 2,   0, 2, 3,
                                 0, 4, 5,   0, 5, 1,
                                 0, 7, 4,   0, 3, 7,
                                 6, 4, 7,   6, 5, 4,
                                 6, 1, 5,   6, 2, 1,
                                 6, 3, 2,   6, 7, 3]
        
        return createMDLMesh(vertices: vertices, indices: indices)
    }
    
    func createMDLMesh<T: UnsignedInteger>(vertices vertexArray: [Float], indices indexArray: [T]) -> MDLMesh {
        var vertexArray = vertexArray,
            indexArray = indexArray
        let allocator = MTKMeshBufferAllocator(device: Renderer.device)
        
        let vertexData = vertexArray.asData(),
            vertexBuffer = allocator.newBuffer(with: vertexData, type: .vertex)
        
        let indexData = indexArray.asData(),
            indexBuffer = allocator.newBuffer(with: indexData, type: .index)

        let indexType = determineIndexType(indexArray)
        
        let submesh = MDLSubmesh(indexBuffer: indexBuffer,
                                 indexCount: indexArray.count,
                                 indexType: indexType,
                                 geometryType: .triangles,
                                 material: nil)
        
        let vertexDescriptor = makeBasicMDLVertexDescriptor()

        let mdlMesh = MDLMesh(vertexBuffer: vertexBuffer,
                           vertexCount: vertexArray.count / 3,
                           descriptor: vertexDescriptor,
                           submeshes: [submesh])
        
        return mdlMesh
    }
    
    func determineIndexType<T: UnsignedInteger>(_ indexArray: [T]) -> MDLIndexBitDepth {
        if let _ = indexArray as? [UInt8] {
            return .uint8
        } else if let _ = indexArray as? [UInt16] {
            return .uint16
        } else if let _ = indexArray as? [UInt32] {
            return .uint32
        } else {
            return .invalid
        }
    }
    
    func createMTKMesh(from mdlMesh: MDLMesh) -> MTKMesh? {
        try? MTKMesh(mesh: mdlMesh, device: Renderer.device)
    }
    
    func createMDLAsset(from mdlMeshes: [MDLMesh]) -> MDLAsset {
        let allocator = MTKMeshBufferAllocator(device: Renderer.device)
        let asset = MDLAsset(bufferAllocator: allocator)
        mdlMeshes.forEach { asset.add($0) }
        
        return asset
    }

    func exportAsset(of asset: MDLAsset, asFilename: String) -> Bool {

        // Setting the path to export the OBJ file to
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let urlOBJ = documentsPath.appendingPathComponent(asFilename)

        // Exporting the OBJ file
        if MDLAsset.canExportFileExtension("obj") {
            do {
                try asset.export(to: urlOBJ)
            } catch let error {
                print(error.localizedDescription)
                return false
            }
        } else {
            print("Can't export OBJ")
            return false
        }
        
        return true
    }
}
