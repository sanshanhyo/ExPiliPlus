#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface OjinjinNanoSession : NSObject
- (nullable instancetype)initWithModelPath:(NSString *)modelPath
                                    error:(NSError **)error NS_SWIFT_NAME(init(modelPath:));
- (nullable NSNumber *)logitWithTokenIDs:(NSArray<NSNumber *> *)tokenIDs
                                  error:(NSError **)error NS_SWIFT_NAME(logit(tokenIDs:));
@end

NS_ASSUME_NONNULL_END
