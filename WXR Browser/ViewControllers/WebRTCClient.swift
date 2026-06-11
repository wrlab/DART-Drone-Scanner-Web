//
//  WebRTCClient.swift
//  WXR Browser
//
//  Copied from https://github.com/stasel/WebRTC-iOS/blob/master/WebRTC-Demo-App/Sources/Services/WebRTCClient.swift
//  Edited by WRL on 2021/02/13.
//  Copyright © 2021 WRL. All rights reserved.
//

import Foundation
import ReplayKit
import SocketIO
import WebRTC

class WebRTCClient: NSObject {
    // The `RTCPeerConnectionFactory` is in charge of creating new RTCPeerConnection instances.
    // A new RTCPeerConnection should be created every new call, but the factory is shared.
    private static let peerConnectionFactory: RTCPeerConnectionFactory = {
        let videoEncoderFactory = RTCDefaultVideoEncoderFactory()

        videoEncoderFactory.preferredCodec = RTCVideoCodecInfo(name: kRTCVideoCodecVp8Name)

        let videoDecoderFactory = RTCDefaultVideoDecoderFactory()
        return RTCPeerConnectionFactory(encoderFactory: videoEncoderFactory, decoderFactory: videoDecoderFactory)
    }()
    
//    weak var delegate: WebRTCClientDelegate?
    private var peerList = [String: RTCPeer]()
    private let defaultConfig: RTCConfiguration
    private let defaultConstraints = RTCMediaConstraints(mandatoryConstraints: nil, optionalConstraints: ["googCodec": "H264"])
//    private let rtcAudioSession =  RTCAudioSession.sharedInstance()
//    private let audioQueue = DispatchQueue(label: "audio")
//    private let mediaConstrains = [kRTCMediaConstraintsOfferToReceiveAudio: kRTCMediaConstraintsValueTrue, kRTCMediaConstraintsOfferToReceiveVideo: kRTCMediaConstraintsValueTrue]
    
    
    var wid: Int!
    private var token: String!
    private var socketManager: SocketManager!
    var webSocket: SocketIOClient!
    
    struct StreamingChannel: OptionSet {
        static let general = StreamingChannel(rawValue: 1 << 0)
        static let environment = StreamingChannel(rawValue: 1 << 1)
        static let screenShare = StreamingChannel(rawValue: 1 << 2)
        static let spherical = StreamingChannel(rawValue: 1 << 3)
        static let scanData = StreamingChannel(rawValue: 1 << 4)
        static let dronePose = StreamingChannel(rawValue: 1 << 5)
        
        let rawValue: Int
    }
    
    /// - TODO: Control streaming channels by 'openedStreamingChannel' option set
    var openedStreamingChannel: StreamingChannel = []
    
    let dataChannelBandwidth = 16 * 1024
    
    private var screenCapturer: RTCCustomFrameCapturer?
    private var screenCaptureTrack: RTCVideoTrack?
    
    var sphericalCapturer: RTCCustomFrameCapturer?
    private var sphericalCaptureTrack: RTCVideoTrack?
    
    private var videoCapturer: RTCCustomFrameCapturer?
    private var videoCaptureTrack: RTCVideoTrack?
    
    init(iceServers: [RTCIceServer]) {
        
        defaultConfig = RTCConfiguration()
        defaultConfig.iceServers = iceServers
        
        // Unified plan is more superior than planB
        defaultConfig.sdpSemantics = .unifiedPlan
        defaultConfig.candidateNetworkPolicy = .all
//        defaultConfig.iceConnectionReceivingTimeout = 5_000  // milliseconds
        
        // gatherContinually will let WebRTC to listen to any network changes and send any new candidates to the other client
        defaultConfig.continualGatheringPolicy = .gatherContinually
        
//        RTCSetMinDebugLogLevel(.verbose)
        
    }
    
    deinit {
        disconnectSignalServer()
        peerList.forEach {
            $1.peerConnection.close()
            $1.dataChannelList.forEach { $1.close() }
        }
    }
    
