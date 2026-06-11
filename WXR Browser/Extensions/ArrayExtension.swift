//
//  ArrayExtension.swift
//  WXR Browser
//
//  Created by WRL on 2021/03/02.
//  Copyright © 2021 WRL. All rights reserved.
//

import Foundation

extension Array {
    mutating func asData() -> Data {
        let count = self.count
        return self.withUnsafeMutableBufferPointer { pointer in
            Data(bytesNoCopy: pointer.baseAddress!, count: MemoryLayout<Element>.stride * count, deallocator: .none)
        }
    }
}
