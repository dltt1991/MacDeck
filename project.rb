require 'xcodeproj'
project = Xcodeproj::Project.new('MacDeck.xcodeproj')
t = project.new_target(:application,'MacDeck',:ios,'12.0')
t.add_file_references([project.main_group.new_file('Pad.m')])
project.main_group.new_file('Link.h')
t.add_system_frameworks(['UIKit','MultipeerConnectivity'])
t.build_configurations.each do |c|
 c.build_settings.merge!({'INFOPLIST_FILE'=>'Pad.plist','PRODUCT_BUNDLE_IDENTIFIER'=>'local.guotao.macdeckmini2','TARGETED_DEVICE_FAMILY'=>'2','CLANG_ENABLE_OBJC_ARC'=>'YES','CODE_SIGN_STYLE'=>'Automatic','ENABLE_USER_SCRIPT_SANDBOXING'=>'YES','CODE_SIGN_IDENTITY'=>'Apple Development'})
end
project.save
