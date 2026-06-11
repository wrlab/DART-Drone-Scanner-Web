//
//  TransformMessage.swift
//  RBSManager
//
//  Created by KIST on 2024/04/11.
//

import UIKit
import ObjectMapper

public class TransformMessage: RBSMessage {

    public var translation: Vector3Message?
    public var rotation: QuaternionMessage?

    public override init() {
        super.init()
        translation = Vector3Message()
        rotation = QuaternionMessage()
    }

    public required init?(map: Map) {
        super.init(map: map)
    }

    override public func mapping(map: Map) {
        translation <- map["translation"]
        rotation <- map["rotation"]
    }
}
