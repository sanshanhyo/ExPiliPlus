#import "OjinjinNanoSession.h"

#include <onnxruntime/onnxruntime_cxx_api.h>
#include <algorithm>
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
  return [self logitsWithTokenRows:@[tokenIDs] padID:0 error:error].firstObject;
}

- (nullable NSArray<NSNumber *> *)logitsWithTokenRows:(NSArray<NSArray<NSNumber *> *> *)tokenRows
                                             padID:(int64_t)padID
                                             error:(NSError **)error {
  try {
    if (tokenRows.count == 0 || tokenRows.count > 32) {
      throw std::invalid_argument("Invalid batch size");
    }
    size_t maxLength = 0;
    for (NSArray<NSNumber *> *tokens in tokenRows) {
      if (tokens.count < 2 || tokens.count > 192) {
        throw std::invalid_argument("Invalid token count");
      }
      maxLength = std::max(maxLength, static_cast<size_t>(tokens.count));
    }
    const size_t batchSize = tokenRows.count;
    std::vector<int64_t> ids(batchSize * maxLength, padID);
    std::vector<int64_t> mask(batchSize * maxLength, 0);
    for (size_t row = 0; row < batchSize; ++row) {
      NSArray<NSNumber *> *tokens = tokenRows[row];
      for (size_t column = 0; column < tokens.count; ++column) {
        const size_t offset = row * maxLength + column;
        ids[offset] = tokens[column].longLongValue;
        mask[offset] = 1;
      }
    }
    std::array<int64_t, 2> shape = {
      static_cast<int64_t>(batchSize), static_cast<int64_t>(maxLength)
    };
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
        outputInfo.GetElementCount() != batchSize) {
      throw std::runtime_error("Invalid model output");
    }
    const float *logits = outputs.front().GetTensorData<float>();
    NSMutableArray<NSNumber *> *result = [NSMutableArray arrayWithCapacity:batchSize];
    for (size_t index = 0; index < batchSize; ++index) {
      if (!std::isfinite(logits[index])) {
        throw std::runtime_error("Non-finite model output");
      }
      [result addObject:@(logits[index])];
    }
    return result;
  } catch (const std::exception &) {
    if (error) {
      *error = [NSError errorWithDomain:@"OjinjinNano" code:2
                              userInfo:@{NSLocalizedDescriptionKey: @"Model inference failed."}];
    }
    return nil;
  }
}

@end
