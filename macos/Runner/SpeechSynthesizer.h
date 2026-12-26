#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Turns Korean text into speech with the Supertonic 3 model and its M3 voice.
/// Everything runs on this computer. Port of windows/runner/speech_synthesizer.
///
/// An instance must be used by one thread at a time.
@interface SpeechSynthesizer : NSObject

/// Whether the library in the app can be used on this version of macOS.
@property(class, nonatomic, readonly) BOOL isRuntimeAvailable;

@property(nonatomic, readonly) double sampleRate;

/// Splits a text at sentence ends into parts short enough for the model.
+ (NSArray<NSString *> *)splitText:(NSString *)text NS_SWIFT_NAME(split(_:));

/// Prepares text in the way the model was trained on.
+ (NSString *)cleanText:(NSString *)text NS_SWIFT_NAME(clean(_:));

- (instancetype)init NS_UNAVAILABLE;

/// Loads the model, which takes about 470 MB of memory, from a folder that has
/// the `onnx` and `voice_styles` folders of the model. Returns nil on failure.
- (nullable instancetype)initWithModelFolder:(NSString *)folder;

/// Returns mono 32-bit float samples, which are empty when `isCancelled` returns
/// true or the text has nothing to read. Returns nil on failure.
- (nullable NSData *)synthesizeText:(NSString *)text
                              speed:(float)speed
                        isCancelled:(BOOL (^)(void))isCancelled
    NS_SWIFT_NAME(synthesize(_:speed:isCancelled:));

@end

NS_ASSUME_NONNULL_END
