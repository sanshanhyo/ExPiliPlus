#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface OjinjinNanoSession : NSObject
- (nullable instancetype)initWithModelPath:(NSString *)modelPath
                                    error:(NSError **)error NS_SWIFT_NAME(init(modelPath:));
- (nullable NSNumber *)logitWithTokenIDs:(NSArray<NSNumber *> *)tokenIDs
                                  error:(NSError **)error NS_SWIFT_NAME(logit(tokenIDs:));
- (nullable NSArray<NSNumber *> *)logitsWithTokenRows:(NSArray<NSArray<NSNumber *> *> *)tokenRows
                                             padID:(int64_t)padID
                                             error:(NSError **)error NS_SWIFT_NAME(logits(tokenRows:padID:));
@end

NS_ASSUME_NONNULL_END
