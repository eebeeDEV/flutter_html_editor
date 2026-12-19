# For apps that use CocoaPods instead of Swift Package Manager.
Pod::Spec.new do |s|
  s.name             = 'editor_flutter'
  s.version          = '0.1.0'
  s.summary          = 'Clipboard with HTML for the editor_flutter rich-text editor.'
  s.homepage         = 'https://github.com/eebeeDEV/flutter_html_editor'
  s.license          = { :type => 'None', :text => 'No license chosen yet.' }
  s.author           = { 'editor_flutter' => 'editor_flutter' }
  s.source           = { :path => '.' }
  s.source_files     = 'editor_flutter/Sources/editor_flutter/**/*'
  s.dependency 'FlutterMacOS'
  s.platform = :osx, '10.15'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES' }
  s.swift_version = '5.0'
end
