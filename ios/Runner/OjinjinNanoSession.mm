#import "OjinjinNanoSession.h"

#include <onnxruntime/onnxruntime_cxx_api.h>
#include <array>
#include <cmath>
#include <memory>
#include <stdexcept>
#include <string>
#include <vector>

@implementation OjinjinNanoSession {
  std::unique_ptr<Ort::Env> _environment;
  std::unique_ptr<Ort::Session> _session;
  std::string _outputName;
}

- (nullable instancetype)initWithModelPath:(NSString *)modelPath error:(NSError **)error {
  self = [super init];
  if (self) {
    try {
      _environment.reset(new Ort::Env(ORT_LOGGING_LEVEL_FATAL, "OjinjinNano"));
      Ort::SessionOptions options;
      options.SetIntraOpNumThreads(1);
      options.SetInterOpNumThreads(1);
      options.SetGraphOptimizationLevel(GraphOptimizationLevel::ORT_ENABLE_ALL);
      _session.reset(new Ort::Session(*_environment, modelPath.fileSystemRepresentation, options));
      Ort::AllocatorWithDefaultOptions allocator;
      auto outputName = _session->GetOutputNameAllocated(0, allocator);
      _outputName = outputName.get();
    } catch (const std::exception &) {
      if (error) {
        *error = [NSError errorWithDomain:@"OjinjinNano" code:1
                                userInfo:@{NSLocalizedDescriptionKey: @"Model initialization failed."}];
      }
      return nil;
    }
  }
  return self;
}

- (nullable NSNumber *)logitWithTokenIDs:(NSArray<NSNumber *> *)tokenIDs error:(NSError **)error {
  try {
    if (tokenIDs.count < 2 || tokenIDs.count > 192) {
      throw std::invalid_argument("Invalid token count");
    }
    std::vector<int64_t> ids;
    ids.reserve(tokenIDs.count);
    for (NSNumber *token in tokenIDs) {
      ids.push_back(token.longLongValue);
    }
    std::vector<int64_t> mask(tokenIDs.count, 1);
    std::array<int64_t, 2> shape = {1, static_cast<int64_t>(tokenIDs.count)};
    Ort::MemoryInfo memory = Ort::MemoryInfo::CreateCpu(OrtArenaAllocator, OrtMemTypeDefault);
    std::array<Ort::Value, 2> inputs = {
      Ort::Value::CreateTensor<int64_t>(memory, ids.data(), ids.size(), shape.data(), shape.size()),
      Ort::Value::CreateTensor<int64_t>(memory, mask.data(), mask.size(), shape.data(), shape.size())
    };
    const std::array<const char *, 2> inputNames = {"input_ids", "attention_mask"};
    const char *outputName = _outputName.c_str();
    auto outputs = _session->Run(Ort::RunOptions{nullptr}, inputNames.data(), inputs.data(), inputs.size(),
                                 &outputName, 1);
    auto outputInfo = outputs.front().GetTensorTypeAndShapeInfo();
    if (outputInfo.GetElementType() != ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT ||
        outputInfo.GetElementCount() != 1) {
      throw std::runtime_error("Invalid model output");
    }
    float logit = outputs.front().GetTensorData<float>()[0];
    if (!std::isfinite(logit)) {
      throw std::runtime_error("Non-finite model output");
    }
    return @(logit);
  } catch (const std::exception &) {
    if (error) {
      *error = [NSError errorWithDomain:@"OjinjinNano" code:2
                              userInfo:@{NSLocalizedDescriptionKey: @"Model inference failed."}];
    }
    return nil;
  }
}

@end
