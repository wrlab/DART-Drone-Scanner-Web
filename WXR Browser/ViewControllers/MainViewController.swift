//
//  MainViewController.swift
//  WXR Browser
//
//  Created by WRL on 2020/02/17.
//  Copyright © 2020 WRL. All rights reserved.
//

import UIKit

class MainViewController: NavigationViewController {
    
    var collectionView: UICollectionView!
    let userDefault: UserDefaults! = .standard
    let recommendations: [String] = {
//        return ["http://192.168.1.51", "http://svc.wxr.onl", "http://www.naver.com", "https://www.youtube.com", "https://aframe.io/aframe/examples/"]
        return ["http://svc.wxr.onl", "http://192.168.1.59"]
    }()
    	
    override var menuItems: [UIAction] {
        get {
            return [
                UIAction(title: "Settings", image: UIImage(systemName: "gear"), handler: { _ in }),
            ]
        }
    }

    
    override func viewDidLoad() {
        super.viewDidLoad()
        // Do any additional setup after loading the view.

        // Set up app main view
        setupContentView()
    }
    
    override func viewDidAppear(_ animated: Bool) {
        
        // Refresh CollectionView when the number of view's item is inconsistent with the number of cached bookmarks.
        if collectionView.numberOfItems(inSection: 0) != UserDefaults.standard.array(forKey: "bookmarks")?.count {
            self.collectionView.reloadData()
        }
    }
    
    func setupContentView() {
        // Set up collection view
        let collectionView = UICollectionView(frame: .zero, collectionViewLayout: UICollectionViewFlowLayout())
        collectionView.backgroundColor = .systemBackground
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(MainViewCell.self, forCellWithReuseIdentifier: "MainViewCell")
        collectionView.register(MainViewSection.self, forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader, withReuseIdentifier: "MainViewSectionHeader")
        
        self.collectionView = collectionView
        
        view = collectionView
        
        return
    }
    
    override func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        guard searchBar.text != nil else { return }
        
        let webViewController = WebpageViewController()
        webViewController.setURL(to: searchBar.text!)
        
        navigationController?.pushViewController(webViewController, animated: false)
        
        // After pushing webview controller, clear search bar text
        searchBar.text = nil
    }
    
}


extension MainViewController: UICollectionViewDataSource {

    func numberOfSections(in collectionView: UICollectionView) -> Int {
        return 2
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        switch section {
        case 0:
            guard let bookmarks = UserDefaults.standard.array(forKey: "bookmarks") else {
                return 0
            }
            return bookmarks.count
        case 1:
            return recommendations.count
        default:
            return 0
        }
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        switch indexPath.section {
        case 0:
            let bookmarks = UserDefaults.standard.array(forKey: "bookmarks")!
            let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "MainViewCell", for: indexPath) as! MainViewCell
            cell.label.text = bookmarks[indexPath.item] as? String
            return cell
        case 1:
            let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "MainViewCell", for: indexPath) as! MainViewCell
            cell.label.text = recommendations[indexPath.item]
            return cell
        default:
            let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "MainViewCell", for: indexPath) as! MainViewCell
            return cell
        }
    }
    
    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String, at indexPath: IndexPath) -> UICollectionReusableView {
        let headerView = collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: "MainViewSectionHeader", for: indexPath) as! MainViewSection
        
        switch indexPath.section {
        case 0:
            headerView.label.text = "Bookmarks"
        default:
            headerView.label.text = "Recommendations"
        }
        
        return headerView
    }
}

