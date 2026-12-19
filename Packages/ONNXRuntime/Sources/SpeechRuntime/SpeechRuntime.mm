#import "SpeechRuntime.h"
#include <onnxruntime/onnxruntime_cxx_api.h>
#include <array>
#include <optional>

static NSError *inferenceError(const char *message) {
    return [NSError errorWithDomain:@"SpeechRuntime" code:1
                          userInfo:@{NSLocalizedDescriptionKey: @(message)}];
}

@implementation SpeechOutput
- (instancetype)initWithWaveform:(NSData *)waveform durations:(NSData *)durations {
    self = [super init];
    if (self) {
        _waveform = waveform;
        _durations = durations;
    }
    return self;
}
@end

@implementation SpeechSession {
    std::optional<Ort::Env> _environment;
    std::optional<Ort::Session> _session;
}

- (instancetype)initWithModelURL:(NSURL *)url error:(NSError **)error {
    self = [super init];
    if (!self) return nil;
    try {
        _environment.emplace(ORT_LOGGING_LEVEL_WARNING, "Kokoro");
        Ort::SessionOptions options;
        options.SetIntraOpNumThreads(2);
        options.SetInterOpNumThreads(1);
        options.AddConfigEntry("session.intra_op.allow_spinning", "0");
        _session.emplace(*_environment, url.fileSystemRepresentation, options);
        return self;
    } catch (const std::exception &exception) {
        if (error) *error = inferenceError(exception.what());
        return nil;
    }
}

- (SpeechOutput *)samplesWithTokens:(NSData *)tokens style:(NSData *)style speed:(float)speed error:(NSError **)error {
    // Leave a zero token on either side of the phoneme sequence.
    std::array<int64_t, 512> ids{};
    std::array<float, 256> voice;
    if (!tokens.length || tokens.length % sizeof(int64_t) != 0 ||
        tokens.length > 510 * sizeof(int64_t) || style.length != sizeof(voice)) {
        if (error) *error = inferenceError("Invalid Kokoro input size.");
        return nil;
    }
    [tokens getBytes:ids.data() + 1 length:tokens.length];
    [style getBytes:voice.data() length:style.length];
    int64_t length = tokens.length / sizeof(int64_t) + 2;
    const int64_t tokenShape[] = {1, length}, styleShape[] = {1, 256}, speedShape[] = {1};
    const char *inputNames[] = {"input_ids", "style", "speed"};
    const char *outputNames[] = {"waveform", "durations"};
    try {
        auto memory = Ort::MemoryInfo::CreateCpu(OrtArenaAllocator, OrtMemTypeDefault);
        Ort::Value inputs[] = {
            Ort::Value::CreateTensor<int64_t>(memory, ids.data(), length, tokenShape, 2),
            Ort::Value::CreateTensor<float>(memory, voice.data(), voice.size(), styleShape, 2),
            Ort::Value::CreateTensor<float>(memory, &speed, 1, speedShape, 1)
        };
        auto outputs = _session->Run(Ort::RunOptions{nullptr}, inputNames, inputs, 3, outputNames, 2);
        auto info = outputs[0].GetTensorTypeAndShapeInfo();
        if (info.GetElementType() != ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT || info.GetElementCount() == 0) {
            if (error) *error = inferenceError("Invalid Kokoro waveform.");
            return nil;
        }
        auto timing = outputs[1].GetTensorTypeAndShapeInfo();
        if (timing.GetElementType() != ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT || timing.GetElementCount() != length) {
            if (error) *error = inferenceError("Invalid Kokoro durations.");
            return nil;
        }
        NSData *waveform = [NSData dataWithBytes:outputs[0].GetTensorData<float>() length:info.GetElementCount() * sizeof(float)];
        NSData *durations = [NSData dataWithBytes:outputs[1].GetTensorData<float>() length:length * sizeof(float)];
        return [[SpeechOutput alloc] initWithWaveform:waveform durations:durations];
    } catch (const std::exception &exception) {
        if (error) *error = inferenceError(exception.what());
        return nil;
    }
}
@end
