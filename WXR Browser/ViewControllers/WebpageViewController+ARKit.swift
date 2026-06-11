//
//  WebpageViewController+ARKit.swift
//  WXR Browser
//
//  Created by WRL on 2020/05/01.
//  Copyright © 2020 WRL. All rights reserved.
//

import SceneKit
import ARKit
import ModelIO
import MetalKit

import Compression
import SWCompression
import simd

extension WebpageViewController: ARSessionDelegate {
    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        if isNeedUpdateCameraProjectionMatrix == true {
            
            let projection = decomposeCameraProjection(from: frame.camera.projectionMatrix)
            print(projection.near, projection.far, projection.fov, projection.aspect)
            
            let viewportSize = arscnView.currentViewport.size
            let pm = frame.camera.projectionMatrix(for: .landscapeRight, viewportSize: viewportSize, zNear: 0.001, zFar: 100)
            let p = decomposeCameraProjection(from: pm)
            renderer.camera.near = p.near
            renderer.camera.far = p.far
            renderer.camera.fov = p.fov
            renderer.camera.aspect = p.aspect
            
            renderer.camera.projectionMatrix2 = pm
            
            setCameraProjection(near: p.near, far: p.far, fov: p.fov, aspect: p.aspect)
            print(p.near, p.far, p.fov, p.aspect, viewportSize)
            
            isNeedUpdateCameraProjectionMatrix = false
        }
        
        frameNumber += 1
        
        currentFrame = frame
        currentTime = Date().timeIntervalSince1970
        
        struct StaticUploader {
            static var hasUploaded = false
        }
        
        // Pose data streaming
        if webRTCClient?.openedStreamingChannel.contains(.dronePose) == true {
            let cameraTransform = frame.camera.transform
            let cameraAngles = frame.camera.eulerAngles
            
            let holderTransform = getHolderPoseFromCamera(cameraTransform: cameraTransform)
            let holderPosition = simd_float3(holderTransform.columns.3.x,
                                             holderTransform.columns.3.y,
                                             holderTransform.columns.3.z)
            let holderQuaternion = simd_quatf(holderTransform)
            
            // 카메라 Pose 추출
            // ARkit 좌표계에서 Global 좌표계로 변환
            // - ARkit 좌표계의 x축 = Global 좌표계의 x축
            // - ARkit 좌표계의 y축 = Global 좌표계의 -z축
            // - ARkit 좌표계의 z축 = Global 좌표계의 y축
            let x = holderPosition.x
            let y = -holderPosition.z
            let z = holderPosition.y
            let quater_x = holderQuaternion.vector.x
            let quater_y = -holderQuaternion.vector.z
            let quater_z = holderQuaternion.vector.y
            let quater_w = holderQuaternion.vector.w
            let roll = cameraAngles.x * 180.0 / .pi
            let pitch = -cameraAngles.z * 180.0 / .pi
            let yaw = cameraAngles.y * 180.0 / .pi
            
            sendPoseToROS(x: x,
                          y: y,
                          z: z,
                          quater_x: quater_x,
                          quater_y: quater_y,
                          quater_z: quater_z,
                          quater_w: quater_w,
                          stamp: currentTime!)
            
            sendPoseToiPad(x: x, y: y, z: z, yaw: yaw)
            
//            self.webRTCClient?.videoCapture(pixelBuffer: frame.capturedImage)
        }
        
        // Scan data (image + depth) streaming
        if webRTCClient?.openedStreamingChannel.contains(.scanData) == true {
            
            if let encoder = videoEncoder {
                if recordingStartTime == nil {
                    recordingStartTime = currentTime
                }
                let relativeTime = currentTime! - recordingStartTime!
                let pts = CMTime(seconds: relativeTime, preferredTimescale: 600)
                encoder.append(pixelBuffer: frame.capturedImage, presentationTimeStamp: pts)
            }
            
            if isScanDataTimerSet == false {
                // header = image data size, depth data size (float * 2)
                // intrinsicData = fx, fy, cx, cy (float * 4)
                var headerData = Data(count: 4 * 2)
                var intrinsicsData = Data(count: 4 * 4)
                
                let queue = DispatchQueue(label: "com.wxrbrowser.scan.timer", qos: .userInitiated)
                scanDataTimer = DispatchSource.makeTimerSource(queue: queue)
                scanDataTimer!.schedule(deadline: .now(), repeating: .milliseconds(200))
                scanDataTimer!.setEventHandler { [weak self] in
                    guard let self = self,
                          let frame = currentFrame,
                          let time = currentTime else {
                        return
                    }
                    
                    let capturedImage = frame.capturedImage
                    let depthMap = (arConfiguration.frameSemantics == .sceneDepth) ? frame.sceneDepth?.depthMap : frame.smoothedSceneDepth?.depthMap
                    let confidenceMap = frame.sceneDepth?.confidenceMap
                    
                    let (_c, _d) = processImageAndDepth(colorMap: capturedImage,
                                                        depthMap: depthMap!,
                                                        confidenceMap: confidenceMap!,
                                                        confidenceThreshold: 0)
                    
                    guard let imageData = _c, let depthData = _d else {
                        print("processImageAndDepth return nil")
                        return
                    }
                    
                    let cameraIntrinsics = frame.camera.intrinsics
                    let resizeRatio: (x: Float, y: Float) = (
                        x: Float(CVPixelBufferGetWidth(depthMap!)) / Float(CVPixelBufferGetWidth(capturedImage)),
                        y: Float(CVPixelBufferGetHeight(depthMap!)) / Float(CVPixelBufferGetHeight(capturedImage))
                    )
                    
                    let fx = cameraIntrinsics[0, 0] * resizeRatio.x
                    let fy = cameraIntrinsics[1, 1] * resizeRatio.y
                    let cx = cameraIntrinsics[2, 0] * resizeRatio.x
                    let cy = cameraIntrinsics[2, 1] * resizeRatio.y
                    
                    intrinsicsData.resetBytes(in: 0..<intrinsicsData.count)
                    intrinsicsData.withUnsafeMutableBytes { pointer in
                        let buffer = pointer.baseAddress!.assumingMemoryBound(to: Float.self)
                        buffer[0] = fx
                        buffer[1] = fy
                        buffer[2] = cx
                        buffer[3] = cy
                    }
                    
                    let timeData = withUnsafeBytes(of: time) { Data($0) }
                    
                    headerData.resetBytes(in: 0..<headerData.count)
                    headerData.withUnsafeMutableBytes { pointer in
                        let buffer = pointer.baseAddress!.assumingMemoryBound(to: UInt32.self)
                        buffer[0] = UInt32(imageData.count)
                        buffer[1] = UInt32(depthData.count)
                    }
                    
                    var packet = headerData
                    packet.append(imageData)
                    packet.append(depthData)
                    packet.append(intrinsicsData)
                    packet.append(timeData)
                    self.webRTCClient?.sendScanData(packet)
                }
                
                
//                timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] timer in
//                    guard let self = self,
//                          let frame = currentFrame,
//                          let time = currentTime else {
//                        return
//                    }
//                    
//                    // send image, depth for pointcloud
//                    let capturedImage = frame.capturedImage
//                    let depthMap = (arConfiguration.frameSemantics == .sceneDepth) ? frame.sceneDepth?.depthMap : frame.smoothedSceneDepth?.depthMap
//                    let confidenceMap = frame.sceneDepth?.confidenceMap
//                    
//                    let (_c, _d) = processImageAndDepth(colorMap: capturedImage,
//                                                        depthMap: depthMap!,
//                                                        confidenceMap: confidenceMap!,
//                                                        confidenceThreshold: 1)
//                    
//                    guard let imageData = _c, let depthData = _d else {
//                        print("processImageAndDepth return nil")
//                        return
//                    }
//                    // imageData2는 고해상도의 이미지를 HEIC 형식으로 압축한 데이터임
////                    guard let imageData2 = convertToHEIC(pixelBuffer: capturedImage) else {
////                        print("failed to compress image")
////                        return
////                    }
//                    
//                    // send cameraIntrinsics for pointcloud
//                    let cameraIntrinsics = frame.camera.intrinsics
//                    let resizeRatio: (x: Float, y: Float) = (x: Float(CVPixelBufferGetWidth(depthMap!)) / Float(CVPixelBufferGetWidth(capturedImage)), y: Float(CVPixelBufferGetHeight(depthMap!)) / Float(CVPixelBufferGetHeight(capturedImage)))
//                    	
//                    let fx = cameraIntrinsics[0, 0] * resizeRatio.x
//                    let fy = cameraIntrinsics[1, 1] * resizeRatio.y
//                    let cx = cameraIntrinsics[2, 0] * resizeRatio.x
//                    let cy = cameraIntrinsics[2, 1] * resizeRatio.y
//                    
//                    intrinsicsData.resetBytes(in: 0..<intrinsicsData.count)
//                    intrinsicsData.withUnsafeMutableBytes { pointer in
//                        let buffer = pointer.baseAddress!.assumingMemoryBound(to: Float.self)
//                        buffer[0] = fx
//                        buffer[1] = fy
//                        buffer[2] = cx
//                        buffer[3] = cy
//                    }
//                    
//                    let timeData = withUnsafeBytes(of: time) { Data($0) }
//                    
//                    headerData.resetBytes(in: 0..<headerData.count)
//                    headerData.withUnsafeMutableBytes { pointer in
//                        let buffer = pointer.baseAddress!.assumingMemoryBound(to: UInt32.self)
//                        buffer[0] = UInt32(imageData.count)
//                        buffer[1] = UInt32(depthData.count)
//                    }
//                    
//    //                    let imageData = self.processImage(capturedImage)
//    //                    let depthData = self.compressDepthMap(depthMap!)! + timeData
//    //                    self.webRTCClient?.sendDepthMapData(depthData)
//                    var packet = headerData
//                    packet.append(imageData)
//                    packet.append(depthData)
//                    packet.append(intrinsicsData)
//                    packet.append(timeData)
//                    self.webRTCClient?.sendScanData(packet)
//                }
                scanDataTimer!.resume()
                isScanDataTimerSet = true
            }
        }
        
