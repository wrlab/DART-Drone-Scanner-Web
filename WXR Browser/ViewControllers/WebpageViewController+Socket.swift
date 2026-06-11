//
//  File.swift
//  WXR Browser
//
//  Created by KIST on 2024/09/20.
//  Copyright © 2024 WRL. All rights reserved.
//

import Foundation
import RBSManager
import CocoaAsyncSocket

extension WebpageViewController: RBSManagerDelegate, GCDAsyncUdpSocketDelegate {
    
    func setupSocket() {
        ROSManager = RBSManager.sharedManager()
        ROSManager?.delegate = self
        iPhonePort = 9000
        rosState = false
        
        socket = GCDAsyncUdpSocket(delegate: self, delegateQueue: .main)
        iPadState = false
        // Load IP Address
        loadSettings()
        
        posePublisher = ROSManager?.addPublisher(topic: "/ios/pose", messageType: "drone_test/pose", messageClass: DronePoseMessage.self)
    }
    
    func onHostPopup() {
        // change the host used by the websocket
        let alertController = UIAlertController(title: "Enter socket host", message: "IP or name of ROS master\nWRL : 192.168.1.59:9090", preferredStyle: UIAlertController.Style.alert)
        
        alertController.addTextField { (textField : UITextField) -> Void in
            textField.placeholder = "ROS Host"
            textField.text = self.rosSocketHost
        }
        
        alertController.addTextField { (textField : UITextField) -> Void in
            textField.placeholder = "iPad Host"
            textField.text = self.iPadSocketHost
        }
        
        let cancelAction = UIAlertAction(title: "Cancel", style: UIAlertAction.Style.cancel) { (result : UIAlertAction) -> Void in
        }
        let okAction = UIAlertAction(title: "OK", style: UIAlertAction.Style.default) { (result : UIAlertAction) -> Void in
            
            if let rosField = alertController.textFields?[0].text,
               let iPadField = alertController.textFields?[1].text,
               rosField.components(separatedBy: ":").count == 2,
               iPadField.components(separatedBy: ":").count == 2 {
                
                self.rosSocketHost = rosField
                self.iPadSocketHost = iPadField
                
                let iPadComponents = self.iPadSocketHost.components(separatedBy: ":")
                self.iPadIP = iPadComponents[0]
                self.iPadPort = UInt16(iPadComponents[1])
                
                self.ROSManager?.connect(address: self.rosSocketHost)
                self.connectToiPad(self.iPadIP, self.iPadPort)
                
                self.saveSettings()
            } else {
                // 조건이 맞지 않으면 팝업 다시 표시
                self.onHostPopup()
            }
        }
        alertController.addAction(cancelAction)
        alertController.addAction(okAction)
        self.present(alertController, animated: true, completion: nil)
    }
    
    func loadSettings() {
        let defaults = UserDefaults.standard
        
        rosSocketHost = defaults.string(forKey: "ros_socket_host")
        iPadSocketHost = defaults.string(forKey: "ipad_socket_host")
    }
    
    func saveSettings() {
        let defaults = UserDefaults.standard
        
        defaults.set(rosSocketHost, forKey: "ros_socket_host")
        defaults.set(iPadSocketHost, forKey: "ipad_socket_host")
    }
    
    func sendPoseToROS(x: Float, y: Float, z: Float, quater_x: Float, quater_y: Float, quater_z: Float, quater_w: Float, stamp: Float64) {
            
        if ROSManager?.connected == false { return }
        
        let message = DronePoseMessage()
        
        let header = HeaderMessage()
        header.stamp?.sec = stamp
        header.stamp?.nsec = stamp.truncatingRemainder(dividingBy: 1) * 1e9
        header.frame_Id = "camera"
        
        message.header = header
        message.x = x
        message.y = y
        message.z = z
        message.quater_x = quater_x
        message.quater_y = quater_y
        message.quater_z = quater_z
        message.quater_w = quater_w
            
        // send the message with the publisher
        self.posePublisher?.publish(message)
    }
    
