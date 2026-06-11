//
//  WebpageViewController.swift
//  WXR Browser
//
//  Created by WRL on 2020/05/01.
//  Copyright © 2020 WRL. All rights reserved.
//

import Foundation
import UIKit
import WebKit
import ARKit
import SceneKit
import SocketIO
import WebRTC
import MetalKit
import INSCameraSDK
import RBSManager
import CocoaAsyncSocket

class WebpageViewController: NavigationViewController, INSCameraRawDataOutputDelegate, ARSCNViewDelegate {
    
    var currentFrame: ARFrame?
    var currentTime: Double?
    var scanDataTimer: DispatchSourceTimer?
    var isScanDataTimerSet: Bool = false
    
    var webURL: URL!
    
    var webView: WKWebView!
    var arscnView: ARSCNView!
    var metalView: MTKView!
    var orientationMask: UIInterfaceOrientationMask?
    
    let WXRARTrackerListenerJS = "document.querySelector('[ar-mode-controls]').components['ar-mode-controls'].ARTracker"
    var isARMode: Bool = false
    
    var isNeedUpdateCameraProjectionMatrix: Bool = true
    var frameNumber = 0
    var targetStorage = TargetStorage()
    var arRunOptions: ARSession.RunOptions!
    var arConfiguration: ARConfiguration!
    var isARSessionRunning: Bool! = false
    var worldBiasMatrix: simd_float4x4?
    
    var samplingPointCount: Int = 500
    var sampledPointDistanceInDepthImage: Float = 1
    var unitSampledPointDistance: Float = 1
    var lidarRangeLimit: Double = 12
    var lidarConfidence: Int = 2
    
    var autoXRCoodinateCreationSwitch: Bool = false
    var createXRCoodinatesOnNextFrame: Bool = false
    
    var device: MTLDevice!
    var commandQueue: MTLCommandQueue!
    var customScope: MTLCaptureScope!
    var library: MTLLibrary!
    var lastStreamingDataSendTime: DispatchTime! = DispatchTime(uptimeNanoseconds: 0)
    var streamingDataSendInterval = 1000_000_000 / 3
    var bytesLengthPerPoint = 15
    var renderer: Renderer!
    
    var imageBuffer: UnsafeMutableRawPointer?
    var depthBuffer: UnsafeMutableRawPointer?
    var imageBufferSize: Int = 0
    var depthBufferSize: Int = 0
    var textureCache: CVMetalTextureCache?
    
    var mediaSession: INSCameraMediaSession?
    
    var physicalScene: SCNScene = SCNScene()
    var meshNodeMap: [UUID: SCNNode] = [:]
    
    enum StreamingState {
        case ready, calculating, dataSending
    }
    var pointCloudStreamingState: StreamingState = .ready
    
    var webRTCClient: WebRTCClient?
    
    // MARK: Anchor detection
    var QRnode: SCNNode?
    var QRcode: ARAnchor?
    var createdQRcoor: Bool = false
    
    // x축을 기준으로 180도 회전
    let rotateX180 = simd_float4x4(
        simd_float4(1, 0, 0, 0),
        simd_float4(0, -1, 0, 0),
        simd_float4(0, 0, -1, 0),
        simd_float4(0, 0, 0, 1)
    )
    
    // x축 기준으로 시계방향 90도 회전
    let rotateX90cw = simd_float4x4(
        simd_float4(1, 0, 0, 0),
        simd_float4(0, 0, 1, 0),
        simd_float4(0, -1, 0, 0),
        simd_float4(0, 0, 0, 1)
    )
    
    // x축 기준으로 반시계방향 90도 회전
    let rotateX90ccw = simd_float4x4(
        simd_float4(1, 0, 0, 0),
        simd_float4(0, 0, -1, 0),
        simd_float4(0, 1, 0, 0),
        simd_float4(0, 0, 0, 1)
    )
    
    // MARK: Socket (RBSManager + CocoaAsyncSocket)
    weak var ROSManager: RBSManager?
    weak var posePublisher: RBSPublisher?
    var socket: GCDAsyncUdpSocket!
    
    var rosSocketHost: String!
    var rosState: Bool?
    var iPadSocketHost: String!
    var iPadState: Bool?
    
    var iPadIP: String!
    var iPadPort: UInt16!
    var iPhonePort: UInt16!
    
    // for HEIC Compression
    let context = CIContext(options: [.useSoftwareRenderer: false])
    
    // to record screen and save as file
    var videoRecorder: VideoRecorder?
    var videoEncoder: VideoFrameEncoder?
    var recordingStartTime: Double?
    var record = true
    
