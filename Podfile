# Uncomment the next line to define a global platform for your project
platform :ios, '12.0'

target 'WXR Browser' do
  # Comment the next line if you don't want to use dynamic frameworks
  pod 'RBSManager'
  pod 'CocoaAsyncSocket'
  pod 'DataCompression'
  pod 'SWCompression'
  use_frameworks!

  # Pods for WXR Browser

  target 'WXR BrowserTests' do
    inherit! :search_paths
    # Pods for testing
  end

end

post_install do |installer|
    installer.generated_projects.each do |project|
        project.targets.each do |target|
            target.build_configurations.each do |config|
                config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '13.0'
            end
        end
    end
end