        if wxrARSession == .half {
            // Trakced base markers and active markers
            let baseMarkers = frame.anchors.filter { $0.name != nil
                && targetStorage.getTarget(forKey: $0.name!)?.isBase == true
                && ($0 as? ARImageAnchor)?.isTracked == true }
            let activeMarkers = frame.anchors.filter { $0.name != nil
                && targetStorage.getTarget(forKey: $0.name!)?.isBase == false
                && ($0 as? ARImageAnchor)?.isTracked == true }
            
//            if baseMarkers.count > 0
//                && activeMarkers.count > 0
//                && worldCalibrationState == .none
//                && (autoXRCoodinateCreationSwitch || createXRCoodinatesOnNextFrame) {
//                getWorldBiasMatrix(with: activeMarkers.first!) {
//                    self.worldCalibrationState = .clibrationDone
//                    self.wxrARSession = .full
//                    self.resetINSCamera()
//                }
//            }
            
            if activeMarkers.count > 0
               && worldCalibrationState == .none
               && (autoXRCoodinateCreationSwitch || createXRCoodinatesOnNextFrame) {
               getWorldBiasMatrix(with: activeMarkers.first!) {
                   self.worldCalibrationState = .clibrationDone
                   self.wxrARSession = .full
                   self.resetINSCamera()
               }
            }
            
            let targetCnt = activeMarkers.count
            
            forwardMatrix(frameNumber: frameNumber, targetCnt: targetCnt, targetURL: "cameraMiss", matrix: frame.camera.transform.toFloatArray())
            	
            for anchor in activeMarkers {
                let matrix = frame.camera.transform.inverse * anchor.transform
                var target = targetStorage.getTarget(forKey: anchor.name!)!
                target.transform = matrix
                forwardMatrix(frameNumber: frameNumber, targetCnt: targetCnt, targetURL: anchor.name!, matrix: matrix.toFloatArray())
            }
            
            
            
        } else { // wxrARSession == .full
            // Tracked active markers
            let activeMarkers = frame.anchors.filter { $0.name != nil
                && targetStorage.getTarget(forKey: $0.name!)?.isBase == false
                && ($0 as? ARImageAnchor)?.isTracked == true }
            
            let targetCnt = activeMarkers.count
            
//            let cameraMatrix = worldBiasMatrix! * frame.camera.transform
            let cameraMatrix = frame.camera.transform
//            renderer.camera.transform = cameraMatrix
            forwardMatrix(frameNumber: frameNumber, targetCnt: targetCnt, targetURL: "cameraMatrix", matrix: cameraMatrix.toFloatArray())
            
            // Set the isHidden property of every bindedObject of every target
//            renderer.targetStorage?.getTargets().forEach {
//                $0.isHidden = true
//            }
//            arscnView.scene.rootNode.childNodes.forEach {
//                $0.isHidden = true
//            }
            
            for anchor in activeMarkers {
//                let matrix = worldBiasMatrix! * anchor.transform
                let matrix = anchor.transform
                forwardMatrix(frameNumber: frameNumber, targetCnt: targetCnt, targetURL: anchor.name!, matrix: matrix.toFloatArray())
                
                guard var target = renderer.targetStorage?.getTarget(forKey: anchor.name!) else {
                    continue
                }
                
                let tf = frame.camera.viewMatrix(for: .landscapeRight) * anchor.transform
                target.transform = tf
                target.isHidden = false
                renderer.targetStorage!.addTarget(target)
                
                let node = arscnView.scene.rootNode.childNode(withName: anchor.name!, recursively: true)!
                node.isHidden = false
                node.transform = SCNMatrix4(anchor.transform)
            }
            
            
            // Environmnet reconstruction and streaming if it is enabled
            guard let webRTCClient = self.webRTCClient else {
                return
            }
            
            // Get current time stamp to compare the last data sending time.
            let current = DispatchTime.now()
            
            if webRTCClient.openedStreamingChannel == .environment,
               (current - lastStreamingDataSendTime) > streamingDataSendInterval,
               pointCloudStreamingState == .ready,
               let depthMap = frame.sceneDepth?.depthMap,
               let confMap = frame.sceneDepth?.confidenceMap {
                
                // Change current state as calculating.
                self.pointCloudStreamingState = .calculating
                
                // Copy data to use in a background thread or it will try memory unsafe access.
                let dupDepthMap = depthMap.copy()
                let dupConfMap = confMap.copy()
                let capturedImage = frame.capturedImage.copy()
                let cameraTransform = cameraMatrix
                let cameraIntrinsic = frame.camera.intrinsics
                
                let camera = renderer.camera.copy() as! MetalCamera
                let targetStorage = renderer.targetStorage!.copy() as! TargetStorage
                let lidarRangeLimit = Float(lidarRangeLimit)
                let lidarConfidence = lidarConfidence
                
                let backgroundThreadQueue = DispatchQueue.global(qos: .userInteractive)
                backgroundThreadQueue.async {
                    let depthMapInfo = ImageMapInfo(dupDepthMap, pixelType: Float32.self),
                        confidenceMapInfo = ImageMapInfo(dupConfMap, pixelType: UInt8.self),
                        colorMapInfo = ImageMapInfo(capturedImage, pixelType: UInt32.self)
                    guard let (_p, _c) = self.getPointCloudData(depthMap: dupDepthMap,
                                                                depthMapInfo: depthMapInfo,
                                                                confidenceMap: dupConfMap,
                                                                confidenceMapInfo: confidenceMapInfo,
                                                                colorMap: capturedImage,
                                                                colorMapInfo: colorMapInfo,
                                                                cameraTransform: cameraTransform,
                                                                cameraIntrinsic: cameraIntrinsic,
                                                                camera: camera,
                                                                targetStorage: targetStorage,
                                                                lidarRangeLimit: lidarRangeLimit,
                                                                lidarConfidence: lidarConfidence),
                          let pointMTLBuffer = _p,
                          let sampledColorMTLBuffer = _c else {
                        
                        self.lastStreamingDataSendTime = DispatchTime.now()
                        self.pointCloudStreamingState = .ready
                        return
                    }
                    
                    // Calculating is done... change state as dataSending.
                    self.pointCloudStreamingState = .dataSending
                    self.sendPointCloudData(points: pointMTLBuffer,
                                            colors: sampledColorMTLBuffer,
                                            count: depthMapInfo.count)
                    
//                    print("Calculation takes... \(DispatchTime.now() - self.lastStreamingDataSendTime)")
                    self.lastStreamingDataSendTime = DispatchTime.now()
                    self.pointCloudStreamingState = .ready
                }
            }
        }
        