    func destroy() {
        disconnectSignalServer()
        peerList.forEach {
            $1.peerConnection.close()
            $1.dataChannelList.forEach { $1.close() }
        }
        peerList = [String:RTCPeer]()
        stopScreenCapture()
    }
    
    func connectSignalServer(to originURL: URL, with cookies: [HTTPCookie], wid: Int, token: String) {
//        print("connectSignalServer: \(originURL), \(cookies)")
        
        self.wid = wid
        self.token = token
        
        // socket initialization
        socketManager = SocketManager(socketURL: originURL, config: [.log(true), .reconnects(true), .cookies(cookies), .selfSigned(true)])

        webSocket = socketManager.defaultSocket
        
//        webSocket.onAny { event in
//            print("Socket event: \(event.event), with items: \(String(describing: event.items))")
//        }
        
        webSocket.on(clientEvent: .connect, callback: webSocketConnectedHandler)
        webSocket.on(clientEvent: .disconnect, callback: webSocketDisconnectedHandler)
        webSocket.on("needToConn", callback: webSocketNeedToConnHandler)
        webSocket.on("newIceCandidate", callback: webSocketNewIceCandidateHandler)
        webSocket.on("answer", callback: webSocketAnswerHandler)
        webSocket.on("removeUser", callback: webSocketRemoveUserHandler)
        webSocket.connect()
    }
    
    func disconnectSignalServer() {
//        webSocket.disconnect()
        socketManager?.disconnect()
        webSocket = nil
        socketManager = nil
    }
    
    // Create peer with default config
    func peer(to userSessionName: String) -> RTCPeer {
//        print("WebRTCClient connect:String")
        return peer(to: userSessionName, config: defaultConfig, constraints: defaultConstraints)
    }
    
    func peer(to userSessionName: String, config: RTCConfiguration, constraints: RTCMediaConstraints) -> RTCPeer {
//        print("WebRTCClient connect:String:RTCConfiguration:RTCMediaConstraints")
        
        let peerConnection = WebRTCClient.peerConnectionFactory.peerConnection(with: config, constraints: constraints, delegate: self)
//        let result = peerConnection?.setBweMinBitrateBps(NSNumber(value: 1*1000*1000), currentBitrateBps: NSNumber(value: 100*1000*1000), maxBitrateBps: NSNumber(value: 100*1000*1000))
//        print("setBweMinBitrateBps update result: \(result)")
        
        // Create media channel
        peerConnection!.add(screenCaptureTrack!, streamIds: ["screen_sharing"])
        peerConnection!.add(sphericalCaptureTrack!, streamIds: ["spherial_360"])
        
        if let videoCaptureTrack = videoCaptureTrack {
            let videoSender = peerConnection!.add(videoCaptureTrack, streamIds: ["video_sharing"])
            
            var parameters = videoSender?.parameters
            if var encoding = parameters?.encodings.first {
                encoding.scaleResolutionDownBy = NSNumber(value: 1.0) // 해상도 다운 방지
                encoding.maxBitrateBps = NSNumber(value: 4_000_000)   // 최대 비트레이트
                encoding.minBitrateBps = NSNumber(value: 2_000_000)   // 최소 비트레이트
                encoding.maxFramerate = NSNumber(value: 60)           // 최대 FPS 고정
                parameters?.encodings = [encoding]
                videoSender!.parameters = parameters!
                
                print("scaleResolutionDownBy:", encoding.scaleResolutionDownBy ?? -1)
                print("bitrate:", encoding.minBitrateBps ?? 0, "-", encoding.maxBitrateBps ?? 0)
                print("fps:", encoding.maxFramerate ?? -1)
            }
        } else {
            print("Error: videoCaptureTrack is nil")
        }
        
        // Create data channels: "envPoints", "envGeometry", "strings"
        var dataChannelList = [RTCPeer.DataChannelLabel: RTCDataChannel]()
        for label in RTCPeer.DataChannelLabel.allCases {
            let dataChannelConfig = RTCDataChannelConfiguration()
            let dataChannel = peerConnection!.dataChannel(forLabel: label, configuration: dataChannelConfig)
            dataChannel?.delegate = self
            dataChannelList[label] = dataChannel
        }
        
        // Create Peer instance
        let peer = RTCPeer(sessionName: userSessionName, mediaConstriants: constraints, peerConnection: peerConnection!, rtcClient: self, dataChannelList: dataChannelList)
        return peer
    }
    
