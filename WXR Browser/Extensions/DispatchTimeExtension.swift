//
//  DispatchTimeExtension.swift
//  WXR Browser
//
//  Created by WRL on 2021/02/21.
//  Copyright © 2021 WRL. All rights reserved.
//

import Foundation

extension DispatchTime {
    static func - (lhs: DispatchTime, rhs: DispatchTime) -> UInt64 {
        return lhs.uptimeNanoseconds - rhs.uptimeNanoseconds
    }
}
