Pod::Spec.new do |s|
  s.name = 'ExPiliPlusOnnxRuntime'
  s.version = '1.19.2'
  s.summary = 'Pinned Microsoft ONNX Runtime CPU framework for the Nano prototype.'
  s.homepage = 'https://onnxruntime.ai/'
  s.license = { :type => 'MIT', :file => 'LICENSE' }
  s.author = { 'Microsoft' => 'onnxruntime@microsoft.com' }
  s.platform = :ios, '15.0'
  s.source = {
    :http => 'https://api.nuget.org/v3-flatcontainer/microsoft.ml.onnxruntime/1.19.2/microsoft.ml.onnxruntime.1.19.2.nupkg',
    :type => 'zip',
    :sha256 => 'fa133c8fe6238445a0dd3e8447baa5c7d16f418caa8e576c7e253ba77b27b61b'
  }
  s.prepare_command = 'unzip -q runtimes/ios/native/onnxruntime.xcframework.zip'
  s.vendored_frameworks = 'onnxruntime.xcframework'
  s.static_framework = true
  s.libraries = 'c++'
  s.resource_bundles = {
    'OjinjinOnnxRuntimeNotices' => ['LICENSE', 'ThirdPartyNotices.txt']
  }
end
