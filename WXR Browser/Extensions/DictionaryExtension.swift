//
//  DictionaryExtension.swift
//  WXR Browser
//
//  Created by WRL on 2021/03/02.
//  Copyright © 2021 WRL. All rights reserved.
//

import Foundation

enum DictionaryToArray: Error {
//    case maxKeyNotConvertibleToInt(of: String)
    case isInvalidMaxCount(_ dictionaryMax: Int, _ dictionaryCount: Int)
    case hasInvalidElementKey(of: String)
}

extension DictionaryToArray: LocalizedError {
    public var errorDescription: String? {
        switch self {
//        case .maxKeyNotConvertibleToInt(let maxKey):
//            return NSLocalizedString("The maximum value of the keys (\(maxKey)) is not convertible to an integer.", comment: "")
        case .isInvalidMaxCount(let dictionaryMax, let dictionaryCount):
            return NSLocalizedString("It is found that dictionary.count (\(dictionaryCount)) is not equal to the maximum value of the keys (\(dictionaryMax)).", comment: "")
        case .hasInvalidElementKey(let key):
            return NSLocalizedString("Dictionary element key (\(key)) is invalid. It cannot be converted to an integer.", comment: "")
        }
    }
}

extension Dictionary where Key: StringProtocol, Value: SIMDScalar {
    
    /// Generate an array [T] from this dictionary.
    /// T is a type that conforms to SIMScalar protocol (i.e. Double, Float, Int, UInt, etc.).
    /// This method is designed to allow dictionary type of [String:Float] and [String:Int] to call,
    /// where the 'String' is convertible to an integer.
    /// - Parameter default: A default value to initialize the array. If this is omitted, it will be zero.
    /// - Throws: If the dictionary contains unexpected key, generating array will fail and throw error.
    /// - Returns: An array of values sorted by keys in increasing order.
    func toSequentialArray(default: Value = NSNumber(0) as! Value) throws -> [Value] {
        let maxKeyItem = try self.max { first, second in
            guard let f = Int(first.key) else {
                throw DictionaryToArray.hasInvalidElementKey(of: String(first.key))
            }
            guard let s = Int(second.key) else {
                throw DictionaryToArray.hasInvalidElementKey(of: String(second.key))
            }
            return f < s
        }!
        let maxCount = Int(maxKeyItem.key)! + 1
        guard maxCount == self.count else {
            throw DictionaryToArray.isInvalidMaxCount(maxCount, self.count)
        }
        var array = [Value](repeating: `default`, count: maxCount)
        self.forEach { key, value in
            array[Int(key)!] = value
        }
        return array
    }
}
