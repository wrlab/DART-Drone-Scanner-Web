//
//  WebpageViewController+WKScriptMessageHandler.swift
//  WXR Browser
//
//  Created by WRL on 2020/05/04.
//  Copyright © 2020 WRL. All rights reserved.
//

import WebKit
import ARKit
import SocketIO
import WebRTC
import SceneKit.ModelIO

@objc
protocol WXRNativeInterface {
    func onEnterWorkspace()
    func loadTarget(targetURL targetPath: String, isBase: Bool)
    func loadBindedGeometry(targetURL targetPath: String,
                           uuid key: String,
                           vertex vertexBuffer: [Float],
                           index indexBuffer: [Any],
                           primitive primitiveType: String?)
    func unloadTarget(targetURL targetPath: String)
    func onEnterAR()
    func onExitAR()
    
    func onInitStreaming(wid: Int, token: String)
    func onAddStreamingChannel(type: Int)
    func onRemoveStreamingChannel(type: Int)
    func setLidarRangeLimit(value: Double)
    func setlidarConfidence(value: Int)
    func queryARRaycast(queryId: Int, origin: [Float], direction: [Float])
    func setAutoXRCoodinateCreationSwitch(value: Bool)
    func createXRCoordinates()
    func printServerLog(_ log: String)
}

protocol WXRJSInterface {
    func setCameraProjection(near: Float, far: Float, fov: Float, aspect: Float)
    func forwardMatrix(frameNumber: Int, targetCnt: Int, targetURL: String, matrix: [Float])
    func getActiveMarkerModelMatrix(targetURL: String, callback: @escaping (_ matrix: simd_float4x4) -> Void)
    func setStreamingTokenNull()
    func raycastResult(queryId: Int, point: simd_float3?)
}

@objc
extension WebpageViewController: WKScriptMessageHandler {
    
    func MakeUuserContentController() -> WKUserContentController {
        let controller = WKUserContentController()
        
        let interfaceList = WebpageViewController.getMethodList(conformsTo: WXRNativeInterface.self)
        interfaceList.forEach { controller.add(self, name: $0) }
        
        return controller
    }
    
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any] else { return }
        
        switch message.name {
        case "onEnterWorkspace":
            onEnterWorkspace()
        case "loadTarget":
            let target = body["arg1"] as! String,
                isBase = body["arg2"] as! Bool
            loadTarget(targetURL: target, isBase: isBase)
        case "loadBindedGeometry":
            let target = body["arg1"] as! String,
//                transformArray = (body["arg2"] as! [NSNumber]).map { $0.floatValue },
//                transform = simd_float4x4(transformArray)!,
                uuid = body["arg2"] as! String,
                vertexArray = try! (body["arg3"] as! [String: Float]).toSequentialArray(),
                primitive = body["arg5"] as? String
            
            let indexArray: [Any]
            if vertexArray.count > 65535 {
                indexArray = try! (body["arg4"] as! [String: UInt32]).toSequentialArray()
            } else {
                indexArray = try! (body["arg4"] as! [String: UInt16]).toSequentialArray()
            }
            loadBindedGeometry(targetURL: target,
                               uuid: uuid,
                               vertex: vertexArray,
                               index: indexArray,
                               primitive: primitive)
        case "unloadTarget":
            let target = body["arg1"] as! String
            unloadTarget(targetURL: target)
        case "onEnterAR":
            onEnterAR()
        case "onExitAR":
            onExitAR()
        case "onInitStreaming":
            let wid = body["arg1"] as! Int,
                token = body["arg2"] as! String
            onInitStreaming(wid: wid, token: token)
        case "onAddStreamingChannel":
            let type = body["arg1"] as! Int
            onAddStreamingChannel(type: type)
        case "onRemoveStreamingChannel":
            let type = body["arg1"] as! Int
            onRemoveStreamingChannel(type: type)
        case "setLidarRangeLimit":
            let value = body["arg1"] as! Double
            setLidarRangeLimit(value: value)
        case "setlidarConfidence":
            let value = body["arg1"] as! Int
            setlidarConfidence(value: value)
        case "queryARRaycast":
            let queryId = body["arg1"] as! Int,
                origin = (body["arg2"] as! [Double]).map { e in Float(e) },
                direction = (body["arg3"] as! [Double]).map { e in Float(e) }
            queryARRaycast(queryId: queryId, origin: origin, direction: direction)
        case "setAutoXRCoodinateCreationSwitch":
            let value = body["arg1"] as! Bool
            setAutoXRCoodinateCreationSwitch(value: value)
        case "createXRCoordinates":
            if createdQRcoor == false {
                QRButtonPressed()
            }
            createXRCoordinates()
        case "printServerLog":
            let log = body["arg1"] as! String
            printServerLog(log)
        default:
            print("no user message handler match")
        }
    }
}


