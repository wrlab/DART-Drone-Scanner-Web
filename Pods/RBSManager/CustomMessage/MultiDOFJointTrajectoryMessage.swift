//
//  MultiDOFJointTrajectoryMessage.swift
//  RBSManager
//
//  Created by KIST on 2024/04/11.
//

import UIKit
import ObjectMapper

public class MultiDOFJointTrajectoryMessage: RBSMessage {

    public var header: HeaderMessage?
    public var joint_names: [String]?
    public var points: [MultiDOFJointTrajectoryPointMessage]?

    public override init() {
        super.init()
        header = HeaderMessage()
        points = [MultiDOFJointTrajectoryPointMessage]()
    }

    public required init?(map: Map) {
        super.init(map: map)
    }

    override public func mapping(map: Map) {
        header <- map["header"]
        joint_names <- map["joint_names"]
        points <- map["points"]
    }
}
