//
//  WXR_BrowserTests.swift
//  WXR BrowserTests
//
//  Created by WRL on 2021/03/02.
//  Copyright © 2021 WRL. All rights reserved.
//

import XCTest
@testable import WXR_Browser

class WXR_BrowserTests: XCTestCase {
    // System under Test (SUT)
    var sut: WXR_Browser.Renderer!
    var bindedObject: BindedObjectHandle!
    

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.
        super.setUp()
//        sut = WXR_Browser.Renderer()
//        bindedObject = BindedObjectHandle()
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
        sut = nil
        bindedObject = nil
        super.tearDown()
    }
    
    func testCreatingHandleModel() {
        // Test creating handle model from geometry data
        let handleModel = sut.createMDLMesh(vertices: bindedObject.vertex, indices: bindedObject.index)
        let asset = sut.createMDLAsset(from: [handleModel])
        XCTAssertEqual(asset.count, 1, "wrong guestion")
         
        let exportResult = sut.exportAsset(of: asset, asFilename: "handle.obj")
        XCTAssertEqual(exportResult, true, "wrong exporting")
    }
    
    func testCreatingCube() {
        let cube = sut.makeCube()
        let asset = sut.createMDLAsset(from: [cube])
        XCTAssertEqual(asset.count, 1, "wrong guestion")
         
        let exportResult = sut.exportAsset(of: asset, asFilename: "cube.obj")
        XCTAssertEqual(exportResult, true, "wrong exporting")
    }
    
    func testSIMDFloatIdentity() {
        let idt = simd_float4x4.identity()
        XCTAssertEqual(idt[0][0], 1, "unexpected value")
        XCTAssertEqual(idt[0][1], 0, "unexpected value")
        XCTAssertEqual(idt[0][2], 0, "unexpected value")
        XCTAssertEqual(idt[0][3], 0, "unexpected value")
        XCTAssertEqual(idt[1][0], 0, "unexpected value")
        XCTAssertEqual(idt[1][1], 1, "unexpected value")
        XCTAssertEqual(idt[1][2], 0, "unexpected value")
        XCTAssertEqual(idt[1][3], 0, "unexpected value")
        XCTAssertEqual(idt[2][0], 0, "unexpected value")
        XCTAssertEqual(idt[2][1], 0, "unexpected value")
        XCTAssertEqual(idt[2][2], 1, "unexpected value")
        XCTAssertEqual(idt[2][3], 0, "unexpected value")
        XCTAssertEqual(idt[3][0], 0, "unexpected value")
        XCTAssertEqual(idt[3][1], 0, "unexpected value")
        XCTAssertEqual(idt[3][2], 0, "unexpected value")
        XCTAssertEqual(idt[3][3], 1, "unexpected value")
        print(idt)
    }

}
