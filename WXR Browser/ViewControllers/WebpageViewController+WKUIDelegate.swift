//
//  WebpageViewController+WKUIDelegate.swift
//  WXR Browser
//
//  Created by WRL on 2020/06/01.
//  Copyright © 2020 WRL. All rights reserved.
//

import WebKit

extension WebpageViewController: WKUIDelegate {
    
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert);
        alert.addAction( UIAlertAction(title: "OK", style: .default, handler: { _ in
            alert.dismiss(animated: true, completion: nil)
        }) )
        self.present(alert, animated: true, completion: nil)
        completionHandler()
    }
    
}