    // Create serverPeer with default config
    func serverPeer(to userSessionName: String) -> RTCPeer {
        return serverPeer(to: userSessionName, config: defaultConfig, constraints: defaultConstraints)
    }
    
    func serverPeer(to userSessionName: String, config: RTCConfiguration, constraints: RTCMediaConstraints) -> RTCPeer {
        let peerConnection = WebRTCClient.peerConnectionFactory.peerConnection(with: config, constraints: constraints, delegate: self)

        peerConnection!.add(videoCaptureTrack!, streamIds: ["video_sharing"])
        
        let peer = RTCPeer(sessionName: userSessionName, mediaConstriants: constraints, peerConnection: peerConnection!, rtcClient: self, dataChannelList: [:])
        return peer
    }
    
    func createScreenCaptureTrack() {
        print("createScreenCaptureTrack")
        let videoSource = WebRTCClient.peerConnectionFactory.videoSource()
        videoSource.adaptOutputFormat(toWidth: 480, height: 360, fps: 30)
        screenCapturer = RTCCustomFrameCapturer(delegate: videoSource)
        
        screenCaptureTrack = WebRTCClient.peerConnectionFactory.videoTrack(with: videoSource, trackId: "envScreen")
        return
    }
    
    func create360SphericalVideoTrack() {
        print("create360SphericalVideoTrack")
        let videoSource = WebRTCClient.peerConnectionFactory.videoSource()
        sphericalCapturer = RTCCustomFrameCapturer(delegate: videoSource)
        
        sphericalCaptureTrack = WebRTCClient.peerConnectionFactory.videoTrack(with: videoSource, trackId: "envSpherical")
        return
    }
    
    func createVideoCaptureTrack() {
        print("createVideoCaptureTrack")

        let videoSource = WebRTCClient.peerConnectionFactory.videoSource()
        videoCapturer = RTCCustomFrameCapturer(delegate: videoSource)
        
        videoCaptureTrack = WebRTCClient.peerConnectionFactory.videoTrack(with: videoSource, trackId: "envVideo")
    }
}


// MARK: WebSocket events
extension WebRTCClient {

    func webSocketConnectedHandler(data: [Any], ack: SocketAckEmitter) {
        print("webSocketConnectedHandler")
        self.webSocket.emit("joinWSasStreamer", self.wid, self.token)
    }
    
    func webSocketDisconnectedHandler(data: [Any], ack: SocketAckEmitter) {
        print("webSocketDisconnectedHandler")
    }
    
    func webSocketNeedToConnHandler(data: [Any], ack: SocketAckEmitter) {
        print("webSocketNeedToConnHandler")
        guard let userSessionName = data[0] as? String else {
            print("needToConn: Invalid userSessionName")
            return
        }
        
        // ServerPeer와 일반 Peer를 구별하기 위한 조건문
        // ServerPeer는 일반 Peer와 달리 Drone의 VideoTrack만을 이용

        let p: RTCPeer
        if userSessionName == "ServerPeer" {
            p = serverPeer(to: userSessionName)
        } else {
            p = peer(to: userSessionName)
        }
        
        peerList[userSessionName] = p
        
        p.peerConnection.offer(for: p.mediaConstriants) { sdp, error in
            guard error == nil,
                  let localSDP = sdp else {
                print("offer callback error: error: \(String(describing: error)), sdp: \(String(describing: sdp))")
                return
            }
            
            p.peerConnection.setLocalDescription(localSDP) { error in
                guard error == nil else {
                    print("setLocalDescription callback error: \(String(describing: error))")
                    return
                }
                print("socket.emit offer")
                p.rtcClient.webSocket.emit("offer", p.sessionName, localSDP.sdp)
            }
        }
    }
    
