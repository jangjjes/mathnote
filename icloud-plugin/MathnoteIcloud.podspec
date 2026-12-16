Pod::Spec.new do |s|
  s.name = 'MathnoteIcloud'
  s.version = '1.0.0'
  s.summary = 'iCloud Drive backup for Mathnote'
  s.license = 'MIT'
  s.homepage = 'https://jangjjes.github.io/mathnote/'
  s.author = 'jangjjes'
  s.source = { :git => 'https://github.com/jangjjes/mathnote-app.git', :tag => s.version.to_s }
  s.source_files = 'ios/Sources/**/*.{swift,h,m,c,cc,mm,cpp}'
  s.ios.deployment_target = '15.0'
  s.dependency 'Capacitor'
  s.swift_version = '5.1'
end