extension MainViewController: UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        var webURL: URLComponents
        
        switch indexPath.section {
        case 0:
            guard let bookmarks = UserDefaults.standard.array(forKey: "bookmarks") else { return }
            webURL = URLComponents(url: URL(string: bookmarks[indexPath.item] as! String)!, resolvingAgainstBaseURL: false)!
        case 1:
            webURL = URLComponents(url: URL(string: recommendations[indexPath.item])!, resolvingAgainstBaseURL: false)!
        default:
            return
        }
        
        let searchBar = searchBarButton.customView as! UISearchBar
        searchBar.text = webURL.host
        
        searchBarSearchButtonClicked(searchBar)
    }
    
    func collectionView(_ collectionView: UICollectionView, contextMenuConfigurationForItemAt indexPath: IndexPath, point: CGPoint) -> UIContextMenuConfiguration? {
        
        switch indexPath.section {
        case 0:
            return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { suggestedActions in
                let deleteAction = UIAction(title: "Remove this Bookmark", image: UIImage(systemName: "trash"), attributes: .destructive) { action in
                    
                    var bookmarks = UserDefaults.standard.array(forKey: "bookmarks")!
                    bookmarks.remove(at: indexPath.item)
                    UserDefaults.standard.set(bookmarks, forKey: "bookmarks")
                    self.collectionView.reloadSections( IndexSet(integer: indexPath.section) )
                }
                return UIMenu(title: "", children: [deleteAction])
            }
        case 1:
            return nil
        default:
            return nil
        }
    }
}

extension MainViewController: UICollectionViewDelegateFlowLayout {

    // For the size of the specified item’s cell.
    // 80x80 for thumbnail, 80x40 for title.
    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        return CGSize(width: 80, height: 120)
    }
    
    // For the margins to apply to content in the specified section.
    // Spacing recommendation: parent-child => 20 points, child-child => 8 points.
    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, insetForSectionAt section: Int) -> UIEdgeInsets {
        return UIEdgeInsets.init(top: 20, left: 20, bottom: 20, right: 20)
    }

    // For the spacing between successive rows or columns of a section.
    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, minimumLineSpacingForSectionAt section: Int) -> CGFloat {
        return 20
    }
    
    // For the size of the header view in the specified section.
    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, referenceSizeForHeaderInSection section: Int) -> CGSize {
        return CGSize(width: 0, height: 60)
    }
}

class MainViewCell: UICollectionViewCell {

    var label: UILabel! = {
        let label = UILabel(frame: .zero)
        label.translatesAutoresizingMaskIntoConstraints = false
        label.textAlignment = .center
        
        return label
    }()
    
    var thumbnail: UIImageView! = {
        let thumbnail = UIImageView(image: UIImage(named: "W Logo"))
        thumbnail.translatesAutoresizingMaskIntoConstraints = false
        thumbnail.contentMode = .scaleAspectFit
        return thumbnail
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        
//        contentView.backgroundColor = .lightGray
        contentView.addSubview(label)
        contentView.addSubview(thumbnail)
        
        setupConstraints()
    }

    required init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder)

        fatalError("Interface Builder is not supported!")
    }

    override func prepareForReuse() {
        super.prepareForReuse()

        label.text = nil
    }
    
    func setupConstraints() {
        NSLayoutConstraint.activate([
            // For the thumbnail
            thumbnail.topAnchor.constraint(equalTo: contentView.topAnchor),
            thumbnail.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            thumbnail.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            thumbnail.heightAnchor.constraint(equalTo: thumbnail.widthAnchor),
            
            // For the label
            label.topAnchor.constraint(equalTo: thumbnail.bottomAnchor, constant: 4),
            label.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            label.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
        ])
    }
}

class MainViewSection: UICollectionReusableView {
    
    var label: UILabel! = {
        let label = UILabel(frame: .zero)
        label.translatesAutoresizingMaskIntoConstraints = false
        label.textAlignment = .center
        label.font = UIFont.boldSystemFont(ofSize: 32)
        
        return label
    }()
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        
        self.addSubview(label)
        
        setupConstraints()
    }

    required init?(coder aDecoder: NSCoder) {
        super.init(coder: aDecoder)

        fatalError("Interface Builder is not supported!")
    }
    
    override func prepareForReuse() {
        super.prepareForReuse()

        label.text = nil
    }
    
    func setupConstraints() {
        NSLayoutConstraint.activate([
            // For the label
            label.leadingAnchor.constraint(equalTo: self.leadingAnchor, constant: 20),
            label.bottomAnchor.constraint(equalTo: self.bottomAnchor),
        ])
    }
}