extension WebpageViewController: WXRNativeInterface {
    
    /* Web -> App interface */
    func onEnterWorkspace() {
        print("onEnterWorkspace")
        navigationController?.setNavigationBarHidden(true, animated: true)
        navigationController?.setToolbarHidden(true, animated: true)
        setWebviewFullscreen()
        resetARSession()
        
        
        // Initialize WebRTCClient
        var iceServers = [RTCIceServer]()
        iceServers.append(RTCIceServer(urlStrings: ["stun:stun.l.google.com:19302"]))
        iceServers.append(RTCIceServer(urlStrings: ["turn:numb.viagenie.ca"], username: "webrtc@live.com", credential: "muazkh"))
        webRTCClient = WebRTCClient(iceServers: iceServers)
    }
    
    func loadTarget(targetURL targetPath: String, isBase: Bool) {
        print("loadTarget: \(targetPath)")
        
        // Resolve domain name from current webview
        var targetURL = URLComponents(url: webView.url!, resolvingAgainstBaseURL: true)!
        targetURL.query = nil
        targetURL.path = targetPath + "/general"
        guard let _ = targetURL.url else {
            showAlert(message: "Cannot resolve the target url: \(webView.url!) + \(targetPath)")
            return
        }
        
        print("targetURL = \(targetURL)")
        
        let targetURLCopy = targetURL
        
        Task {
            do {
                let session = await makeSessionWithConnectSidOnly()
                let (data, response) = try await session.data(from: targetURLCopy.url!)
                
                guard let httpResponse = response as? HTTPURLResponse else {
                    throw URLSessionDataError.invalidHttpResponse
                }

                // Handle Decode Data into Model
                switch httpResponse.statusCode {
                    case 401: throw URLSessionDataError.reponse401
                    case 404: throw URLSessionDataError.reponse404
                    default: break
                }
                
                DispatchQueue.main.async {
                    let is3DObjectData = data[0] == 1
                    if is3DObjectData {
                        // Add 3D feature into ARKit
                    } else {
                        // Add 2D feature into ARKit
                        let width = data.subdata(in: Range<Data.Index>(1...4)).toFloat(),
                            image = UIImage(data: data[13...]),
                            ref = ARReferenceImage(image!.cgImage!, orientation: .up, physicalWidth: CGFloat(width))
                        ref.name = targetPath
                        
                        // Register the target information to the targetStorage
                        var target = self.targetStorage.getTarget(forKey: targetPath) ?? Target(targetURL: targetPath)
                        target.isBase = isBase
                        target.feature = ref
                        self.targetStorage.addTarget(target)
                        
                        let node = SCNNode()
                        node.name = targetPath
                        node.isHidden = true
                        self.arscnView.scene.rootNode.addChildNode(node)

                        self.updateARConfiguration()
                    }
                }
            } catch {
                print("Unexpected error: \(error).")
                showAlert(message: "Unexpected error in target downloading: \(error)")
            }
        }
    }
    