        createXRCoodinatesOnNextFrame = false
    }
    
    // MARK: Anchor detection
    func renderer(_ renderer: SCNSceneRenderer, didAdd node: SCNNode, for anchor: ARAnchor) {
        // QRCode detection
        if let imageAnchor = anchor as? ARImageAnchor {
            
            let plane = SCNPlane(width: imageAnchor.referenceImage.physicalSize.width,
                                 height: imageAnchor.referenceImage.physicalSize.height)
            plane.firstMaterial?.diffuse.contents = UIColor.red
            
            QRnode = SCNNode(geometry: plane)
            QRnode!.name = "worldOrigin"
            QRnode!.opacity = 0.5 // 투명도 설정
            QRnode!.eulerAngles.x = -Float.pi / 2
            
            node.addChildNode(QRnode!)
        }
    }
    
    func renderer(_ renderer: SCNSceneRenderer, didUpdate node: SCNNode, for anchor: ARAnchor) {
        guard let imageAnchor = anchor as? ARImageAnchor else { return }
        QRcode = imageAnchor
        
        if createdQRcoor {
            QRnode?.geometry?.firstMaterial?.diffuse.contents = UIColor.green
        } else {
            QRnode?.geometry?.firstMaterial?.diffuse.contents = UIColor.red
        }
    }
    
    func QRButtonPressed() {
        if QRcode == nil { return }
        let matrixQR = QRcode!.transform
        createdQRcoor = true
        
        // QR코드가 누워 있어야함 => QR코드를 x축을 기준으로 반시계방향으로 90도 회전
        // 휴대폰의 카메라가 정면을 바라볼때 반드시 roll pitch yaw각을 0도로 만들어야함 => 짐벌락 이슈를 막기 위함, yaw각 계산에 에러 예방
        let transformedMatrixQR = matrixQR * rotateX90ccw
        
        arscnView.session.setWorldOrigin(relativeTransform: transformedMatrixQR)
    }
    
    func session(_ session: ARSession, didAdd anchors: [ARAnchor]) {
        anchors.filter { ($0 as? ARMeshAnchor) != nil }.forEach { anchor in
            let meshAnchor = anchor as! ARMeshAnchor
            let geometry = createGeometryFromAnchor(meshAnchor: meshAnchor)
            let node = SCNNode(geometry: geometry)
            node.simdTransform = meshAnchor.transform
            meshNodeMap[meshAnchor.identifier] = node
            physicalScene.rootNode.addChildNode(node)
        }
    }
    
    func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) {
        anchors.filter { ($0 as? ARMeshAnchor) != nil }.forEach { anchor in
            guard let node = meshNodeMap[anchor.identifier] else {
                return
            }
            let meshAnchor = anchor as! ARMeshAnchor
            let geometry = createGeometryFromAnchor(meshAnchor: meshAnchor)
            node.geometry = geometry
            node.simdTransform = meshAnchor.transform
        }
    }
    
    func convertToHEIC(pixelBuffer: CVPixelBuffer) -> Data? {
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        
//        guard let yCbCrColorSpace = CGColorSpace(name: CGColorSpace.itur_709) else {
//            print("Failed to create YCbCr color space")
//            return nil
//        }
        
        let outputData = NSMutableData()

        // CGImageDestination 생성
        guard let imageDestination = CGImageDestinationCreateWithData(outputData, AVFileType.heic as CFString, 1, nil) else {
            print("Failed to create image destination")
            return nil
        }

        // 이미지 및 옵션 설정
        let options: [String: Any] = [
            kCGImageDestinationLossyCompressionQuality as String: 0.8 // 압축 품질 (0.0 ~ 1.0)
        ]
        
        // HEIC 이미지 데이터 생성
        guard let cgImage = context.createCGImage(ciImage, from: ciImage.extent) else {
            print("Failed to create CGImage from CIImage")
            return nil
        }
        
        CGImageDestinationAddImage(imageDestination, cgImage, options as CFDictionary)
        
        if CGImageDestinationFinalize(imageDestination) {
            return outputData as Data
        } else {
            print("Failed to finalize HEIC data")
            return nil
        }
    }

    
    // Taken from https://developer.apple.com/forums/thread/130599
    func createGeometryFromAnchor(meshAnchor: ARMeshAnchor) -> SCNGeometry {
        let meshGeometry = meshAnchor.geometry
        let vertices = meshGeometry.vertices
        let normals = meshGeometry.normals
        let faces = meshGeometry.faces
        
        // use the MTL buffer that ARKit gives us
        let vertexSource = SCNGeometrySource(buffer: vertices.buffer, vertexFormat: vertices.format, semantic: .vertex, vertexCount: vertices.count, dataOffset: vertices.offset, dataStride: vertices.stride)
        
        let normalsSource = SCNGeometrySource(buffer: normals.buffer, vertexFormat: normals.format, semantic: .normal, vertexCount: normals.count, dataOffset: normals.offset, dataStride: normals.stride)
        // Copy bytes as we may use them later
        let faceData = Data(bytes: faces.buffer.contents(), count: faces.buffer.length)
        
        // create the geometry element
        let geometryElement = SCNGeometryElement(data: faceData, primitiveType: .triangles, primitiveCount: faces.count, bytesPerIndex: faces.bytesPerIndex)
        
        return SCNGeometry(sources: [vertexSource, normalsSource], elements: [geometryElement])
    }
    
    // x + 4, y - 2.1, z + 0.5 (on camera coordinate system)
    func getHolderPoseFromCamera(cameraTransform: simd_float4x4) -> (simd_float4x4) {
        
        let x: Float = 0.04  // 4.0cm
        let y: Float = -0.021 // -2.1cm
        let z: Float = 0.005 // 0.5cm
        let translationMatrix = simd_float4x4(
            simd_float4(1, 0, 0, 0),
            simd_float4(0, 1, 0, 0),
            simd_float4(0, 0, 1, 0),
            simd_float4(x, y, z, 1)
        )
        return cameraTransform * translationMatrix
    }
    
    /// Calculate world position of points from depth map and sample the color of corresponding point. This method uses Metal API to exploit parallel execution with GPU. This method blocks caller threads until GPU execution is done and results are returned.
    /// - Parameters:
    ///   - depthMap: The CVPixelBuffer containing depth information.
    ///   - depthMapInfo: The image map description object for depthMap.
    ///   - confidenceMap: The CVPixelBuffer containing confidence information corresponding to depth.
    ///   - confidenceMapInfo: The image map description object for confidenceMap.
    ///   - colorMap: The CVPixelBuffer containing color information corresponding to depth.
    ///   - colorMapInfo: The image map description object for colorMap.
    ///   - cameraTransform: The inverse matrix of view matrix of camera in simd_float4x4.
    ///   - cameraIntrinsic: The camera intrinsic matrix in simd_float3x3.
    /// - Returns: Points buffer and sampled color buffer of point cloud calculated as world coordinates.
    func getPointCloudData(depthMap: CVPixelBuffer,
                           depthMapInfo: ImageMapInfo,
                           confidenceMap: CVPixelBuffer,
                           confidenceMapInfo: ImageMapInfo,
                           colorMap: CVPixelBuffer,
                           colorMapInfo: ImageMapInfo,
                           cameraTransform: simd_float4x4,
                           cameraIntrinsic: simd_float3x3,
                           camera: MetalCamera,
                           targetStorage: TargetStorage,
                           lidarRangeLimit: Float,
                           lidarConfidence: Int)
    -> (pointMTLBuffer: MTLBuffer?, sampledColorMTLBuffer: MTLBuffer?)? {
        
        // customScope의 begin, end사이의 GPU명령을 캡처함 -> 디버깅을 하기 위함 (GPU 사용량, 병목현상 등)
        customScope.begin()
        
        // GPU에 명령을 전달하기 위해 CommandQueue에 Buffer 생성
        guard let commandBuffer = commandQueue.makeCommandBuffer() else {
            print("Initialization error")
            return nil
        }
        
        // Rendering Pass
        let colorBufferDescriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: 2732, height: 2048, mipmapped: false)
        colorBufferDescriptor.usage = [.renderTarget, .shaderRead]
        let colorTexture = Renderer.device.makeTexture(descriptor: colorBufferDescriptor)!
        let depthBufferDescriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: 2732, height: 2048, mipmapped: false)
        depthBufferDescriptor.usage = .renderTarget
        let depthTexture = Renderer.device.makeTexture(descriptor: depthBufferDescriptor)!
        renderer.drawDepth(commandBuffer: commandBuffer, colorAttachment: colorTexture, depthAttachment: depthTexture, camera: camera, targetStorage: targetStorage)
        
        
        
        // Blit Pass
        let imageWidth = 2732   // viewportSize.x
        let imageHeight = 2048  // viewportSize.y
        let pixelCount = imageWidth * imageHeight
        let depthImageBuffer = Renderer.device.makeBuffer(length: 4 * pixelCount, options: .storageModeShared)!
        let blitEncoder = commandBuffer.makeBlitCommandEncoder()!
        blitEncoder.copy(from: depthTexture,
                          sourceSlice: 0,
                          sourceLevel: 0,
                          sourceOrigin: MTLOriginMake(0, 0, 0),
                          sourceSize: MTLSizeMake(imageWidth, imageHeight, 1),
                          to: depthImageBuffer,
                          destinationOffset: 0,
                          destinationBytesPerRow: 4 * imageWidth,
                          destinationBytesPerImage: 4 * pixelCount,
                          options: .depthFromDepthStencil)
        
        blitEncoder.endEncoding()
        
        
        
        
        // Compute Pass
        let computeEncoder = commandBuffer.makeComputeCommandEncoder()!
        let computeFunction = library.makeFunction(name: "compute_world_point_and_color")!
        let computePipelineState = try! device.makeComputePipelineState(function: computeFunction)
        
        // Prepare depth buffer
