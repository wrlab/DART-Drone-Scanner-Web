<h1 align="center">
  <a href="https://github.com/She456/Drone-Scanner-Web"><img src="WXR%20Browser/Assets.xcassets/AppIcon.appiconset/1024.png" alt="iPhone Drone Scanner" width="180"></a>
  <br>
  Drone Scanner
  <br>
</h1>

<div align="center">
<strong>The official iOS application for real-time 3D sensing and data streaming in the Autonomous Scanning Drone project.</strong>
</div>

<br>

<p align="center">
  <a href="https://developer.apple.com/swift/"><img src="https://img.shields.io/badge/Swift-5.x-orange.svg" alt="Swift 5.x"></a>
  <a href="https://developer.apple.com/augmented-reality/arkit/"><img src="https://img.shields.io/badge/Framework-ARKit-blue" alt="ARKit"></a>
  <a href="https://webrtc.org/"><img src="https://img.shields.io/badge/Streaming-WebRTC-red" alt="Streaming: WebRTC"></a>
  <a href="./LICENSE"><img src="https://img.shields.io/badge/License-MIT-yellow.svg" alt="License: MIT"></a>
  <img src="https://img.shields.io/badge/platform-iOS-lightgrey.svg" alt="Platform: iOS">
</p>

<br>

An iPhone scanner app for our indoor autonomous scanning pipeline.
It uses ARKit on the phone to estimate device pose and packages RGB, depth, and camera parameters for the planner and controller components. The UI combines WKWebView (A-Frame based workspace) with AR rendering.

This repository is part of the **DART** open-source / open mechanical design project.

---

## Key Features
- **ARKit-based scanning:** device pose tracking and depth capture on iPhone.
- **Planner bridge:** streams RGB/Depth and camera parameters to the planning stack via a simple network bridge (WebRTC/signaling).
- **Web workspace integration:** in-app WKWebView for A-Frame–based monitoring and controls.
- **Optional recording:** H.264 4K video recording for online monitor.

---

## Authors
This code was originally developed by [She456](https://github.com/She456) as part of the DART project.

---

## Requirements
- **Xcode 15+, Swift 5.9+, iOS 16+**
- **iPhone** with ARKit support (LiDAR-equipped devices give better depth, but non-LiDAR also works with ARKit’s depth APIs).
- **Local network** access between iPhone, path planner, and iPad controller.

*Note: Experiments were conducted on a same-LAN setup. With additional network setup (e.g., WebRTC using a private TURN or a VPN), the app can operate across the internet as well.*

---

## Quick Start
1. **Install CocoaPods** (skip if already installed)
   Open Terminal and install CocoaPods:
   
   ```bash
   sudo gem install cocoapods
   ```

The installation may take a long time, please wait. For detailed steps and troubleshooting, please check [this guide](https://guides.cocoapods.org/using/getting-started.html#getting-started).

2. **Clone**
   ```bash
   git clone https://github.com/wrlab/DART-Drone-Scanner-Web.git
   cd Drone-Scanner-Web
   ```

3. **Install dependencies (CocoaPods)**
   ```bash
   pod install
   open WXR Browser.xcworkspace
   ```

---

## Related Repositories

This app works together with the following components to form the complete **DART: Drone-based Autonomous Remote Inspection & Telemonitoring** system:

- [**iPad Drone Controller**](https://github.com/She456/Drone-Controller)  
  Receives pose/goal data and issues DJI Mobile SDK commands to control the Phantom 4 Pro drone.

- [**Path Planner (ROS)**](https://github.com/She456/Path-Planner)  
  Builds TSDF/ESDF voxel maps from RGB/Depth data and computes target waypoints for exploration.

Together with the iPhone Scanner App, these modules enable end-to-end **indoor autonomous 3D scanning**.

---

## Contribution
We welcome contributions to improve this project! Please feel free to open an Issue to report bugs or suggest features, or submit a Pull Request with your proposed changes.

---

## License
This project is released under the MIT License. See the LICENSE file for more details.