    func loadBindedGeometry(targetURL targetPath: String, uuid key: String, vertex vertexBuffer: [Float], index indexBuffer: [Any], primitive primitiveType: String? = nil) {
        print("loadBindedGeometry: \(targetPath)")
        
        let primitiveType = primitiveType ?? "triangles"
        
        let geometry: MDLMesh
        var tf: simd_float4x4
        if let indexBuffer = indexBuffer as? [UInt16] {
            print("[UInt16]")
            geometry = renderer.createMDLMesh(vertices: vertexBuffer, indices: indexBuffer)
//            geometry = renderer.makeCube()
//            geometry = MDLMesh(scnGeometry: SCNBox())
            tf = simd_float4x4.identity()
        } else if let indexBuffer = indexBuffer as? [UInt32] {
            print("[UInt32]")
            geometry = renderer.createMDLMesh(vertices: vertexBuffer, indices: indexBuffer)
            tf = simd_float4x4.identity()
        } else {
            return
        }

        let model = MetalNode(name: nil, mdlMesh: geometry, transform: tf)!

        var target = targetStorage.getTarget(forKey: targetPath) ?? Target(targetURL: targetPath)
        target.bindedObjects.append(model)
        target.isHidden = true
        targetStorage.addTarget(target)
        
        let node = SCNNode(mdlObject: geometry)
        guard let targetNode = arscnView.scene.rootNode.childNode(withName: targetPath, recursively: true) else {
            showAlert(message: "Target node for '\(targetPath)' was not created.")
            return
        }
        targetNode.addChildNode(node)
        
        getMarkerToGeometryTransform(targetURL: targetPath, geometryUuid: key) { (_ matrix: simd_float4x4) in
            let m = matrix * simd_float4x4.scale(1,1,1)
            model.transform = m
            node.transform = SCNMatrix4(m)
        }

        updateARConfiguration()
    }
    
    func unloadTarget(targetURL targetPath: String) {
        print("unloadTarget")
        guard let _ = targetStorage.removeTarget(forKey: targetPath) else { return }
        updateARConfiguration()
    }
    
    func onEnterAR() {
        print("onEnterAR")
        isARMode = true
        isNeedUpdateCameraProjectionMatrix = true
        LockToLandscapeRight()
        setWebViewOpaque(false)
        resumeARSession()
        
        // ARMode에 접속하면 바로 ROS, iPad 연결 수립
        if rosState == false { onHostPopup() }
    }
    
    func onExitAR() {
        print("onExitAR")
        guard isARMode else {
            return 
        }
        releaseDeviceOrientationLock()
        setWebViewOpaque(true)
        pauseARSession()
        destroyWebRTCSession()
        isARMode = false
        worldCalibrationState = .none
        wxrARSession = .half
        arscnView.scene.rootNode.childNodes.forEach {
            $0.enumerateChildNodes { (node, stop) in
                node.removeFromParentNode()
            }
        }
        targetStorage.getTargets().forEach {
            $0.bindedObjects = []
        }
        
        createdQRcoor = false
    }
    
    func onInitStreaming(wid: Int, token: String) {
        print("onInitStreaming: \(wid), \(token)")
        
        guard let origin = getCurrentOrigin(),
              let originURL = URL(string: origin),
              let webRTCClient = self.webRTCClient else {
                  print("onInitStreaming error")
                  return
        }
        
        // Create screen sharing track
        webRTCClient.createScreenCaptureTrack()
        
        // Create 360 video track
        // 360 video capturing automatically starts when a camera device is connected
        webRTCClient.create360SphericalVideoTrack()
        
        // Create video sharing track
//        webRTCClient.createVideoCaptureTrack()
        
        // Start signaling
        WKWebsiteDataStore.default().httpCookieStore.getAllCookies { cookies in
            webRTCClient.connectSignalServer(to: originURL, with: cookies, wid: wid, token: token)
        }
    }
    
    /// Open streaming channel for data communication.
    /// Multiple opening calls for the same type of streaming channel are considered as a single call.
    /// This means the app does not open duplicated channels for the same use.
    ///
    /// - Parameters:
    ///     - type: The channel type to open. At current, each channel can be opened respectively.
    ///             0: Channel for general purpose data streaming.
    ///             1: Channel for streaming an environment object of point cloud or mesh.
    ///             2: Channel for screen sharing.
    ///             3: Channel for 360 live video streaming.
    func onAddStreamingChannel(type: Int) {
        print("onAddStreamingChannel: \(type)")
        
        let streamingChannel = WebRTCClient.StreamingChannel(rawValue: 1 << type)
        guard let webRTCClient = self.webRTCClient,
              !webRTCClient.openedStreamingChannel.contains(streamingChannel) else {
            print("onAddStreamingChannel error")
            return
        }
        
        switch streamingChannel {
        case .general:
            break
            
        case .environment:
            break
            
        case .screenShare:
            webRTCClient.startScreenCapture()
            break
            
        case .spherical:
            break
            
        case .scanData:
            if record == true {
                let dateFormatter = DateFormatter()
                dateFormatter.dateFormat = "yyyyMMdd_HHmmss"
                let dateString = dateFormatter.string(from: Date())
                let fileName = "ScanVideo_\(dateString)"

                let documentsDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
                let url = documentsDir.appendingPathComponent("\(fileName).h264")
                
                do {
                    let res = arConfiguration.videoFormat.imageResolution
                    let fps = arConfiguration.videoFormat.framesPerSecond
                    videoEncoder = try VideoFrameEncoder(width: Int(res.width), height: Int(res.height), fps: fps, outputURL: url)
                    print("VideoEncoder Start: \(url.lastPathComponent)")
                } catch {
                    print("VideoEncoder Initialize Error: \(error)")
                }
            }
            
            break
            
        case .dronePose:    
            sendMessageToiPad("Ready to receive pose?")
            break
            
        default:
            break
        }
        
        webRTCClient.openedStreamingChannel.insert(streamingChannel)
    }
    
