#pragma once

#include "ai/INoiseSuppressionProcessor.h"
#include "audio/isolation/VoiceIsolator.h"
#include "core/Parameters.h"
#include "dsp/ClickSuppressor.h"
#include "dsp/Compressor.h"
#include "dsp/DspNoiseSuppressor.h"
#include "dsp/Equalizer.h"
#include "dsp/HighPassFilter.h"
#include "dsp/Limiter.h"
#include "dsp/NoiseGate.h"
#include "dsp/PitchShifter.h"
#include "dsp/VoiceStabilizer.h"

#include <array>
#include <cstdint>
#include <memory>

namespace vs {

class RnnoiseSuppressor;

// Bits of FrameDiagnostics::activeStages: the processors that actually ran on a frame (not merely switched on: an
// equalizer with every band flat, a voice character at natural or isolation that is still loading did not run).
namespace ChainStage {
inline constexpr std::uint32_t HighPass = 1u << 0;
inline constexpr std::uint32_t ClickRemoval = 1u << 1;
inline constexpr std::uint32_t Isolation = 1u << 2;   // isolated audio was delivered (not silence)
inline constexpr std::uint32_t Suppressor = 1u << 3;  // RNNoise or DSP noise suppression
inline constexpr std::uint32_t Gate = 1u << 4;
inline constexpr std::uint32_t Stabilizer = 1u << 5;
inline constexpr std::uint32_t Equalizer = 1u << 6;
inline constexpr std::uint32_t Compressor = 1u << 7;
inline constexpr std::uint32_t Pitch = 1u << 8;       // voice character
inline constexpr std::uint32_t Limiter = 1u << 9;
} // namespace ChainStage

struct FrameDiagnostics {
    float inputPeak = 0.0f;
    float inputRms = 0.0f;
    float outputPeak = 0.0f;
    float outputRms = 0.0f;
    float voiceProbability = -1.0f;
    float gateGainDb = 0.0f;
    float compressorGainDb = 0.0f;
    float limiterGainDb = 0.0f;
    float stabilizerGainDb = 0.0f; // level correction of the voice stabilizer
    float stabilizerToneDb = 0.0f; // its 200 Hz shelf (negative: closer than usual)
    int algorithmicLatencySamples = 0;  // sum of the parts below (what the frame was actually delayed by)
    int suppressorLatencySamples = 0;
    int pitchLatencySamples = 0;
    int clickLatencySamples = 0;
    std::uint32_t activeStages = 0;     // ChainStage bits
    SuppressorKind activeSuppressor = SuppressorKind::Off;
    bool requestedModeUnavailable = false;
    bool repairedNonFinite = false;
    bool isolationEnabled = false;
    bool isolationDelivering = false; // false while enabled: the frame was silenced (fail-closed)
    int isolationLatencySamples = 0;
};

// The complete per-frame voice processing pipeline (48 kHz mono, 10 ms frames):
//
//   NaN guard -> input gain -> high-pass -> click remover -> strict voice isolation (optional, VoxLock on its own
//   thread) -> noise suppressor (Off / DSP / RNNoise) -> noise gate -> voice stabilizer (distance)
//   -> [EQ, compressor, pitch in configurable order] -> voice volume -> mute -> limiter -> NaN guard + hard clip
//
// The UI's Voice page shows its tabs in this order (Input, Voice isolation, Noise removal, Stabilizer, Voice effects,
// Output). Every optional processor can be switched off on its own; the noise-removal and voice-effects stages also
// have a stage switch (see ParamId). Off means bypassed - no DSP and no inference - with a short crossfade, and
// every setting kept. The input gain, the NaN guards and the final hard clip always run.
//
// Construction allocates everything (including the RNNoise state) so process() is
// real-time safe. Not thread-safe: process() must be called from one thread at a time.
class VoiceProcessingChain {
public:
    static constexpr int kSampleRate = INoiseSuppressionProcessor::kSampleRate;
    static constexpr std::size_t kFrameSize = INoiseSuppressionProcessor::kFrameSize;

    VoiceProcessingChain();
    ~VoiceProcessingChain();
    VoiceProcessingChain(const VoiceProcessingChain&) = delete;
    VoiceProcessingChain& operator=(const VoiceProcessingChain&) = delete;

    [[nodiscard]] bool isAvailable(SuppressorKind kind) const noexcept;

    // Real-time safe. Only call while process() is not running concurrently.
    void reset() noexcept;

    // Processes exactly kFrameSize samples in place.
    void process(float* frame, const EngineParameters& params, FrameDiagnostics& diag) noexcept;

    [[nodiscard]] VoiceIsolator& isolator() noexcept { return *isolator_; }

    // The most the chain adds besides strict isolation (suppressor + active voice character), for delay budgets.
    [[nodiscard]] int maxLatencyWithoutIsolationSamples() const noexcept;

private:
    [[nodiscard]] SuppressorKind resolveTarget(const EngineParameters& params, bool& unavailable) const noexcept;
    float runSuppressor(SuppressorKind kind, const float* in, float* out, float strength) noexcept;
    [[nodiscard]] IAudioProcessor* effectFor(EffectSlot slot) noexcept;
    [[nodiscard]] int suppressorLatency(SuppressorKind kind) const noexcept;

    HighPassFilter highPass_;
    ClickSuppressor clickSuppressor_;
    DspNoiseSuppressor dspSuppressor_;
    std::unique_ptr<RnnoiseSuppressor> rnnoise_;
    std::unique_ptr<VoiceIsolator> isolator_;
    NoiseGate gate_;
    VoiceStabilizer stabilizer_;
    Equalizer equalizer_;
    Compressor compressor_;
    PitchShifter pitch_;
    Limiter limiter_;

    SuppressorKind currentSuppressor_ = SuppressorKind::Off;
    // Engine that got its first frame (output discarded) and is crossfaded in on the next one; `primed_` says
    // whether `primedSuppressor_` is valid.
    SuppressorKind primedSuppressor_ = SuppressorKind::Off;
    bool primed_ = false;
    float inputGain_ = 1.0f;
    float outputGain_ = 1.0f;
    float muteGain_ = 1.0f;

    std::array<float, kFrameSize> bufferA_{};
    std::array<float, kFrameSize> bufferB_{};
    std::array<float, kFrameSize> crossfade_{};
};

} // namespace vs
