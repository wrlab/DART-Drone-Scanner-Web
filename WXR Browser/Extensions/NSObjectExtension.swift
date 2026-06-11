//
//  NSObjectExtension.swift
//  WXR Browser
//
//  Created by WRL on 2021/02/08.
//  Copyright © 2021 WRL. All rights reserved.
//

import Foundation

extension NSObject {
    class func getMethodList(conformsTo proto: Protocol) -> [String] {

        // Step 1: check if the target class conforms to the given protocol.
        if !self.conforms(to: proto) {
            return []
        }


        // Step 2: get description list of required and intance method of the given protocol.
        var protoMethodDescCount: UInt32 = 0
        guard let protoMethodDescList = protocol_copyMethodDescriptionList(proto, true, true, &protoMethodDescCount) else {
            return []
        }
        
        
        // Step 3: get method names as mangled.
        var methodNameList = [String]()
        for method in UnsafeBufferPointer(start: protoMethodDescList, count: Int(protoMethodDescCount)) {
            guard let _ = method.name else {
                continue
            }
            
            let methodNamePtr = sel_getName(method.name!)
            let methodName = String(cString: methodNamePtr)
            methodNameList.append(methodName)
        }
        
        
        // Step 4: refine method name to be pure.
        methodNameList = methodNameList.compactMap { $0.split(separator: ":").first?.components(separatedBy: "With").first }

        // Free allocated memeries
        free(protoMethodDescList)

        return methodNameList
    }
}