    /// Closing streaming channel.
    ///
    /// - Parameters:
    ///     - type: The channel type to close.
    ///             0: Channel for general purpose data streaming.
    ///             1: Channel for streaming an environment object of point cloud or mesh.
    ///             2: Channel for screen sharing.
    ///             3: Channel for 360 live video streaming.
    func onRemoveStreamingChannel(type: Int) {
        print("onRemoveStreamingChannel: \(type)")
        
        let streamingChannel = WebRTCClient.StreamingChannel(rawValue: 1 << type)
        guard let webRTCClient = self.webRTCClient,
              webRTCClient.openedStreamingChannel.contains(streamingChannel) else {
            print("onRemoveStreamingChannel error")
            return
        }
        
        switch streamingChannel {
        case .general:
            break
            
        case .environment:
            break
            
        case .screenShare:
            webRTCClient.stopScreenCapture()
            break
            
        case .spherical:
            break
        
        case .scanData:
            if record == true {
                scanDataTimer?.cancel()
                scanDataTimer = nil
                isScanDataTimerSet = false
                
                if let encoder = videoEncoder,
                   let origin = self.getCurrentOrigin(),
                   let wid = self.webRTCClient?.wid,
                   let timestamp = recordingStartTime {
                    
                    encoder.finish {
                        let h264URL = encoder.outputFileURL
                        if let uploadURL = URL(string: "\(origin)/uploadChunk?wid=\(wid)&timestamp=\(timestamp)") {
                            encoder.uploadFileInChunks(fileURL: h264URL, serverURL: uploadURL)
                        } else {
                            print("Failed to generate upload URL")
                        }
                        self.videoEncoder = nil
                    }
                }
            }
            
            
            break
            
        case .dronePose:
            break
            
        default:
            break
        }
        
        webRTCClient.openedStreamingChannel.remove(streamingChannel)
        
        if webRTCClient.openedStreamingChannel.isEmpty {
            print("openedStreamingChannel.isEmpty")
        }
    }
    
    func setLidarRangeLimit(value: Double) {
        self.lidarRangeLimit = value
    }
    
    func setlidarConfidence(value: Int) {
        self.lidarConfidence = value
    }
    
    func queryARRaycast(queryId: Int, origin: [Float], direction: [Float]) {
        let simdFrom = simd_make_float3(worldBiasMatrix!.inverse * simd_float4(simd_float3(origin), 1))
        let simdOffset = simd_make_float3(worldBiasMatrix!.inverse * simd_float4(simd_float3(direction), 0)) * 1000
        let result = physicalScene.rootNode.hitTestWithSegment(from: SCNVector3(simdFrom),
                                                               to: SCNVector3(simdFrom + simdOffset))

        var point: simd_float3? = nil
        if let firstResult = result.first {
            point = simd_make_float3(worldBiasMatrix! * simd_float4(firstResult.simdWorldCoordinates, 1))
        }
        
        raycastResult(queryId: queryId, point: point)        
    }
    
    func getCurrentOrigin() -> String? {
        guard let url = webView.url else {
            return nil
        }
        return url.absoluteString.components(separatedBy: url.path).first
    }
    
    func destroyWebRTCSession() {
        webRTCClient?.destroy()
        webRTCClient = nil
        setStreamingTokenNull()
    }
    
    func setAutoXRCoodinateCreationSwitch(value: Bool) {
        autoXRCoodinateCreationSwitch = value
    }
    
    func createXRCoordinates() {
        createXRCoodinatesOnNextFrame = true
    }
    
    func printServerLog(_ log: String) {
        print(log)
    }
}