    func webSocketNewIceCandidateHandler(data: [Any], ack: SocketAckEmitter) {
        print("webSocketNewIceCandidateHandler")
        guard let userSessionName = data[0] as? String,
              let sdpMid = data[1] as? String,
              let sdpMLineIndex = data[2] as? Int32,
              let sdpString = data[3] as? String else {
            print("needToConn: Invalid data[0]~[3]")
            return
        }
        print("webSocketNewIceCandidateHandler: \(userSessionName), \(sdpString), \(sdpMLineIndex), \(sdpMid)")
        
        let iceCandidate = RTCIceCandidate(sdp: sdpString, sdpMLineIndex: Int32(sdpMLineIndex), sdpMid: sdpMid)
        let peerConnection = peerList[userSessionName]!.peerConnection
        peerConnection.add(iceCandidate)
    }
    
    func webSocketAnswerHandler(data: [Any], ack: SocketAckEmitter) {
        print("webSocketAnswerHandler")
        guard let userSessionName = data[0] as? String,
              let sdpString = data[1] as? String else {
            print("userSessionName =", data[0])
            print("needToConn: Invalid userSessionName or sdp")
            return
        }
//        print(userSessionName, sdpString)
        
        let remoteSDP = RTCSessionDescription(type: .answer, sdp: sdpString)
        let peerConnection = peerList[userSessionName]?.peerConnection
        peerConnection?.setRemoteDescription(remoteSDP) { error in
            guard error == nil else {
                print("setRemoteDescription callback error: \(String(describing: error))")
                return
            }
            print("successfuly set remote sdp")
            
            self.runScheduledDataSending(session: userSessionName)
            print("webSocketAnswerHandler -> runScheduledDataSending")
        }
    }
    
    func webSocketRemoveUserHandler(data: [Any], ack: SocketAckEmitter) {
        print("webSocketRemoveUserHandler")
    }
    
