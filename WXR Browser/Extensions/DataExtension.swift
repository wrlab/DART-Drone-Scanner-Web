//
//  DataExtension.swift
//  WXR Browser
//
//  Created by WRL on 2020/05/04.
//  Copyright © 2020 WRL. All rights reserved.
//

import Foundation

extension Data {
    func toFloat() -> Float {
        return Float(bitPattern: UInt32(bigEndian: self.withUnsafeBytes { (rawPointer) in rawPointer.baseAddress!.load(as: UInt32.self) }))
    }
}