extension WebpageViewController: WXRJSInterface {
    // iPad -> Web interface (Drone Scanning)
    func clickButtonRemotly(_ button: String) {
        let script = "document.querySelector('[ar-mode-controls]').components['ar-mode-controls'].clickButton('\(button)')"
        self.webView.evaluateJavaScript(script, completionHandler: jsCallComplete)
    }
    
    func changeAvatar(to avatar: String) {
        let script = "document.querySelector('[ar-mode-controls]').components['sync'].changeMyAvatar('\(avatar)')"
        self.webView.evaluateJavaScript(script, completionHandler: jsCallComplete)
    }
    
    /* App -> Web interface */
    func setCameraProjection(near: Float, far: Float, fov: Float, aspect: Float) {
        let script = "\(WXRARTrackerListenerJS).setCameraProjection(\(near), \(far), \(fov), \(aspect))"
        self.webView.evaluateJavaScript(script, completionHandler: jsCallComplete)
    }

    func forwardMatrix(frameNumber: Int, targetCnt: Int, targetURL: String, matrix: [Float]) {
        let script = "\(WXRARTrackerListenerJS).forwardMatrix(\(frameNumber), \(targetCnt), '\(targetURL)', \(matrix.description))"
        self.webView.evaluateJavaScript(script, completionHandler: jsCallComplete)
    }
    
    func getActiveMarkerModelMatrix(targetURL: String, callback: @escaping (_ matrix: simd_float4x4) -> Void) {
        let script = "\(WXRARTrackerListenerJS).activeMarkers.get('\(targetURL)').el.object3D.matrixWorld.toArray();"
        self.webView.evaluateJavaScript(script) { (id: Any?, error: Error?) in
            guard error == nil else {
                print(error!)
                return
            }
            
            let matrixFloatArray = (id as! [NSNumber]).map { $0.floatValue }
            let matrix = simd_float4x4(matrixFloatArray)!
            callback(matrix)
        }
    }
    
    func getMarkerToGeometryTransform(targetURL: String, geometryUuid: String, callback: @escaping (_ matrix: simd_float4x4) -> Void) {
        let script = """
(() => {
    let __marker = document.querySelector('#root').components['ar-mode-controls'].ARTracker.activeMarkers.get('\(targetURL)').el.object3D;
    let __object = document.querySelector('#root').object3D.getObjectByProperty('uuid', '\(geometryUuid)');
    __marker.updateMatrixWorld();
    __object.updateMatrixWorld();
    let mat = (new THREE.Matrix4()).copy(__marker.matrixWorld).invert();
    mat.multiply(__object.matrixWorld);
return mat.elements })();
"""

        self.webView.evaluateJavaScript(script) { (id: Any?, error: Error?) in
            guard error == nil else {
                print(error!)
                return
            }
            
            let matrixFloatArray = (id as! [NSNumber]).map { $0.floatValue }
            let matrix = simd_float4x4(matrixFloatArray)!
            callback(matrix)
        }
    }
    
    func raycastResult(queryId: Int, point: simd_float3?) {
        var pointString: String
        if let point = point {
            pointString = String(describing: point.toFloatArray())
        } else {
            pointString = "undefined"
        }
        let script = "\(WXRARTrackerListenerJS).raycastResult(\(queryId), \(pointString))"
        self.webView.evaluateJavaScript(script, completionHandler: jsCallComplete)
    }
    
    func setStreamingTokenNull() {
        let script = "document.querySelector('#root').components['ar-mode-controls'].streamingToken=null;"
        self.webView.evaluateJavaScript(script, completionHandler: jsCallComplete)
    }
    
    func showAlert(message: String) {
        let script = "alert(`\(message)`);"
        self.webView.evaluateJavaScript(script, completionHandler: jsCallComplete)
    }
    
    func setWebviewFullscreen() {
        let script = """
window.innerHeight = window.outerHeight;
const resizeEvent = new Event('resize');
window.dispatchEvent(resizeEvent);
"""
        self.webView.evaluateJavaScript(script, completionHandler: jsCallComplete)
    }
    
    func set360SphereRotationY() {
        let script = "\(WXRARTrackerListenerJS).set360SphereRotation();"
        self.webView.evaluateJavaScript(script, completionHandler: jsCallComplete)
    }
    
    func jsCallComplete(id: Any?, error: Error?) {
        guard error == nil else {
            print(error!)
            return
        }
    }
}