    func runScheduledDataSending(session userSessionName: String) {
        let queue = DispatchQueue.global(qos: .background) // or some higher QOS level
        let channel = "strings"

        // Do somthing after 5 seconds
        queue.asyncAfter(deadline: .now() + 1) {
            // your task code here
            DispatchQueue.main.async {
                // maybe update UI here after task has finished
                
                if channel == "strings" {
                    print("datachannel send 'Hello'")
                    let buffer = RTCDataBuffer(data: "Hello".data(using: .utf8)!, isBinary: false)
                    self.peerList[userSessionName]?.dataChannelList[.strings]?.sendData(buffer)
                } else if channel == "points" {
                    print("datachannel send a point(0,1.234,0,#0000ff)")

                    var bytes = [UInt8](repeating: 0, count: 16)
                    var x: Float32 = 0
                    var y: Float32 = 1.234
                    var z: Float32 = 0
                    let r: UInt8 = 0
                    let g: UInt8 = 0
                    let b: UInt8 = 0xff

                    // Convert little endian to big endian
                    let ptx = UnsafeRawBufferPointer(start: &x, count: 4)
                    bytes[0] = ptx[3]
                    bytes[1] = ptx[2]
                    bytes[2] = ptx[1]
                    bytes[3] = ptx[0]

                    let pty = UnsafeRawBufferPointer(start: &y, count: 4)
                    bytes[4] = pty[3]
                    bytes[5] = pty[2]
                    bytes[6] = pty[1]
                    bytes[7] = pty[0]

                    let ptz = UnsafeRawBufferPointer(start: &z, count: 4)
                    bytes[8] = ptz[3]
                    bytes[9] = ptz[2]
                    bytes[10] = ptz[1]
                    bytes[11] = ptz[0]

                    bytes[12] = r
                    bytes[13] = g
                    bytes[14] = b
                    
//                    let _bt = self.createBigEndianPoint(0, 1.234, 0, 0, 0, 0xff)
//                    let data_2 = Data(bytesNoCopy: _bt, count: 15, deallocator: .free)
//                    let buffer = RTCDataBuffer(data: data_2, isBinary: true)
                    let buffer = RTCDataBuffer(data: Data(bytes), isBinary: true)
                    self.peerList[userSessionName]?.dataChannelList[.envPoints]?.sendData(buffer)
                }
                
            }
        }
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
    
    func sendData(of bytes: [UInt8]) {
        let buffer = RTCDataBuffer(data: Data(bytes), isBinary: true)
        peerList.forEach { $1.dataChannelList[.envPoints]?.sendData(buffer) }
    }
    
    /// Send point information contained in bytes array as bigEndian: [Float32, Float32, Float32, UInt8, UInt8, UInt8].
    /// - Parameter bytes: bytes array pointer of length 15. Allocated memmory is automatically released after using it.
    func sendData(of bytes: UnsafeMutableRawPointer) {
        let buffer = RTCDataBuffer(data: Data(bytesNoCopy: bytes, count: 15, deallocator: .free), isBinary: true)
        peerList.forEach { $1.dataChannelList[.envPoints]?.sendData(buffer) }
    }
    
    /// Send set of points contained in bytes array as bigEndian: [Float32, Float32, Float32, UInt8, UInt8, UInt8].
    /// - Parameters:
    ///   - bytes: Bytes array pointer. Allocated memmory is automatically released after using it.
    ///   - count: The number of points in the bytes array.
    func sendData(of bytes: UnsafeMutableRawPointer, count: Int) {
        let buffer = RTCDataBuffer(data: Data(bytesNoCopy: bytes, count: count, deallocator: .free), isBinary: true)
        peerList.forEach {
            guard let dataChannel = $1.dataChannelList[.envPointSet] else {
                return
            }
            if dataChannel.bufferedAmount < (1 << 20) {
                dataChannel.sendData(buffer)
            }
        }
    }
    
    /// Send string data.
    /// - Parameter str: String object containing letters. This is sended as encoded utf8 format.
    func sendData(of str: String) {
        let buffer = RTCDataBuffer(data: str.data(using: .utf8)!, isBinary: false)
        peerList.forEach { $1.dataChannelList[.strings]?.sendData(buffer) }
    }
    
    func sendScanData(_ data: Data) {
        let chunkSize = 16 * 1024
        
        var offset = 0
        while offset < data.count {
            let end = min(offset + chunkSize, data.count)
            let chunk = data.subdata(in: offset..<end)
            sendChunk(chunk)
            offset += chunkSize
        }
    }
    
    func sendPoseData(_ data: Data) {
        guard let poseDataChannel = peerList.first?.value.dataChannelList[.dronePose] else {
            print("dronePose channel is not available.")
            return
        }
        let buffer = RTCDataBuffer(data: data, isBinary: true)
        poseDataChannel.sendData(buffer)
    }
    
    func sendStringData(_ string: String) {
        guard let data = string.data(using: .utf8) else {
            print("Failed to convert string to data")
            return
        }
        
        let chunkSize = 16 * 1024
                
        var offset = 0
        while offset < data.count {
            let end = min(offset + chunkSize, data.count)
            let chunk = data.subdata(in: offset..<end)
            sendChunk(chunk		)
            offset += chunkSize
        }
    }
    
    func sendChunk(_ chunk: Data) {
        let buffer = RTCDataBuffer(data: chunk, isBinary: true)
        
        // scanDataChannel을 통해 (ROS에게만) 데이터 전송
        guard let targetPeer = peerList["ROS"],
              let scanDataChannel = targetPeer.dataChannelList[.scanData] else {
            print(peerList["ROS"])
            print("ROS Client is not exist or scan data channel is not available.")
            return
        }
        
        if targetPeer.dataChannelList[.scanData]!.bufferedAmount > 512_000 {
            print("bufferedAmount too high (\(scanDataChannel.bufferedAmount) bytes)")
        }
        
        scanDataChannel.sendData(buffer)
    }
    
    func reopenDataChannel(with channelID: Int32) {
//        let dataChannelConfig = RTCDataChannelConfiguration()
//        dataChannelConfig.channelId = channelID
//        let dataChannel = peerConnection.dataChannel(forLabel: label, configuration: dataChannelConfig)
//        dataChannel?.delegate = self
//        dataChannelList[label] = dataChannel
    }
}


extension WebRTCClient: RTCPeerConnectionDelegate {
    
