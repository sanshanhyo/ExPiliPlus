Pod::Spec.new do |s|
  s.name = 'ExPiliPlusOnnxRuntime'
  s.version = '1.19.2'
  s.summary = 'Source-built reduced ONNX Runtime CPU framework for Nano inference.'
  s.homepage = 'https://onnxruntime.ai/'
  s.license = { :type => 'MIT', :file => '.generated/onnxruntime/LICENSE' }
  s.author = { 'Microsoft' => 'onnxruntime@microsoft.com' }
  s.platform = :ios, '15.0'
  s.source = {
    :git => 'https://github.com/microsoft/onnxruntime.git',
    :commit => 'ffceed9d44f2f3efb9dd69fa75fea51163c91d91'
  }
  s.vendored_frameworks = '.generated/onnxruntime/onnxruntime.xcframework'
  s.static_framework = true
  s.libraries = 'c++'
  s.resource_bundles = {
    'OjinjinOnnxRuntimeNotices' => [
      '.generated/onnxruntime/LICENSE',
      '.generated/onnxruntime/ThirdPartyNotices.txt',
      '.generated/onnxruntime/manifest.json'
    ]
  }
end
