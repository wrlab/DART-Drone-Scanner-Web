//
//  RTCPeer.swift
//  WXR Browser
//
//  Created by WRL on 2021/02/08.
//  Copyright © 2021 WRL. All rights reserved.
//

import Foundation
import WebRTC

struct RTCPeer {
//    var videoCapturer: RTCVideoCapturer?
//    var localVideoTrack: RTCVideoTrack?
//    var remoteVideoTrack: RTCVideoTrack?
    
    let sessionName: String
    let mediaConstriants: RTCMediaConstraints
    let peerConnection: RTCPeerConnection
    let rtcClient: WebRTCClient
    var dataChannelList = [DataChannelLabel: RTCDataChannel]()
    
    enum DataChannelLabel: String, CaseIterable {
        case envPoints = "envPoints"
        case envPointSet = "envPointSet"
        case envGeometry = "envGeometry"
        case strings = "strings"
        case scanData = "scanData"
        case dronePose = "dronePose"
    }
}
