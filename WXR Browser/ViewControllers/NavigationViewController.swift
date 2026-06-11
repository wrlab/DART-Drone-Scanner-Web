//
//  NavigationViewController.swift
//  WXR Browser
//
//  Created by WRL on 2020/05/02.
//  Copyright © 2020 WRL. All rights reserved.
//

import UIKit

//
class NavigationViewController: UIViewController {
    
    var searchBarButton: UIBarButtonItem!
    var menuButton: UIBarButtonItem!
    var backwardButton: UIBarButtonItem!
    var homeButton: UIBarButtonItem!
    var forwardButton: UIBarButtonItem!
    var offsetSearchBarLeft: CGFloat! = 100
    
    var menuItems: [UIAction] {
        get { return [] }
    }
    
    lazy var menu: UIMenu = {
        return UIMenu(title: "", options: [], children: menuItems)
    }()

    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge {
        return [.bottom]
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        
        // Set up default nav views and actions
        setupNavigationBar()
        setupToolBar()
        
//        offsetSearchBarLeft = distanceBetween(rightOf: (navigationItem.leftBarButtonItems?.last?.customView?.superview)!, leftOf: (searchBarButton.customView?.superview?.superview)!)
    }

    func setupSearchBar() {
//        menuButton = UIBarButtonItem(image: UIImage(systemName: "line.horizontal.3"), style: .plain, target: self, action: #selector(menuButtonTapped))
        menuButton = UIBarButtonItem(image: UIImage(systemName: "line.horizontal.3"), menu: menu)
        
        let searchBar = UISearchBar(frame: CGRect(x: 0, y: 0, width: 200, height: 20))
        searchBar.placeholder = "Search"
        searchBar.delegate = self
        
        searchBarButton = UIBarButtonItem(customView: searchBar)
        
        navigationItem.rightBarButtonItems = [menuButton, searchBarButton]
    }
    
    func distanceBetween(rightOf view1: UIView, leftOf view2: UIView) -> CGFloat {
        let frame2 = view1.convert(view2.bounds, from: view2)
        return view1.bounds.maxX - frame2.minX
    }
    
    func setupLogo() {
        
        let wrlLogo = UIImageView(image: UIImage(named: "WRL Logo"))
        wrlLogo.contentMode = .scaleAspectFit
        wrlLogo.translatesAutoresizingMaskIntoConstraints = false
        navigationItem.leftBarButtonItem = UIBarButtonItem(customView: wrlLogo)
        
        let aspectRatio = wrlLogo.frame.width / wrlLogo.frame.height
        NSLayoutConstraint.activate([
            // For the WRL Logo image
            wrlLogo.widthAnchor.constraint(lessThanOrEqualToConstant: 200),
            wrlLogo.widthAnchor.constraint(equalTo: wrlLogo.heightAnchor, multiplier: aspectRatio)
        ])
    }
    
    func setupNavigationBar() {
        let navbar = navigationController!.navigationBar
        navbar.scrollEdgeAppearance = navbar.standardAppearance
        
        
        // Setup left side of navgation bar
        setupLogo()
        
        // Setup right side of navgation bar
        setupSearchBar()
    }
    
    func setupToolBar() {
        let toolbar = navigationController!.toolbar
        toolbar?.scrollEdgeAppearance = toolbar?.standardAppearance
        
        
        // As default, the tool bar is hidden
        navigationController!.setToolbarHidden(false, animated: true)
        
        
        // Setup toolbar items
        backwardButton = UIBarButtonItem(image: UIImage(systemName: "chevron.left"), style: .plain, target: self, action: #selector(backwardButtonTapped))
        homeButton = UIBarButtonItem(image: UIImage(systemName: "house"), style: .plain, target: self, action: #selector(homeButtonTapped))
        forwardButton = UIBarButtonItem(image: UIImage(systemName: "chevron.right"), style: .plain, target: self, action: #selector(forwardButtonTapped))
        setToolbarItemStatus(backButtonIsEnabled: false, homeButtonIsEnabled: false, forwardButtonIsEnabled: false)
        
        let flexibleSpace = UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil)
        
        
        // Arrange toolbar button items with animation
        setToolbarItems([backwardButton, flexibleSpace, homeButton, flexibleSpace, forwardButton], animated: true)
    }
        
    func setToolbarItemStatus(backButtonIsEnabled: Bool = false, homeButtonIsEnabled: Bool = false, forwardButtonIsEnabled: Bool = false) {
        backwardButton.isEnabled = backButtonIsEnabled
        homeButton.isEnabled = homeButtonIsEnabled
        forwardButton.isEnabled = forwardButtonIsEnabled
    }
    
    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        return
    }
    
    @objc func menuButtonTapped(_ sender: UIBarButtonItem!) {
        return
    }
    
    @objc func backwardButtonTapped(_ sender: UIBarButtonItem!) {
        return
    }
    
    @objc func homeButtonTapped(_ sender: UIBarButtonItem!) {
        return
    }
    
    @objc func forwardButtonTapped(_ sender: UIBarButtonItem!) {
        return
    }
    
    
}

extension NavigationViewController: UISearchBarDelegate {

//    ///Enlarges search bar
//    func searchBarTextDidBeginEditing(_ searchBar: UISearchBar) {
//        animateSearchBar(searchBar: searchBarButton.customView as! UISearchBar, enlarge: true)
//    }
//
//    ///Shrinks search bar
//    func searchBarTextDidEndEditing(_ searchBar: UISearchBar) {
//        animateSearchBar(searchBar: searchBarButton.customView as! UISearchBar, enlarge: false)
//    }
//
//    //shrinks or enlarge the searchbar (this will be the function to call inside the animation)
//    private func animateSearchBar(searchBar: UISearchBar, enlarge: Bool)
//    {
//    ///Important here, for this to work, the option and the searchbar size must be handled this way
//        UIView.animate(withDuration: 0.3, delay: 0.0, options: UIView.AnimationOptions.layoutSubviews, animations: { () -> Void in
//
//            let multiplier: CGFloat = enlarge ? 1 : -1
////            let offsetSearchBarLeft: CGFloat = 93
//
//            let origin = searchBar.frame.origin.x + self.offsetSearchBarLeft * -multiplier
//            let width = searchBar.frame.width + self.offsetSearchBarLeft * multiplier
//
//            //This Block of code, setting the new frame, needs to be inside the animation in order to work
//            var newBounds: CGRect = searchBar.frame
//            newBounds.origin.x = origin
//            newBounds.size.width = width
//
//            //Sets the new frame
//            searchBar.widthAnchor.constraint(equalToConstant: 200).isActive = true
//            searchBar.frame = newBounds
//
//        }, completion: nil)
//    }
}