//        var depthMapInfo = ImageMapInfo(depthMap, pixelType: Float32.self)
        var depthMapWidth = depthMapInfo.width
        let depthMapMTLBuffer = device.makeBuffer(bytes: depthMapInfo.ptr,
                                                  length: depthMapInfo.bufferLength,
                                                  options: .storageModeShared)
        
        // Prepare depth confidence buffer
//        let confidenceMapInfo = ImageMapInfo(confidenceMap, pixelType: UInt8.self)
        var confidenceMapWidth = confidenceMapInfo.width
        let confidenceMapMTLBuffer = device.makeBuffer(bytes: confidenceMapInfo.ptr,
                                                  length: confidenceMapInfo.bufferLength,
                                                  options: .storageModeShared)
        
        // Prepare color buffer
        guard let cameraCGImage = pixelBufferToCGImage(pixelBuffer: colorMap),
              let pixelData = cameraCGImage.dataProvider?.data,
              let pixelDataPtr = CFDataGetBytePtr(pixelData) else { return nil }
        // 여기서 플래너 픽셀 버퍼의 width, height 값을 제대로 가져오는지 확인 필요.
//        var colorMapInfo = ImageMapInfo(colorMap, pixelType: UInt32.self)
//        UnsafeMutablePointer
        var colorMapWidth = colorMapInfo.width
        let colorMapMTLBuffer = device.makeBuffer(bytes: pixelDataPtr,
                                                  length: colorMapInfo.bufferLength,
                                                  options: .storageModeShared)
        
        // Prepare point buffer
        let pointBufferLength = depthMapInfo.count * MemoryLayout<simd_float3>.stride
        let pointMTLBuffer = device.makeBuffer(length: pointBufferLength,
                                                 options: .storageModeShared)
        
        // Prepare sampled color buffer
        let sampledColorBufferLength = depthMapInfo.count * MemoryLayout<UInt32>.stride
        let sampledColorMTLBuffer = device.makeBuffer(length: sampledColorBufferLength, options: .storageModeShared)
        
        
        // Prepare other variables
        var depthToImageRatio = simd_float2(
            Float(colorMapInfo.width) / Float(depthMapInfo.width),
            Float(colorMapInfo.height) / Float(depthMapInfo.height))
        var cameraIntrinsicInversed = cameraIntrinsic.inverse
        var cameraViewInversed = cameraTransform
        
        // mvp
        var depthTextureWidth = 2732
        var depthToTextureRatio = simd_float2(
            Float(2732) / Float(depthMapInfo.width),
            Float(2048) / Float(depthMapInfo.height))
        var p = camera.projectionMatrix2
        
        var lidarRangeLimit = lidarRangeLimit
        var lidarConfidence = lidarConfidence
        
        // Make commands for GPU
        computeEncoder.setComputePipelineState(computePipelineState)
        computeEncoder.setBytes(&depthMapWidth,
                                length: MemoryLayout<Int>.stride,
                                index: 0)
        computeEncoder.setBytes(&colorMapWidth,
                                length: MemoryLayout<Int>.stride,
                                index: 1)
        computeEncoder.setBytes(&depthTextureWidth,
                                length: MemoryLayout<Int>.stride,
                                index: 2)
        computeEncoder.setBytes(&depthToTextureRatio,
                                length: MemoryLayout<simd_float2>.stride,
                                index: 3)
        computeEncoder.setBytes(&p,
                                length: MemoryLayout<simd_float4x4>.stride,
                                index: 4)
        computeEncoder.setBytes(&lidarRangeLimit,
                                length: MemoryLayout<Float>.stride,
                                index: 5)
        computeEncoder.setBytes(&lidarConfidence,
                                length: MemoryLayout<Int>.stride,
                                index: 6)
        computeEncoder.setBuffer(depthImageBuffer, offset: 0, index: 7)
        computeEncoder.setBytes(&depthToImageRatio,
                                length: MemoryLayout<simd_float2>.stride,
                                index: 8)
        computeEncoder.setBuffer(depthMapMTLBuffer, offset: 0, index: 9)
        computeEncoder.setBuffer(colorMapMTLBuffer, offset: 0, index: 10)
        computeEncoder.setBuffer(pointMTLBuffer, offset: 0, index: 11)
        computeEncoder.setBuffer(sampledColorMTLBuffer, offset:0, index: 12)
        computeEncoder.setBytes(&cameraIntrinsicInversed,
                                length: MemoryLayout<simd_float3x3>.stride,
                                index: 13)
        computeEncoder.setBytes(&cameraViewInversed,
                                length: MemoryLayout<simd_float4x4>.stride,
                                index: 14)
        computeEncoder.setBuffer(confidenceMapMTLBuffer, offset: 0, index: 15)

        let threadsPerThreadgroup = computePipelineState.maxTotalThreadsPerThreadgroup > depthMapInfo.count ?
            MTLSizeMake(depthMapInfo.count, 1, 1) :
            MTLSizeMake(computePipelineState.maxTotalThreadsPerThreadgroup, 1, 1)
        let threadsPerThreadGrid = MTLSizeMake(depthMapInfo.count, 1, 1)
        computeEncoder.dispatchThreads(threadsPerThreadGrid,
                                       threadsPerThreadgroup: threadsPerThreadgroup)
        
        computeEncoder.endEncoding()
        
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        
        customScope.end()
        
        return (pointMTLBuffer, sampledColorMTLBuffer)
    }
    
    /// Sending point cloud data through WebRTCClient.
    /// - Parameters:
    ///   - points: A MTLBuffer containing point position. Each point is described in simd_float3 vector
    ///   - colors: A MTLBuffer containing point color. Each color is described in RGBA and each color channel is UInt8 format. Note that the alpha channel is being ignored...
    ///   - pointCount: The number of points in points MTLBuffer. points MTLBuffer and colors MTLBuffer are related and have the same length.
    func sendPointCloudData(points: MTLBuffer, colors: MTLBuffer, count pointCount: Int) {
        guard webRTCClient != nil else {
            return
        }
        
        let pointsPerDataFragment = (webRTCClient!.dataChannelBandwidth - 2) / bytesLengthPerPoint
        var dataFragmentCount = pointCount / pointsPerDataFragment
        if ((pointCount % pointsPerDataFragment) != 0) {
            dataFragmentCount += 1
        }
        
        let pointsPtr = points.contents()
        let colorsPtr = colors.contents()
        let PointBufferPtr = pointsPtr.assumingMemoryBound(to: simd_float3.self)
        let colorBufferPtr = colorsPtr.assumingMemoryBound(to: PointColor.self)
        
        for fragmentIndex in 0..<dataFragmentCount {
            var pointCount = pointsPerDataFragment
            if (fragmentIndex == (dataFragmentCount - 1)) {
                pointCount = pointCount % pointsPerDataFragment
            }
            let dataBufferByteLength = 2 + bytesLengthPerPoint * pointCount
            let dataBufferAlignment = MemoryLayout<UInt8>.alignment
            let dataBuffer = UnsafeMutableRawPointer.allocate(byteCount: dataBufferByteLength, alignment: dataBufferAlignment)
            dataBuffer.storeBytes(of: UInt16(pointCount).bigEndian, as: UInt16.self)
            
            for i in 0..<pointCount {
                let point = PointBufferPtr[fragmentIndex * pointsPerDataFragment + i]
                let color = colorBufferPtr[fragmentIndex * pointsPerDataFragment + i]
                var point3d = Point3D(x: point.x.bitPattern.bigEndian,
                                      y: point.y.bitPattern.bigEndian,
                                      z: point.z.bitPattern.bigEndian,
                                      r: color.r,
                                      g: color.g,
                                      b: color.b)
                
                dataBuffer.advanced(by: 2 + bytesLengthPerPoint * i).copyMemory(from: &point3d, byteCount: bytesLengthPerPoint)
            }
            
            webRTCClient?.sendData(of: dataBuffer, count: dataBufferByteLength)
//            dataBuffer.deallocate()
        }
        
        return
    }
    
    func pixelBufferToCGImage(pixelBuffer: CVPixelBuffer) -> CGImage? {
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        let context = CIContext(options: nil)
        let cgImage = context.createCGImage(ciImage, from: ciImage.extent)
        return cgImage
    }
    
    func createBigEndianPoint(_ x: Float32, _ y: Float32, _ z: Float32, _ r: UInt8, _ g: UInt8, _ b: UInt8) -> UnsafeMutableRawPointer {
        let pointer = UnsafeMutableRawPointer.allocate(byteCount: 15, alignment: 8)
        
        // View allocated memmory as a buffer
        let bufferPointer = UnsafeMutableRawBufferPointer(start: pointer, count: 15)
        bufferPointer.storeBytes(of: x.bitPattern.bigEndian, toByteOffset: 0, as: UInt32.self)
        bufferPointer.storeBytes(of: y.bitPattern.bigEndian, toByteOffset: 4, as: UInt32.self)
        bufferPointer.storeBytes(of: z.bitPattern.bigEndian, toByteOffset: 8, as: UInt32.self)
        bufferPointer.storeBytes(of: r, toByteOffset: 12, as: UInt8.self)
        bufferPointer.storeBytes(of: g, toByteOffset: 13, as: UInt8.self)
        bufferPointer.storeBytes(of: b, toByteOffset: 14, as: UInt8.self)
        
        return pointer
    }
    
    func processImageAndDepth(colorMap: CVPixelBuffer,
                              depthMap: CVPixelBuffer,
                              confidenceMap: CVPixelBuffer,
                              confidenceThreshold: Int) -> (Data?, Data?) {
        
        customScope.begin()
        
        // GPU에 명령을 전달하기 위해 CommandQueue에 Buffer 생성
        guard let commandBuffer = commandQueue.makeCommandBuffer() else {
            print("Metal Buffer Initialization error")
            return (nil, nil)
        }
        
        // Metal 함수 로드
        guard let computeFunction = library.makeFunction(name: "resize_and_filter_yuv_image"),
              let computePipelineState = try? device.makeComputePipelineState(function: computeFunction) else {
            print("Metal Function Initialization error")
            return (nil, nil)
        }
        
//        guard let cameraCGImage = pixelBufferToCGImage(pixelBuffer: colorMap),
//              let pixelData = cameraCGImage.dataProvider?.data,
//              let pixelDataPtr = CFDataGetBytePtr(pixelData) else {
//            print("Image Transformation Error")
//            return (nil, nil)
//        }
        
        // colorMap, depthMap, confidenceMap -> Metal MTLBuffer로 변환
        var colorMapInfo = ImageMapInfo(colorMap, pixelType: UInt32.self)
//        let colorMapMTLBuffer = device.makeBuffer(bytes: pixelDataPtr,
//                                                  length: colorMapInfo.bufferLength,
//                                                  options: .storageModeShared)
        
        let yWidth = CVPixelBufferGetWidthOfPlane(colorMap, 0)
        let yHeight = CVPixelBufferGetHeightOfPlane(colorMap, 0)
        let cbcrWidth = CVPixelBufferGetWidthOfPlane(colorMap, 1)
        let cbcrHeight = CVPixelBufferGetHeightOfPlane(colorMap, 1)
        
        var yTextureRef: CVMetalTexture?
        var cbcrTextureRef: CVMetalTexture?
        CVMetalTextureCacheCreateTextureFromImage(nil, textureCache!, colorMap, nil, .r8Unorm, yWidth, yHeight, 0, &yTextureRef)
        CVMetalTextureCacheCreateTextureFromImage(nil, textureCache!, colorMap, nil, .rg8Unorm, cbcrWidth, cbcrHeight, 1, &cbcrTextureRef)
        
        guard let yTexture = CVMetalTextureGetTexture(yTextureRef!),
              let cbcrTexture = CVMetalTextureGetTexture(cbcrTextureRef!) else {
            print("Failed to create Metal YUV textures")
            return (nil, nil)
        }
        
        var depthMapInfo = ImageMapInfo(depthMap, pixelType: Float32.self)
        let depthMapMTLBuffer = device.makeBuffer(bytesNoCopy: depthMapInfo.ptr,
                                                  length: depthMapInfo.bufferLength,
                                                  options: .storageModeShared,
                                                  deallocator: nil)
        
        var confidenceMapInfo = ImageMapInfo(confidenceMap, pixelType: UInt8.self)
        let confidenceMapMTLBuffer = device.makeBuffer(bytesNoCopy: confidenceMapInfo.ptr,
                                                       length: confidenceMapInfo.bufferLength,
                                                       options: .storageModeShared,
                                                       deallocator: nil)
        
        var imageResizeRatio = simd_float2(
            Float(colorMapInfo.width) / Float(depthMapInfo.width),
            Float(colorMapInfo.height) / Float(depthMapInfo.height))
        
        // 리사이징된 이미지를 저장할 버퍼 생성 (해상도를 depthMap에 일치)
        let imageTexture = device.makeBuffer(length: depthMapInfo.count * MemoryLayout<UInt8>.stride * 4, options: .storageModePrivate)
        
        // 필터링된 깊이 값을 저장할 버퍼 생성
        let depthTexture = device.makeBuffer(length: depthMapInfo.count * MemoryLayout<Float>.stride, options: .storageModePrivate)
        
        // 기타 변수들 생성
        var threshold = confidenceThreshold
        var dw = UInt32(depthMapInfo.width)
        var dh = UInt32(depthMapInfo.height)
        var cw = UInt32(colorMapInfo.width)
        var ch = UInt32(colorMapInfo.height)
        
        // Make commands for GPU
        let computeEncoder = commandBuffer.makeComputeCommandEncoder()!
        computeEncoder.setComputePipelineState(computePipelineState)
        computeEncoder.setBytes(&dw,
                                length: MemoryLayout<UInt32>.stride,
                                index: 0)
        computeEncoder.setBytes(&dh,
                                length: MemoryLayout<UInt32>.stride,
                                index: 1)
        computeEncoder.setBytes(&cw,
                                length: MemoryLayout<UInt32>.stride,
                                index: 2)
        computeEncoder.setBytes(&ch,
                                length: MemoryLayout<UInt32>.stride,
                                index: 3)
        computeEncoder.setBytes(&imageResizeRatio,
                                length: MemoryLayout<simd_float2>.stride,
                                index: 4)
        computeEncoder.setBytes(&threshold,
                                length: MemoryLayout<Int>.stride,
                                index: 5)
        
//        computeEncoder.setBuffer(colorMapMTLBuffer, offset: 0, index: 6)
        computeEncoder.setBuffer(depthMapMTLBuffer, offset: 0, index: 6)
        computeEncoder.setBuffer(confidenceMapMTLBuffer, offset: 0, index: 7)
        computeEncoder.setBuffer(imageTexture, offset: 0, index: 8)
        computeEncoder.setBuffer(depthTexture, offset: 0, index: 9)
        
        computeEncoder.setTexture(yTexture, index: 0)
        computeEncoder.setTexture(cbcrTexture, index: 1)
        
        // 스레드 그룹 설정 및 실행
        let threadsPerThreadgroup = MTLSizeMake(16, 16, 1)
        let threadgroupsPerGrid = MTLSizeMake((depthMapInfo.width + 15) / 16, (depthMapInfo.height + 15) / 16, 1)
        
        computeEncoder.dispatchThreadgroups(threadgroupsPerGrid, threadsPerThreadgroup: threadsPerThreadgroup)
        computeEncoder.endEncoding()
        
        // Blit
        let blitEncoder = commandBuffer.makeBlitCommandEncoder()!
        
        let imageBuffer = device.makeBuffer(length: imageTexture!.length, options: .storageModeShared)!
        let depthBuffer = device.makeBuffer(length: depthTexture!.length, options: .storageModeShared)!
        blitEncoder.copy(from: imageTexture!, sourceOffset: 0, to: imageBuffer, destinationOffset: 0, size: imageTexture!.length)
        blitEncoder.copy(from: depthTexture!, sourceOffset: 0, to: depthBuffer, destinationOffset: 0, size: depthTexture!.length)
        
        blitEncoder.endEncoding()
        
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        
        // 리사이즈된 이미지와 필터링된 깊이 맵을 CVPixelBuffer로 변환해 반환
        let resizedColorData = serializeMTLBuffer(imageBuffer, length: depthMapInfo.bufferLength)
        let filteredDepthData = serializeMTLBuffer(depthBuffer, length: depthMapInfo.bufferLength)
        
        return (resizedColorData, filteredDepthData)
    }
    
    func serializeMTLBuffer(_ buffer: MTLBuffer, length: Int) -> Data {
        let pointer = buffer.contents()
        return Data(bytes: pointer, count: length)
    }
    
    func decomposeCameraProjection(from projection: simd_float4x4) -> (near: Float, far: Float, fov: Float, aspect: Float) {
//        let projection = frame.camera.projectionMatrix
        
        let aspect = projection[1][1] / projection[0][0]
        let fov = 2.0 * atan( 1.0/projection[1][1] ) * 180.0 / Float.pi
        let near = projection[3][2] / projection[2][2]
        let far = projection[3][2] / (projection[2][2] + 1.0)
        
        return (near, far, fov, aspect)
    }
    
    func getWorldBiasMatrix(with marker: ARAnchor, callback: @escaping () -> Void ) {
        getActiveMarkerModelMatrix(targetURL: marker.name!) { (_ matrix: simd_float4x4) in
            self.worldBiasMatrix = matrix * marker.transform.inverse
            callback()
        }
    }
    
    func session(_ session: ARSession, didFailWithError error: Error) {
        // Present an error message to the user
        print("session error")
        isARSessionRunning = false
        
    }
    
    func sessionWasInterrupted(_ session: ARSession) {
        // Inform the user that the session has been interrupted, for example, by presenting an overlay
        print("sessionWasInterrupted")
        isARSessionRunning = false
    }
    
    func sessionInterruptionEnded(_ session: ARSession) {
        // Reset tracking and/or remove existing anchors if consistent tracking is required
        print("sessionInterruptionEnded")
        isARSessionRunning = true
    }
     
    func session(_ session: ARSession, cameraDidChangeTrackingState camera: ARCamera) {
        let state = ("Tracking: " + describe(camera.trackingState))
        print(state)
        
        self.sendMessageToiPad(state)
    }
    
    private func describe(_ state: ARCamera.TrackingState) -> String {
        switch state {
        case .notAvailable:
            return "notAvailable"
        case .normal:
            return "normal"
        case .limited(let reason):
            switch reason {
            case .initializing:         return "limited(initializing)"
            case .relocalizing:         return "limited(relocalizing)"
            case .excessiveMotion:      return "limited(excessiveMotion)"
            case .insufficientFeatures: return "limited(insufficientFeatures)"
            @unknown default:           return "limited(unknown)"
            }
        }
    }
    
    func resetARSession() {
        print("resetARSession")
        targetStorage.reset()
        worldBiasMatrix = simd_float4x4.identity()
        worldCalibrationState = .none
        wxrARSession = .half
        arConfiguration = ARWorldTrackingConfiguration()
        
        guard let referenceImages = ARReferenceImage.referenceImages(inGroupNamed: "AR Resources", bundle: nil) else {
            fatalError("Failed to load AR reference images.")
        }
        (arConfiguration as! ARWorldTrackingConfiguration).detectionImages = referenceImages
        
//        (arConfiguration as! ARWorldTrackingConfiguration).planeDetection = [.vertical]
        
        let supportedFormats = ARWorldTrackingConfiguration.supportedVideoFormats
        // supportedFormats[0]  = image = 1920 * 1440, FPS = 60, depth = 256 * 192
        // supportedFormats[12] = image = 3840 * 2160, FPS = 30, depth = 256 * 144
        arConfiguration.videoFormat = supportedFormats[12]
        arConfiguration.isLightEstimationEnabled = false
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) {
            arConfiguration.frameSemantics = .sceneDepth
        }
