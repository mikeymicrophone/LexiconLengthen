#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Mono 24 kHz samples and one predicted duration per padded input token, both Float32.
@interface SpeechOutput : NSObject
@property(nonatomic, readonly) NSData *waveform;
@property(nonatomic, readonly) NSData *durations;
@end

/// One Kokoro inference session. Call it serially from the speech actor.
@interface SpeechSession : NSObject
- (instancetype)init NS_UNAVAILABLE;
- (nullable instancetype)initWithModelURL:(NSURL *)url error:(NSError **)error;

- (nullable SpeechOutput *)samplesWithTokens:(NSData *)tokens
                                 style:(NSData *)style
                                 speed:(float)speed
                                 error:(NSError **)error NS_SWIFT_NAME(samples(tokens:style:speed:));
@end

NS_ASSUME_NONNULL_END
