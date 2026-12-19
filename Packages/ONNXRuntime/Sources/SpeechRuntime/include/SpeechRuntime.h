#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// One Kokoro inference session. Call it serially from the speech actor.
@interface SpeechSession : NSObject
- (instancetype)init NS_UNAVAILABLE;
- (nullable instancetype)initWithModelURL:(NSURL *)url error:(NSError **)error;

/// Returns mono Float32 samples at 24 kHz.
- (nullable NSData *)samplesWithTokens:(NSData *)tokens
                                 style:(NSData *)style
                                 speed:(float)speed
                                 error:(NSError **)error NS_SWIFT_NAME(samples(tokens:style:speed:));
@end

NS_ASSUME_NONNULL_END