    func peerConnection(_ peerConnection: RTCPeerConnection, didChange stateChanged: RTCSignalingState) {
//        debugPrint("peerConnection new signaling state: \(stateChanged.rawValue)")
    }
    
    func peerConnection(_ peerConnection: RTCPeerConnection, didAdd stream: RTCMediaStream) {
//        debugPrint("peerConnection did add stream")
    }
    
    func peerConnection(_ peerConnection: RTCPeerConnection, didRemove stream: RTCMediaStream) {
//        debugPrint("peerConnection did remove stream")
    }
    
    func peerConnectionShouldNegotiate(_ peerConnection: RTCPeerConnection) {
        debugPrint("peerConnection should negotiate")
    }
    
    func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCIceConnectionState) {
//        debugPrint("peerConnection new connection state: \(newState.rawValue)")
//        self.delegate?.webRTCClient(self, didChangeConnectionState: newState)
    }
    
    func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCIceGatheringState) {
//        debugPrint("peerConnection new gathering state: \(newState.rawValue)")
    }
    
    func peerConnection(_ peerConnection: RTCPeerConnection, didGenerate candidate: RTCIceCandidate) {
        guard let userSessionName = peerList.first(where: { $1.peerConnection == peerConnection })?.key else {
            print("Cannot find peer connection object")
            return
        }
//        print("socket.emit: 'newIceCandidate', \(userSessionName), \(String(describing: candidate.sdpMid)), \(candidate.sdpMLineIndex), \(candidate.sdp)")
        
        webSocket.emit("newIceCandidate", userSessionName, candidate.sdpMid!, Int(candidate.sdpMLineIndex), candidate.sdp)
//        self.delegate?.webRTCClient(self, didDiscoverLocalCandidate: candidate)
    }
    
    func peerConnection(_ peerConnection: RTCPeerConnection, didRemove candidates: [RTCIceCandidate]) {
//        debugPrint("peerConnection did remove candidate(s)")
    }
    
    func peerConnection(_ peerConnection: RTCPeerConnection, didOpen dataChannel: RTCDataChannel) {
//        debugPrint("peerConnection did open data channel")
//        self.remoteDataChannel = dataChannel
    }
    
    /// Called any time the IceConnectionState changes following standardized transition.
    func peerConnection(_ peerConnection: RTCPeerConnection, didChangeStandardizedIceConnectionState newState: RTCIceConnectionState) {
//        debugPrint("peerConnection new StandardizedIceConnection state: \(newState.rawValue)")
    }

    /// Called any time the PeerConnectionState changes.
    func peerConnection(_ peerConnection: RTCPeerConnection, didChange newState: RTCPeerConnectionState) {
//        debugPrint("peerConnection new PeerConnection state: \(newState.rawValue)")
    }

    func peerConnection(_ peerConnection: RTCPeerConnection, didStartReceivingOn transceiver: RTCRtpTransceiver) {
//        debugPrint("peerConnection start receiving on a transceiver")
    }

    /// Called when a receiver and its track are created.
    func peerConnection(_ peerConnection: RTCPeerConnection, didAddReceiver rtpReceiver: RTCRtpReceiver, streams mediaStreams: RTCMediaStream) {
//        debugPrint("peerConnection did add receiver to a stream")
    }

    /// Called when the receiver and its track are removed.
    func peerConnection(_ peerConnection: RTCPeerConnection, didRemove rtpReceiver: RTCRtpReceiver) {
//        debugPrint("peerConnection did remove receiver")
    }

    /// Called when the selected ICE candidate pair is changed.
    func peerConnection(_ peerConnection: RTCPeerConnection, didChangeLocalCandidate local: RTCIceCandidate, remoteCandidate remote: RTCIceCandidate, lastReceivedMs lastDataReceivedMs: Int, changeReason reason: String) {
//        debugPrint("peerConnection ICE candidate pair is changed: \(lastDataReceivedMs), \(reason), \(local), \(remote)")
    }
}


