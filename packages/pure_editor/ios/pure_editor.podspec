# For apps that use CocoaPods instead of Swift Package Manager.
Pod::Spec.new do |s|
  s.name             = 'pure_editor'
  s.version          = '0.1.0'
  s.summary          = 'Clipboard with HTML for the pure_editor rich-text editor.'
  s.homepage         = 'https://github.com/eebeeDEV/flutter_html_editor'
  s.license          = { :type => 'None', :text => 'No license chosen yet.' }
  s.author           = { 'pure_editor' => 'pure_editor' }
  s.source           = { :path => '.' }
  s.source_files     = 'pure_editor/Sources/pure_editor/**/*'
  s.dependency 'Flutter'
  s.platform = :ios, '13.0'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.0'
end
