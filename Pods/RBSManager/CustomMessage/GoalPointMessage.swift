//
//  GoalPointMessage.swift
//  RBSManager
//
//  Created by kist on 2023/07/19.
//
import UIKit
import ObjectMapper

public class GoalPointMessage: RBSMessage {
    public var x: Float32 = 0.0
    public var y: Float32 = 0.0
    public var z: Float32 = 0.0
    public var yaw: Float32 = 0.0
    
    public override func mapping(map: Map) {
        x <- map["x"]
        y <- map["y"]
        z <- map["z"]
        yaw <- map["yaw"]
    }
}
