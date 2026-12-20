# Wires the native pieces into Runner.xcodeproj so no Mac/Xcode GUI is needed:
#   - sets bundle id, team, iOS 17 deployment target and the App Group entitlements on Runner
#   - adds the TogetherWidget WidgetKit extension target and embeds it in the app
# Idempotent: safe to run before every build. Requires the `xcodeproj` gem (bundled with CocoaPods).
#
#   BUNDLE_ID=com.yourname.together APP_GROUP=group.com.yourname.together TEAM_ID=ABCDE12345 \
#     ruby ios/scripts/configure_xcode.rb
require 'xcodeproj'

IOS = File.expand_path('..', __dir__)
BUNDLE_ID = ENV.fetch('BUNDLE_ID', 'com.together.app')
APP_GROUP = ENV.fetch('APP_GROUP', 'group.com.together.app')
TEAM_ID = ENV['TEAM_ID']
DEPLOYMENT = '17.0' # Shortcuts "Run Immediately" automations and containerBackground need iOS 17
WIDGET = 'TogetherWidget'

# Keep the App Group identical everywhere it is spelled out.
["Runner/Runner.entitlements", "#{WIDGET}/#{WIDGET}.entitlements", "#{WIDGET}/#{WIDGET}.swift"].each do |rel|
  path = File.join(IOS, rel)
  text = File.read(path)
  File.write(path, text.gsub(/group\.[A-Za-z0-9.\-]+/, APP_GROUP))
end

project = Xcodeproj::Project.open(File.join(IOS, 'Runner.xcodeproj'))
runner = project.targets.find { |t| t.name == 'Runner' } or abort 'Runner target not found'

project.build_configurations.each { |c| c.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = DEPLOYMENT }
runner.build_configurations.each do |c|
  s = c.build_settings
  s['PRODUCT_BUNDLE_IDENTIFIER'] = BUNDLE_ID
  s['CODE_SIGN_ENTITLEMENTS'] = 'Runner/Runner.entitlements'
  s['IPHONEOS_DEPLOYMENT_TARGET'] = DEPLOYMENT
  s['DEVELOPMENT_TEAM'] = TEAM_ID if TEAM_ID
end
project.targets.select { |t| t.name == 'RunnerTests' }.each do |t|
  t.build_configurations.each { |c| c.build_settings['PRODUCT_BUNDLE_IDENTIFIER'] = "#{BUNDLE_ID}.RunnerTests" }
end

widget = project.targets.find { |t| t.name == WIDGET }
unless widget
  widget = project.new_target(:app_extension, WIDGET, :ios, DEPLOYMENT, nil, :swift)

  group = project.main_group.find_subpath(WIDGET, true)
  group.set_source_tree('<group>')
  group.set_path(WIDGET)
  swift = group.new_reference("#{WIDGET}.swift")
  group.new_reference('Info.plist')
  group.new_reference("#{WIDGET}.entitlements")
  widget.add_file_references([swift])

  frameworks = project.frameworks_group
  %w[WidgetKit SwiftUI].each do |fw|
    ref = frameworks.files.find { |f| f.path == "System/Library/Frameworks/#{fw}.framework" } ||
          frameworks.new_file("System/Library/Frameworks/#{fw}.framework", :sdk_root)
    widget.frameworks_build_phase.add_file_reference(ref, true)
  end

  # Embed the .appex in Runner. It must run before Flutter's "Thin Binary" script,
  # otherwise Xcode reports a dependency cycle.
  runner.add_dependency(widget)
  embed = project.new(Xcodeproj::Project::Object::PBXCopyFilesBuildPhase)
  embed.name = 'Embed Foundation Extensions'
  embed.symbol_dst_subfolder_spec = :plug_ins
  embed.add_file_reference(widget.product_reference, true).settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
  thin = runner.build_phases.index { |p| p.respond_to?(:name) && p.name == 'Thin Binary' }
  runner.build_phases.insert(thin || runner.build_phases.size, embed)
end

# Widget build settings. The base xcconfig is shared with Runner so FLUTTER_BUILD_NAME/NUMBER
# (the extension's version) always matches the app, which App Store validation requires.
widget.build_configurations.each do |c|
  base = runner.build_configurations.find { |rc| rc.name == c.name }&.base_configuration_reference
  c.base_configuration_reference = base if base
  s = c.build_settings
  s['PRODUCT_BUNDLE_IDENTIFIER'] = "#{BUNDLE_ID}.#{WIDGET}"
  s['PRODUCT_NAME'] = '$(TARGET_NAME)'
  s['INFOPLIST_FILE'] = "#{WIDGET}/Info.plist"
  s['CODE_SIGN_ENTITLEMENTS'] = "#{WIDGET}/#{WIDGET}.entitlements"
  s['IPHONEOS_DEPLOYMENT_TARGET'] = DEPLOYMENT
  s['SWIFT_VERSION'] = '5.0'
  s['TARGETED_DEVICE_FAMILY'] = '1'
  s['SKIP_INSTALL'] = 'YES'
  s['GENERATE_INFOPLIST_FILE'] = 'NO'
  s['CODE_SIGN_STYLE'] = 'Automatic'
  s['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/Frameworks', '@executable_path/../../Frameworks']
  s['DEVELOPMENT_TEAM'] = TEAM_ID if TEAM_ID
end

project.save
puts "Configured #{BUNDLE_ID} (+ .#{WIDGET}), App Group #{APP_GROUP}, iOS #{DEPLOYMENT}"
