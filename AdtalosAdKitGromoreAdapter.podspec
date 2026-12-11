#
#  Be sure to run `pod spec lint AdtalosAdKitGromoreAdapter.podspec' to ensure this is a
#  valid spec and to remove all comments including this before submitting the spec.
#
#  To learn more about Podspec attributes see https://guides.cocoapods.org/syntax/podspec.html
#  To see working Podspecs in the CocoaPods repo see https://github.com/CocoaPods/Specs/
#

Pod::Spec.new do |spec|

  spec.name         = "AdtalosAdKitGromoreAdapter"
  spec.version      = "1.0.7"
  spec.summary      = "AdtalosAdKit 广告 SDK 的Gromore Adapter"

  spec.description  = <<-DESC
                   新义互联广告SDK的 Gromore Adapter，提供广告展示和交互功能。
                   DESC

  spec.homepage     = "https://github.com/adtalos/AdtalosAdKitGromoreAdapter"

  spec.license      = { :type => "Apache", :file => "LICENSE" }

  spec.author             = { "xinyihulian" => "developer_apple@adtalos.com" }
  
  spec.ios.deployment_target = "12.0"

  spec.static_framework = true

  spec.source_files = "AdtalosAdKitGromoreAdapter/**/*.swift"

  spec.source = {
    :git => "https://github.com/adtalos/AdtalosAdKitGromoreAdapter.git",
    :tag => spec.version.to_s
  }

  spec.dependency 'AdtalosAdKit', '~> 1.1.10'
  spec.dependency 'Ads-CN', '~> 7.8.0.7'
  spec.dependency 'SDWebImage', '~> 5.0'

  spec.swift_versions = ["5.7"]

end
