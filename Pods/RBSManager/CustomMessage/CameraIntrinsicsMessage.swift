//
//  CameraIntrinsicsMessage.swift
//  RBSManager
//
//  Created by KIST on 2024/09/30.
//

import Foundation
import UIKit
import ObjectMapper

public class CameraIntrinsicsMessage: RBSMessage {
    public var fx: Float32 = 2.0
    public var fy: Float32 = 2.0
    public var cx: Float32 = 2.0
    public var cy: Float32 = 2.0
    
    public override func mapping(map: Map) {
        fx <- map["fx"]
        fy <- map["fy"]
        cx <- map["cx"]
        cy <- map["cy"]
    }
}
