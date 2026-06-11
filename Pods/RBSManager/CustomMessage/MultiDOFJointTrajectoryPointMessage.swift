//
//  MultiDOFJointTrajectoryPointMessage.swift
//  RBSManager
//
//  Created by KIST on 2024/04/11.
//

import UIKit
import ObjectMapper

public class MultiDOFJointTrajectoryPointMessage: RBSMessage {

    public var transforms: [TransformMessage]?
    public var velocities: [TwistMessage]?
    public var accelerations: [TwistMessage]?
//    public var time_from_start:

    public override init() {
        super.init()
        transforms = [TransformMessage]()
        velocities = [TwistMessage]()
        accelerations = [TwistMessage]()
        
    }

    public required init?(map: Map) {
        super.init(map: map)
    }

    override public func mapping(map: Map) {
        transforms <- map["transforms"]
        velocities <- map["velocities"]
        accelerations <- map["accelerations"]
//        time_from_start <- map["time_from_start"]
    }
}