    var lastFrameTimestamp: Double?
    
    /// - TODO: handle 401 reponse case.
//    var session: URLSession {
//        get {
//            let configuration = URLSessionConfiguration.default
//            configuration.waitsForConnectivity = true
//            // WKWebsiteDataStore.default() is identical to webView.configuration.websiteDataStore
//            WKWebsiteDataStore.default().httpCookieStore.getAllCookies { (cookies) in
//                guard let index = cookies.firstIndex(where: { $0.name == "connect.sid" }) else { return }
//                configuration.httpCookieStorage?.setCookie(cookies[index])
//            }
//            
//            return URLSession(configuration: configuration)
//        }
//    }
    func makeSessionWithConnectSidOnly() async -> URLSession {
        let cfg = URLSessionConfiguration.default
        cfg.httpCookieStorage = HTTPCookieStorage.shared

        await withCheckedContinuation { cont in
            WKWebsiteDataStore.default().httpCookieStore.getAllCookies { cookies in
                if let sid = cookies.first(where: { $0.name == "connect.sid" }) {
                    HTTPCookieStorage.shared.setCookie(sid)  // ★ 한 개만 복사
                }
                cont.resume()
            }
        }
        return URLSession(configuration: cfg)
    }
    
    enum WXRARSession {
        case half, full
    }

    var wxrARSession: WXRARSession = .half
    
    enum CalibrationState {
        case none, processingCalibration, clibrationDone
    }
    
    var worldCalibrationState: CalibrationState = .none
    
    var isPointsSending = false
    
    enum URLSessionDataError: Error {
        case invalidHttpResponse
        case reponse401
        case reponse404
    }
    
    override var menuItems: [UIAction] {
        get {
            return [
                UIAction(title: "Add bookmarks", image: UIImage(systemName: "bookmark"), handler: { _ in
                    print("WebpageViewController")
                    guard let url = self.webView.url else { return; }
                    
                    var bookmarks = UserDefaults.standard.array(forKey: "bookmarks") ?? [String]()
                    if bookmarks.contains(where: { bm in bm as! String == url.absoluteString }) { return; }
                    
                    bookmarks.append(url.absoluteString)
                    
                    UserDefaults.standard.set(bookmarks, forKey: "bookmarks")
                }),
                UIAction(title: "Settings", image: UIImage(systemName: "gear"), handler: { _ in }),
            ]
        }
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        // Do any additional setup after loading the view.
        setupContentView()
        setupSocket()
        
        // initialize insta360 sdk handler
        initializeINSHandler()
//        setupPreview()
    }
    
    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        
        if navigationController!.isToolbarHidden == true {
            // prevent calculating height of home indicator
            webView.scrollView.contentInsetAdjustmentBehavior = .never
        } else {
            webView.scrollView.contentInsetAdjustmentBehavior = .automatic
        }
    }
    
    // Overrides NavigationViewController.setupNavigationBar
    override func setupNavigationBar() {
        navigationController!.interactivePopGestureRecognizer?.isEnabled = false
        navigationController!.hidesBarsOnSwipe = true
        navigationController!.delegate = self
        
        // Hides back button
        navigationItem.hidesBackButton = true
        
        
        // Setup right side
        setupSearchBar()
    }
    
    func setupContentView() {
        
        // Prepare GPU Device for point cloud calculation.
        guard let device = MTLCreateSystemDefaultDevice(),
              let commandQueue = device.makeCommandQueue(),
              let library = device.makeDefaultLibrary() else {
            print("Metal is not supported on this device")
            return
        }
        self.device = device
        self.commandQueue = commandQueue
        self.library = library
        
        let sharedCapturer = MTLCaptureManager.shared()
        self.customScope = sharedCapturer.makeCaptureScope(commandQueue: commandQueue)
        // Add a label if you want to capture it from XCode's debug bar
        customScope.label = "Pls debug me"
        // If you want to set this scope as the default debug scope, assign it to MTLCaptureManager's defaultCaptureScope
//        sharedCapturer.defaultCaptureScope = customScope
        
        var textureCache: CVMetalTextureCache?
        let textureCacheCreationStatus = CVMetalTextureCacheCreate(kCFAllocatorDefault, nil, device, nil, &textureCache)
        guard textureCacheCreationStatus == kCVReturnSuccess, let createdTextureCache = textureCache else {
            fatalError("Failed to create Metal Texture Cache")
        }
        self.textureCache = createdTextureCache
        
        
        
        // ARSceneKit View
        arscnView = ARSCNView(frame: .zero)
        arscnView.translatesAutoresizingMaskIntoConstraints = false
        arscnView.session.delegate = self
        arscnView.showsStatistics = false
        arscnView.scene = SCNScene()
        arscnView.scene.rootNode.isHidden = false
        
        // for QRCode Detection in ARSCNView
        arscnView.delegate = self
        
        view.addSubview(arscnView)
        
        
        // WKWebKit View
        let config = WKWebViewConfiguration()
        config.applicationNameForUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 13_0 like Mac OS X) AppleWebKit/602.1.38 (KHTML, like Gecko) Version/66.6 Mobile/14A5297c Safari/602.1"
        config.userContentController = MakeUuserContentController()
        webView = WKWebView(frame: .zero, configuration: config)
        webView.translatesAutoresizingMaskIntoConstraints = false
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.backgroundColor = .clear
        
        view.addSubview(webView)
        
        
        // MetalKit View
        metalView = MTKView(frame: .zero)
        metalView.translatesAutoresizingMaskIntoConstraints = false
        metalView.isOpaque = false
        metalView.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        metalView.device = Renderer.device
        metalView.depthStencilPixelFormat = .depth32Float
        metalView.clearDepth = 1.0
        metalView.isHidden = true
        
        renderer = Renderer(metalView: metalView)
        renderer.targetStorage = targetStorage
        metalView.delegate = renderer