extension WebRTCClient: RTCDataChannelDelegate {
    func dataChannelDidChangeState(_ dataChannel: RTCDataChannel) {
        if dataChannel.readyState == .closed {
            print("try to reconnect data channel")
            reopenDataChannel(with: dataChannel.channelId)
        }
    }
    
    func dataChannel(_ dataChannel: RTCDataChannel, didReceiveMessageWith buffer: RTCDataBuffer) {
//        print("buffer.data -> isBinary: \(buffer.isBinary), data: \(buffer.data)")
    }
}


extension RTCPeerConnection {
    func dataChannel(forLabel label: RTCPeer.DataChannelLabel, configuration config: RTCDataChannelConfiguration) -> RTCDataChannel?  {
        return self.dataChannel(forLabel: label.rawValue, configuration: config)
    }
}



class RTCCustomFrameCapturer: RTCVideoCapturer {
    
    let kNanosecondsPerSecond: Float64 = 1000000000
    var nanoseconds: Float64 = 0
    
    override init(delegate: RTCVideoCapturerDelegate) {
        super.init(delegate: delegate)
    }
    
    public func capture(_ sampleBuffer: CMSampleBuffer){
        let _pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer)
        if let pixelBuffer = _pixelBuffer {
            let rtcPixelBuffer = RTCCVPixelBuffer(pixelBuffer: pixelBuffer)
            let timeStampNs = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sampleBuffer)) * kNanosecondsPerSecond
            let rtcVideoFrame = RTCVideoFrame(buffer: rtcPixelBuffer, rotation: ._0, timeStampNs: Int64(timeStampNs))
            self.delegate?.capturer(self, didCapture: rtcVideoFrame)
        }
    }
    
    public func capture(_ pixelBuffer: CVPixelBuffer){
        let rtcPixelBuffer = RTCCVPixelBuffer(pixelBuffer: pixelBuffer)
        let timeStampNs = nanoseconds * kNanosecondsPerSecond
        
        let rtcVideoFrame = RTCVideoFrame(buffer: rtcPixelBuffer, rotation: ._0, timeStampNs: Int64(timeStampNs))
        self.delegate?.capturer(self, didCapture: rtcVideoFrame)
        nanoseconds += 1
    }
}

// MARK: WebRTC screening sharing
extension WebRTCClient {
    func startScreenCapture() {
        let recorder = RPScreenRecorder.shared()

        if !recorder.isAvailable,
           recorder.isRecording {
            print("startCapture error")
            return
        }
        
        recorder.startCapture(handler: { (sampleBuffer, bufferType, error) in
            guard error == nil else {
                print("startCapture handler error")
                return
            }
            
            if self.openedStreamingChannel == .screenShare {
                self.screenCapturer?.capture(sampleBuffer)
            }
            
        }, completionHandler: { (error) in
            guard error == nil else {
                print("startCapture completionHandler error")
                return
            }
        })
    }
    
    func stopScreenCapture() {
        print("stopCapture")
        
        if !RPScreenRecorder.shared().isRecording {
            print("no recorder is running")
            return
        }
        
        RPScreenRecorder.shared().stopCapture(handler: { error in
            guard error == nil else {
                print("stopCapture error")
                return
            }
        })
    }
    
    func videoCapture(pixelBuffer: CVPixelBuffer) {
        videoCapturer?.capture(pixelBuffer)
//        print("Sent frame to Video Capture Track")
    }
}