    func manager(_ manager: RBSManager, didDisconnect error: Error?) {
        if let error = error {
            print("Disconnected from RBSManager with error: \(error.localizedDescription)")
        } else {
            print("Disconnected from RBSManager.")
        }
        
        rosState = false
    }
    
    func managerDidConnect(_ manager: RBSManager) {
        print("RBSManager is successfully connected.")
        
        rosState = true
    }
    
    func manager(_ manager: RBSManager, threwError error: Error) {
        print("An error occurred in RBSManager: \(error.localizedDescription)")
    }
    
    
    // MARK: CocoaAsyncSocket
    func connectToiPad(_ ip: String, _ port: UInt16) {
        
        socket.close()
        
        if socket.isConnected() != true {
            
            do {
                // bind는 데이터 수신을 위해 반드시 필요한 작업임
                // connect는 데이터 송신을 위해 반드시 필요한 작업이 아님
                // UDP는 비연결 통신 -> Connect는 연결을 수립하는 것이 아니라 iP, Port를 미리 기억하는 것임 -> 데이터를 받는 기기가 iPad 하나기 때문에 iPad의 iP와 Port를 미리 지정하여 메세지 송신을 더욱 간편하게 할 수 있음
                print("iPad UDP 연결")
                print(iPadIP, iPadPort)
                try socket.bind(toPort: iPhonePort)
                try socket.connect(toHost: iPadIP, onPort: iPadPort)
                try socket.beginReceiving()
            } catch let error {
                print("iPad UDP 연결 설정 실패:", error.localizedDescription)
            }
            
        }
    }
    
    func sendPoseToiPad(x: Float, y: Float, z: Float, yaw: Float) {
        if iPadState == false { return }
        
        var data = Data()
        
        withUnsafeBytes(of: x) { floatBytes in
            data.append(contentsOf: floatBytes)
        }
        
        withUnsafeBytes(of: y) { floatBytes in
            data.append(contentsOf: floatBytes)
        }
        
        withUnsafeBytes(of: z) { floatBytes in
            data.append(contentsOf: floatBytes)
        }
        
        withUnsafeBytes(of: yaw) { floatBytes in
            data.append(contentsOf: floatBytes)
        }
        
        self.socket.send(data, withTimeout: -1, tag: 0)
    }
    
    func sendMessageToiPad(_ message: String) {
        if let data = message.data(using: .utf8) {
            self.socket.send(data, withTimeout: -1, tag: 0)
        } else {
            print("Failed to convert message to data.")
        }
    }

    func udpSocket(_ sock: GCDAsyncUdpSocket, didReceive data: Data, fromAddress address: Data, withFilterContext filterContext: Any?) {
        if let message = String(data: data, encoding: .utf8) {
        
            if message == "onEnterAR" {
//                onEnterAR()
            } else if message == "positionButtonPressed" {
                clickButtonRemotly("pose")
                print("pose button is clicked")
            } else if message == "pointButtonPressed" {
                clickButtonRemotly("scan")
            } else if message == "Ready to receive pose" {
                print(message)
                iPadState = true
            } else {
                print("Received data is not of expected command")
            }
        } else {
            print("Received data is not of expected format")
        }
    }
    
    func udpSocket(_ sock: GCDAsyncUdpSocket, didNotSendDataWithTag tag: Int, dueToError error: Error?) {
        logError("Failed to send data to iPad. Error: \(error?.localizedDescription ?? "Unknown error")")
    }

    // 로그를 남기는 함수 추가
    func logError(_ message: String) {
        // 로그 파일 경로 설정
        let file = "errorLog.txt"
        if let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            let fileURL = dir.appendingPathComponent(file)
            
            // 파일에 로그 메시지 추가
            do {
                let existingLog = try? String(contentsOf: fileURL, encoding: .utf8)
                let newLog = (existingLog ?? "") + "\n" + message
                try newLog.write(to: fileURL, atomically: true, encoding: .utf8)
            } catch {
                print("Failed to write log: \(error)")
            }
        }
    }
}



