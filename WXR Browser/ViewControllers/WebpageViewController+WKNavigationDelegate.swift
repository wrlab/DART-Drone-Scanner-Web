//
//  WebpageViewController+WKNavigationDelegate.swift
//  WXR Browser
//
//  Created by WRL on 2020/05/04.
//  Copyright © 2020 WRL. All rights reserved.
//

import WebKit

extension WebpageViewController: WKNavigationDelegate {
    
    // Called when web content begins to load in a web view.
    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        setToolbarItemStatus(backButtonIsEnabled: webView.canGoBack, homeButtonIsEnabled: true, forwardButtonIsEnabled: webView.canGoForward)
        setSearchBarText(webView.url?.absoluteString)
        
        onExitAR()
    }
    
    // When a redirection is requested
    func webView(_ webView: WKWebView, didReceiveServerRedirectForProvisionalNavigation navigation: WKNavigation!) {
        setSearchBarText(webView.url?.absoluteString)
    }
    
    // When the web view begins to receive web content.
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        setToolbarItemStatus(backButtonIsEnabled: webView.canGoBack, homeButtonIsEnabled: true, forwardButtonIsEnabled: webView.canGoForward)
    }

    // When webview try to load url is failed
    // Error code list is found here:
    // https://developer.apple.com/documentation/foundation/1508628-url_loading_system_error_codes/nsurlerrorbadurl
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        
        guard let errorCode = (error as? URLError)?.errorCode else {
            // if there's no URLError to act on, exit
            print("No errorCode in provisional navigation failure handler.")
            return
        }
        
        switch errorCode {
        
        // code: -1001
        case NSURLErrorTimedOut:
            let alert = UIAlertController(title: "The request timed out", message: "Please retry again later", preferredStyle: .alert)

            alert.addAction(UIAlertAction(title: "OK", style: .cancel, handler: nil))

            self.present(alert, animated: true)
            break
            
        // code: -1003
        case NSURLErrorCannotFindHost:
            var url = URLComponents()
            url.scheme = "http"
            url.host = "www.google.com"
            url.path = "/search"
            url.queryItems = [
                URLQueryItem(name: "q", value: self.webURL.host)
            ]
            self.webURL = url.url!

            webviewRequestURL()
            
        default:
            break
        }
        
        return
    }
    
    // Called when response is recieved.
    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {

        // Check http status code.
        guard let statusCode = (navigationResponse.response as? HTTPURLResponse)?.statusCode else {
            // if there's no http status code to act on, exit and allow navigation
            decisionHandler(.allow)
            return
        }

        if statusCode >= 400 {
            // error has occurred
        }

        decisionHandler(.allow)
    }
    
    // Set search bar text as given string
    func setSearchBarText(_ text: String?) {
        let searchBar = searchBarButton.customView as! UISearchBar
        searchBar.text = text
    }
}
