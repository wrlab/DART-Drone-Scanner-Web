//
//  Target.swift
//  WXR Browser
//
//  Created by WRL on 2020/12/28.
//  Copyright © 2020 WRL. All rights reserved.
//

import ARKit

class TargetStorage: NSCopying {
    var targets: [String: Target]
    
    init() {
        targets = [:]
    }
    
    func addTarget(_ target: Target) {
        targets[target.url] = target
    }
    
    func removeTarget(forKey url: String) -> Target? {
        targets.removeValue(forKey: url)
    }
    
    func getTarget(forKey url: String) -> Target? {
        targets[url]
    }
    
    func getTargets() -> [Target] {
        targets.map { $1 }
    }
    
    func reset() {
        targets.removeAll()
    }
    
    func copy(with zone: NSZone? = nil) -> Any {
        let copy = TargetStorage()
        targets.forEach { (key, value) in
            copy.targets[key] = (value.copy() as! Target)
        }
        return copy
    }
}

class Target: NSCopying {
    let url: String
    var isHidden: Bool = false
    var isBase: Bool?
    var feature: Any?
    var bindedObjects: [MetalNode] = []
    var transform: simd_float4x4 = simd_float4x4.identity()
    var isReadyToTrack: Bool {
        get { return (isBase != nil && feature != nil) ? true : false }
    }
    
    init(targetURL: String, bindedObjects objects: [MetalNode] = []) {
        self.url = targetURL
        self.isBase = nil
        self.feature = nil
        self.bindedObjects += objects
    }
    
    init(targetURL: String, isBase: Bool, feature: Any) {
        self.url = targetURL
        self.isBase = isBase
        self.feature = feature
    }
    
    func copy(with zone: NSZone? = nil) -> Any {
        let copy = Target(targetURL: url)
        copy.isHidden = isHidden
        copy.isBase = isBase
        copy.feature = feature
        copy.bindedObjects = bindedObjects.map { $0.copy() as! MetalNode }
        copy.transform = transform
        return copy
    }
}