//        let cube: MetalNode = MetalNode(name: "cube",
//                                        mdlMesh: renderer.makeCube(),
//                                        transform: simd_float4x4.translation(0, 0, -2))!
//        renderer.scene.children.append(cube)
        
        view.addSubview(metalView)
        
        
        // Set up WKWebView layout
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: view.topAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        
        // Set up ARSCNView layout
        NSLayoutConstraint.activate([
            arscnView.topAnchor.constraint(equalTo: view.topAnchor),
            arscnView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            arscnView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            arscnView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        
        // Set up MTKView layout
        NSLayoutConstraint.activate([
            metalView.topAnchor.constraint(equalTo: view.topAnchor),
            metalView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            metalView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            metalView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        
        
        webviewRequestURL()
    }
    
    // Overrides NavigationViewController.setupNavigationBar
    override func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        guard searchBar.text != nil else { return }
        
        setURL(to: searchBar.text!)
        
        webviewRequestURL()
        
        // Hide keyboard
        searchBar.endEditing(true)
    }
    
    func setURL(to urlString: String) {
        guard let webURL = URL(string: urlString) else { return }
        
        if webURL.scheme == nil {
            var urlComp = URLComponents()
            urlComp.scheme = "http"
            urlComp.host = urlString
            self.webURL = urlComp.url!
        } else {
            self.webURL = webURL
        }
    }
    
    func webviewRequestURL() {
        guard webURL != nil else { return }
        let request = URLRequest(url: webURL, cachePolicy: .reloadIgnoringLocalCacheData)
        webView.load(request)
    }
    
    func setWebViewOpaque(_ isOpaque: Bool) {
        webView.isOpaque = isOpaque
//        metalView.isHidden = isOpaque
    }
    
    @objc override func backwardButtonTapped(_ sender: UIBarButtonItem!) {
        webView.goBack()
    }
    
    @objc override func homeButtonTapped(_ sender: UIBarButtonItem!) {
        navigationController?.popToRootViewController(animated: true)
    }
    
    @objc override func forwardButtonTapped(_ sender: UIBarButtonItem!) {
        webView.goForward()
    }
    
    func toggleTorch(on: Bool) {
        guard let device = AVCaptureDevice.default(for: AVMediaType.video)
        else {return}

        if device.hasTorch {
            do {
                try device.lockForConfiguration()

                if on == true {
                    device.torchMode = .on // set on
                } else {
                    device.torchMode = .off // set off
                }

                device.unlockForConfiguration()
            } catch {
                print("Torch could not be used")
            }
        } else {
            print("Torch is not available")
        }
    }
}

extension WebpageViewController: UINavigationControllerDelegate {
    func navigationControllerSupportedInterfaceOrientations(_ navigationController: UINavigationController) -> UIInterfaceOrientationMask {
        return orientationMask ?? .all
    }
    
    func LockToLandscapeRight() {
        orientationMask = .landscapeRight
        UIDevice.current.setValue(UIInterfaceOrientation.landscapeRight.rawValue, forKey: "orientation")
        UIViewController.attemptRotationToDeviceOrientation()
    }
    
    func releaseDeviceOrientationLock() {
        orientationMask = .all
        UIViewController.attemptRotationToDeviceOrientation()
    }
}


extension WebpageViewController: INSCameraAVOutputDelegate {
    
    func initializeINSHandler() {
        
        mediaSession = INSCameraMediaSession()
        
        let notification = [NSNotification.Name.INSCameraBatteryStatus,
                            NSNotification.Name.INSCameraBatteryLow,
                            NSNotification.Name.INSCameraWillShutDown,
                            NSNotification.Name.INSCameraCaptureStopped,
                            NSNotification.Name.INSCameraTakePictureStateUpdate,
                            NSNotification.Name.INSCameraDidConnect,
                            NSNotification.Name.INSCameraDidDisconnect]
        
        for name in notification {
            NotificationCenter.default.addObserver(self, selector: #selector(handleNotification), name: name, object: nil)
        }
        
        INSCameraManager.usb().addObserver(self, forKeyPath: "cameraState", options: .new, context: nil)
        
        pluggingIntoINSOutput()
        
        if INSCameraManager.usb().cameraState == .connected {
            configMediaSession()
            runMediaSession()
        }
    }
    
    @objc func handleNotification(notification: Notification) {
        print(notification.name)
        
        if notification.name == NSNotification.Name.INSCameraDidConnect {
            configMediaSession()
            runMediaSession()
        }
    }
    
    func configMediaSession() {
        let cameraName = INSCameraManager.usb().currentCamera?.name
        if cameraName == kInsta360CameraNameNano {
            mediaSession?.expectedAudioSampleRate = INSAudioSampleRate.rate48000Hz
            mediaSession?.expectedVideoResolution = INSVideoResolution(width: 2560, height: 1280, fps: 30)
        } else {
            mediaSession?.expectedAudioSampleRate = INSAudioSampleRate.rate48000Hz
            mediaSession?.expectedVideoResolution = INSVideoResolution(width: 3840, height: 1920, fps: 30)
        }
        mediaSession?.gyroPlayMode = .normal          // Normal anti-shaking, keep view still
    }
    
    override func observeValue(forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey : Any]?, context: UnsafeMutableRawPointer?) {
        print("cameraState", keyPath as Any)
        
        guard let manager = object as? INSCameraManager else {
            print("manager is not type of INSCameraManager")
            super.observeValue(forKeyPath: keyPath, of: object, change: change, context: context)
            return
        }
        
        if manager == INSCameraManager.usb(),
           keyPath == "cameraState",
           let change = change?[.newKey] as? UInt {
            
            let state = INSCameraState(rawValue: change)
            
            switch state {
            case .found:
                print("cameraState: Found")
            case .connected:
                print("cameraState: Connected")
            case .connectFailed:
                print("cameraState: Connect Failed")
            default:
                print("cameraState: Not Connect")
            }
        }
    }
    
    func runMediaSession() {
        guard INSCameraManager.usb().cameraState == .connected,
        let mediaSession = mediaSession else {
            return
        }
        
        if mediaSession.running == true {
            mediaSession.commitChanges { error in
                guard error == nil else {
                    print("commitChanges media session with error: \(error)")
                    return
                }
            }
        } else {
            mediaSession.startRunning { error in
                guard error == nil else {
                    print("startRunning media session with error: \(error)")
                    return
                }
                
                self.set360SphereRotationY()
            }
        }
    }
    
    func stopMediaSession() {
        guard INSCameraManager.usb().cameraState == .connected,
        let mediaSession = mediaSession,
        mediaSession.running == true else {
            return
        }
        
        mediaSession.stopRunning { error in
            guard error == nil else {
                print("stopRunning media session with error: \(error)")
                return
            }
        }
    }
    
    func pluggingIntoINSOutput() {
        let resolution = INSVideoResolution(width: 3840, height: 1920, fps: 30)
        let flatpanoOutout = INSCameraFlatPanoOutput(outputWidth: resolution.width, outputHeight: resolution.height, enableAudio: false)
        flatpanoOutout.setDelegate(self, onDispatchQueue: nil)
        flatpanoOutout.enableGyroStabilization = true
        flatpanoOutout.gyroTimestampAjust = 40
        
        self.mediaSession!.plug(flatpanoOutout)
    }
    
    func avOutput(_ avOutput: INSCameraAVOutput, didOutputVideoFrame videoFrame: INSCameraVideoFrame) {
        if webRTCClient?.openedStreamingChannel == .spherical {
            webRTCClient!.sphericalCapturer?.capture(videoFrame.pixelBuffer)
        }
        
        webRTCClient?.openedStreamingChannel == .screenShare
    }
    
    func resetINSCamera() {
        stopMediaSession()
        runMediaSession()
    }
}