//        if ARWorldTrackingConfiguration.supportsFrameSemantics(.smoothedSceneDepth) {
//            arConfiguration.frameSemantics = .smoothedSceneDepth
//        }
        
        // Reconstruction을 수행 (image, depth를 보내면서 필요 없어짐)
        // 2025/09/05 mesh reconstruction 설정이 위치 추정에 도움이 되는가?
        if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
            (arConfiguration as! ARWorldTrackingConfiguration).sceneReconstruction = .mesh
        }
        
        isPointsSending = false
        arRunOptions = [.resetTracking, .removeExistingAnchors, .stopTrackedRaycasts]
    }
    
    func resumeARSession() {
        print("resumeARSession")
        
        arscnView.session.run(arConfiguration, options: arRunOptions)
        arRunOptions = []
        isARSessionRunning = true
    }

    func pauseARSession() {
        print("pauseARSession")
        
        // Pause the view's session
        arscnView.session.pause()
        isARSessionRunning = false
    }

    func updateARConfiguration() {
        print("updateARConfiguration")
        
        let targets = targetStorage.getTargets().compactMap { $0.feature as? ARReferenceImage }
        let refImageSet = Set(targets)
        (arConfiguration as! ARWorldTrackingConfiguration).detectionImages = refImageSet
        (arConfiguration as! ARWorldTrackingConfiguration).maximumNumberOfTrackedImages = refImageSet.count
        
        guard isARSessionRunning == true else { return }
        resumeARSession()
    }
    
    @objc func needUpdateProjectionMatrix() {
        print("needUpdateProjectionMatrix")
        isNeedUpdateCameraProjectionMatrix = true
    }
    
    func processImage(_ image: CVPixelBuffer) -> Data? {
        CVPixelBufferLockBaseAddress(image, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
        
        let width = CVPixelBufferGetWidth(image)
        let height = CVPixelBufferGetHeight(image)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(image)
        let size = height * bytesPerRow
    
        // Base address of the pixel buffer
        guard let baseAddress = CVPixelBufferGetBaseAddress(image) else {
            return nil
        }
        
        // Check if buffer size is sufficient, if not, reallocate
        if imageBufferSize != size {
            imageBuffer?.deallocate() // Free existing buffer
            imageBuffer = UnsafeMutableRawPointer.allocate(byteCount: size, alignment: MemoryLayout<UInt8>.alignment)
            imageBufferSize = size
        }
        
        // Copy pixel buffer data into reusable buffer
        memcpy(imageBuffer, baseAddress, size)
        
        return Data(bytesNoCopy: imageBuffer!, count: size, deallocator: .none)
    }
    
    func compressDepthMap(_ depthMap: CVPixelBuffer) -> Data? {
        CVPixelBufferLockBaseAddress(depthMap, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(depthMap, .readOnly) }
        
        let width = CVPixelBufferGetWidth(depthMap)
        let height = CVPixelBufferGetHeight(depthMap)
        let size = width * height * MemoryLayout<Float>.size
        
        if depthBufferSize != size {
            depthBuffer?.deallocate()  // 기존 버퍼 해제
            depthBuffer = UnsafeMutableRawPointer.allocate(byteCount: size, alignment: MemoryLayout<Float>.alignment)
            depthBufferSize = size
        }
        
        guard let baseAddress = CVPixelBufferGetBaseAddress(depthMap) else {
            return nil
        }
        
        memcpy(depthBuffer, baseAddress, size)
        
        return Data(bytesNoCopy: depthBuffer!, count: size, deallocator: .none)
        
//        let depthBaseAddress = CVPixelBufferGetBaseAddress(depthMap)!.assumingMemoryBound(to: Float.self)
//        var depthData = Data(bytes: depthBaseAddress, count: width * height * MemoryLayout<Float>.size)
        
//        let depthPointer = UnsafeBufferPointer(start: depthBaseAddress, count: width * height)
//        let depthArray = Array(depthPointer)
//        print(depthArray.max())
        
//        let floatArray: [Float] = depthData.withUnsafeBytes {
//            Array(UnsafeBufferPointer<Float>(start: $0.bindMemory(to: Float.self).baseAddress!, count: width * height))
//        }
//        let firstFiveValues = floatArray.prefix(5)
//        print("First 5 pixel depth values: \(firstFiveValues)")
//
//        // 마지막 다섯 개의 Float 값 출력
//        let lastFiveValues = floatArray.suffix(5)
//        print("Last 5 pixel depth values: \(lastFiveValues)")
        
//        compress(data: depthData, using: COMPRESSION_LZ4)
//        return depthData
        
        
        
        
        
        
//        let compressedData = compress(data: depthData, using: COMPRESSION_LZ4)
//        var start = DispatchTime.now()
//        let compressedData = compressLZ4(depthData)
//        var end = DispatchTime.now()
        
//        var nanoTime = end.uptimeNanoseconds - start.uptimeNanoseconds  // 나노초 단위로 차이 계산
//        var milliTime = Double(nanoTime) / 1_000_000
//        var nanoTime = end - start  // 나노초 단위로 차이 계산
//        var milliTime = Double(nanoTime)
//        print("compress : ", milliTime)
        
//        start = DispatchTime.now()
//        compress(data: depthData, using: COMPRESSION_LZ4)
//        end = DispatchTime.now()
//        
//        nanoTime = end.uptimeNanoseconds - start.uptimeNanoseconds  // 나노초 단위로 차이 계산
//        milliTime = Double(nanoTime) / 1_000_000
//        print("compress : ", milliTime)
        
//        return compressedData
    }
    
    func compress(data: Data, using algorithm: compression_algorithm) -> Data? {
        let sourceBuffer = [UInt8](data)
        let destinationBufferSize = data.count
        print(destinationBufferSize)
        let destinationBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: destinationBufferSize)
        defer {
            destinationBuffer.deallocate()
        }
        
        let compressedSize = compression_encode_buffer(destinationBuffer, destinationBufferSize, sourceBuffer, data.count, nil, algorithm)
        
        let result = Data(bytes: destinationBuffer, count: compressedSize)
            
//        let byteArray = [UInt8](result)
//        print("Byte array: \(byteArray)")
//        print(result)
            
        return result
    }
    
    func compressLZ4(_ data: Data) -> Data? {
        let compressedData = LZ4.compress(data: data)
//        let compressedArray = [UInt8](compressedData)

//        print(compressedArray)
        
        return compressedData
    }
    
    func decompressDepthMap(_ compressedData: Data) -> [Float]? {
        let sourceBuffer = [UInt8](compressedData)
        let destinationBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 256 * 192 * MemoryLayout<Float>.size)
        defer {
            destinationBuffer.deallocate()
        }

        let decompressedSize = compression_decode_buffer(destinationBuffer, 256 * 192 * MemoryLayout<Float>.size, sourceBuffer, sourceBuffer.count, nil, COMPRESSION_LZ4)

        if decompressedSize == 0 {
            print("Decompression failed")
            return nil
        }

        let floatBuffer = destinationBuffer.withMemoryRebound(to: Float.self, capacity: decompressedSize / MemoryLayout<Float>.size) {
            Array(UnsafeBufferPointer(start: $0, count: decompressedSize / MemoryLayout<Float>.size))
        }

        return floatBuffer
    }
    
    func saveToFile(data: Data, filename: String) {
        guard let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            print("Could not find the documents directory")
            return
        }
        
        let fileURL = documentsDirectory.appendingPathComponent(filename)
        
        do {
            try data.write(to: fileURL)
            print("File saved to: \(fileURL.path)")
        } catch {
            print("Error saving file: \(error)")
        }
    }
}


struct Point3D {
    var x: UInt32
    var y: UInt32
    var z: UInt32
    var r: UInt8
    var g: UInt8
    var b: UInt8
}

struct PointColor {
    var r: UInt8
    var g: UInt8
    var b: UInt8
    var a: UInt8
}

struct CloudPoint {
    let x: Float32
    let y: Float32
    let z: Float32
    let r: UInt8
    let g: UInt8
    let b: UInt8
}

struct ImageMapInfo {
    var ptr: UnsafeMutableRawPointer
    var width: Int
    var height: Int
    var count: Int
    var bufferLength: Int
    
    init<T>(_ image: CVPixelBuffer, pixelType: T.Type) {
        CVPixelBufferLockBaseAddress(image, .readOnly)
        
        ptr = CVPixelBufferGetBaseAddress(image)!
        width = CVPixelBufferGetWidth(image)
        height = CVPixelBufferGetHeight(image)
        count = width * height
        bufferLength = count * MemoryLayout<T>.stride
        
        CVPixelBufferUnlockBaseAddress(image, .readOnly)
    }
}
