//
//  WebViewController.swift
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


class WebpageViewController: MainViewController, WKUIDelegate, WKNavigationDelegate {
    
    public var urlComponents: URLComponents!
    private var webView: WKWebView!
    
    var arscnView: ARSCNView!
    var spaceShipNode: SCNNode!

    
    override func loadView() {
        self.view = UIView()
    }
    
    override func viewDidLoad() {
        let webConfiguration = WKWebViewConfiguration()
        webView = WKWebView(frame: UIScreen.main.bounds, configuration: webConfiguration)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.isOpaque = false
        webView.backgroundColor = .clear
        
        arscnView = ARSCNView(frame: UIScreen.main.bounds)
        
        self.view.addSubview(arscnView)
        self.view.addSubview(webView)
        
        super.viewDidLoad()
        
        navigationController?.interactivePopGestureRecognizer?.isEnabled = false
        navigationController?.hidesBarsOnSwipe = true
        
        
        // ARKit
        // Set the view's delegate
        arscnView.delegate = self
        arscnView.session.delegate = self
        
        // Show statistics such as fps and timing information
        arscnView.showsStatistics = true
        
        // Create a new scene
        arscnView.scene = SCNScene()

    }
    
    override func setupNavigationBar() {
        // Hides back button
        navigationItem.hidesBackButton = true
        
        // Setup right side
        let menuButton = UIBarButtonItem(image: UIImage(systemName: "line.horizontal.3"), style: .plain, target: nil, action: nil)
        
        let searchBar = UISearchBar(frame: CGRect(x: 0, y: 0, width: 200, height: 20))
        searchBar.placeholder = "Search"
        searchBar.delegate = self
        
        let searchBarButton = UIBarButtonItem(customView: searchBar)

        navigationItem.rightBarButtonItems = [menuButton, searchBarButton]
    }
    
    override func setupMainView() {
        let request = URLRequest(url: self.urlComponents.url!, cachePolicy: .reloadIgnoringLocalCacheData)
        webView.load(request)
    }
    
    override func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        
        var urlComponents = URLComponents()
        urlComponents.scheme = "http"
        urlComponents.host = searchBar.text!
        self.urlComponents = urlComponents
        
        setupMainView()
    }
    
    @objc override func toolbarButtonTapped(_ sender:UIBarButtonItem!) {
        switch sender.tag {
        case ToolbarButton.back.rawValue:
            webView.goBack()
        case ToolbarButton.home.rawValue:
            navigationController?.popToRootViewController(animated: true)
        case ToolbarButton.forward.rawValue:
            webView.goForward()
        default:
            break
        }
    }
    
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let noServerDescription = "A server with the specified hostname could not be found."
        
        if error.localizedDescription == noServerDescription {

            var urlComponents = URLComponents()
            urlComponents.scheme = "http"
            urlComponents.host = "www.google.com"
            urlComponents.path = "/search"
            urlComponents.queryItems = [
                URLQueryItem(name: "q", value: self.urlComponents.host)
            ]
            self.urlComponents = urlComponents
            
            setupMainView()
        }
    }
    
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        setToolbarItemStatus(backButtonIsEnabled: webView.canGoBack, homeButtonIsEnabled: true, forwardButtonIsEnabled: webView.canGoForward)
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        
        // Load set of anchor images
        guard let referenceImages = ARReferenceImage.referenceImages(inGroupNamed: "AR Resources", bundle: nil) else { return }
        
        // Create a session configuration
        let configuration = ARWorldTrackingConfiguration()
        configuration.detectionImages = referenceImages
        configuration.maximumNumberOfTrackedImages = 2
        
        // ???
        let options: ARSession.RunOptions = [.resetTracking, .removeExistingAnchors]
        
        // Run the view's session
        arscnView.session.run(configuration, options: options)
    }
    
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        
        // Pause the view's session
        arscnView.session.pause()
    }
}


//
//  ViewController+ARKit.swift
//  WXR Browser
//
//  Created by WRL on 2020/02/19.
//  Copyright © 2020 WRL. All rights reserved.
//



extension WebpageViewController: ARSCNViewDelegate, ARSessionDelegate {

    // MARK: - ARSCNViewDelegate
    // Override to create and configure nodes for anchors added to the view's session.
    //    func renderer(_ renderer: SCNSceneRenderer, nodeFor anchor: ARAnchor) -> SCNNode? {
    //        var node = SCNNode()
    //
    //        var transform: simd_float4x4 = simd_float4x4()
    //        if let imageAnchor = anchor as? ARImageAnchor {
    //            transform = imageAnchor.transform
    //            DispatchQueue.main.async {
    //                self.debugLog1.text = "\(imageAnchor.name ?? "invalid") : \(transform.columns.3)"
    //                self.debugLog1.text = "\(self.waterShipNode.scale)"
    //            }
    //
    //            switch imageAnchor.name {
    //                case "asundayon":
    //                node = self.spaceShipNode
    //                case "tulipfields":
    //                node = self.waterShipNode
    //                node.scale = SCNVector3(x:0.01, y:0.01, z:0.01)
    //                default:
    //                node = SCNNode()
    //            }
    //        }
    //
    //        return node
    //    }
    
    func renderer(_ renderer: SCNSceneRenderer, didAdd node: SCNNode, for anchor: ARAnchor) {
        // Called when any node has been added to the anchor
        guard let imageAnchor = anchor as? ARImageAnchor else { return }
        
        // Add a node corresponding to anchor to scene root
//        let rootNode = arscnView.scene.rootNode
        switch imageAnchor.name {
        case "asundayon":
//            rootNode.addChildNode(self.spaceShipNode)
            break
        default:
            break
        }
    }
    
    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        
        //            // Iterate anchors collection
        //            for anchor in frame.anchors {
        //
        //                // Get position of anchor in World Coordiantes
        //                let hePosition = SCNVector4(anchor.transform.columns.3)
        //                let position = SCNVector3(hePosition.x, hePosition.y, hePosition.z)
        //
        //                // Set the position of object corresponding to anchor and print it for debugging
        //                switch anchor.name {
        //                    case "asundayon":
        //                        self.spaceShipNode.position = position
        //                        self.debugLog1.text = "asundayon: \(position)"
        //                    case "tulipfields":
        //                        self.waterShipNode.position = position
        //                        self.debugLog2.text = "tulipfields: \(position)"
        //                    default:
        //                    break
        //                }
        //            }
    }
    
    //    func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) {
    //        self.debugLog2.text = "aranchor: \(anchors)"
    //    }
    
    func session(_ session: ARSession, didFailWithError error: Error) {
        // Present an error message to the user
        
    }
    
    func sessionWasInterrupted(_ session: ARSession) {
        // Inform the user that the session has been interrupted, for example, by presenting an overlay
        
    }
    
    func sessionInterruptionEnded(_ session: ARSession) {
        // Reset tracking and/or remove existing anchors if consistent tracking is required
        
    }
            
}
