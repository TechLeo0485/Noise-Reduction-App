#pragma once

#include <cstddef>
#include <memory>
#include <vector>

namespace vs::voxlock {

class NoiseFloorFilter;

// Constants of the VoxLock streaming contract (voxlock/core.py and export_onnx.py, revision a50f4e1d).
inline constexpr int kSampleRate = 16000;
inline constexpr int kHop = 128;   // 8 ms
inline constexpr int kNfft = 512;  // 32 ms analysis / synthesis frame
inline constexpr int kPad = 256;   // torch.stft centre padding (reflect)
inline constexpr int kEnrollSamples = 3 * kSampleRate; // the network takes a voice sample of exactly 3 s
inline constexpr int kLstmLayers = 6;
inline constexpr int kBands = 32;
inline constexpr int kHidden = 256;
inline constexpr std::size_t kStateSize = static_cast<std::size_t>(kLstmLayers) * kBands * kHidden;
// The network returns the caller at about -2x (trained with a scale-invariant loss); this restores the level.
inline constexpr float kOutputGain = -0.5f;
// An output sample is final once the frame starting kNfft - kHop samples later has been run: 24 ms.
inline constexpr int kAlgorithmicLatencySamples = kNfft - kHop;

// setHoldStateInPauses(): input less than this far above the background level is a pause ...
inline constexpr float kPauseMarginDb = 9.0f;
// ... and the background level rises at most this fast (it falls at once).
inline constexpr float kPauseFloorRiseDbPerSecond = 3.0f;

// Number of input samples one chunk.onnx call consumes for `frames` frames.
[[nodiscard]] constexpr int chunkInputSamples(int frames) noexcept {
    return (frames - 1) * kHop + kNfft;
}

// One call of chunk.onnx with a fixed number of frames K:
//   wav (1, (K-1)*128 + 512), h, c (6, 32, 256)  ->  frames (1, K, 512), h_out, c_out.
// The enrollment (enroll_mag, context) is bound inside the implementation.
class IChunkModel {
public:
    virtual ~IChunkModel() = default;
    [[nodiscard]] virtual int framesPerRun() const noexcept = 0;
    // Returns false on failure; the outputs are then unspecified.
    virtual bool run(const float* wav, const float* hIn, const float* cIn, float* frames, float* hOut,
                     float* cOut) noexcept = 0;
};

// Light isolation, for computers too slow for the model: every frame passes unchanged (windowed like the model's
// output, so Stream's overlap-add gives back the input exactly, with the same 24 ms delay). The stream's noise
// filter and the voice check still work on it; another voice is only muted while the user is silent.
class PassThroughChunkModel final : public IChunkModel {
public:
    explicit PassThroughChunkModel(int framesPerRun);
    [[nodiscard]] int framesPerRun() const noexcept override { return framesPerRun_; }
    bool run(const float* wav, const float* hIn, const float* cIn, float* frames, float* hOut,
             float* cOut) noexcept override;

private:
    int framesPerRun_;
    std::vector<float> window2_; // analysis x synthesis window, as Stream's normalisation expects
};

// Live stream locked to one voice: a C++ port of voxlock.core.Stream.
//
// Input is 16 kHz mono in any block size. Output is the isolated signal, sample-aligned with the input
// (output sample i belongs to input sample i) and emitted 24 ms (+ up to K-1 hops of chunking) after it.
// Only the LSTM state crosses chunk boundaries, exactly as in the reference implementation.
//
// Construction allocates; push() and reset() do not.
class Stream {
public:
    // maxPushSamples: largest block passed to one push().
    Stream(int framesPerRun, int maxPushSamples);
    ~Stream();

    void reset() noexcept;
    // Clears only the LSTM state (the model forgets which voice it was following); the audio keeps flowing.
    void resetState() noexcept;
    // Steady-noise removal on every output frame (see NoiseFloorFilter). Off by default. Allocates.
    void setNoiseFilter(bool enabled);
    [[nodiscard]] bool noiseFilter() const noexcept { return noiseFilter_ != nullptr; }
    // Keeps the LSTM state unchanged while the input is only background (no one speaking): the model goes on
    // following the voice it followed before the pause. Without it, the state drifts during a pause and the
    // model has to find the voice again when someone speaks: the user's first syllables were removed (measured
    // on the user's own voice after 2 s pauses: up to 290 ms, in 5 of 14 phrases; with it at most 70 ms, in 3),
    // and another voice that spoke first after the pause could take over. The output is computed as before;
    // only the state carried to the next chunk is kept. Off by default (the reference implementation).
    void setHoldStateInPauses(bool enabled) noexcept { holdInPauses_ = enabled; }
    [[nodiscard]] bool holdStateInPauses() const noexcept { return holdInPauses_; }

    // Appends `count` samples (count <= maxPushSamples) and writes the isolated samples that are ready to
    // `out`, which must hold maxOutputSamples(). Returns the number written, or -1 if the model failed
    // (the stream must then be reset before reuse).
    int push(IChunkModel& model, const float* in, int count, float* out) noexcept;

    [[nodiscard]] int framesPerRun() const noexcept { return framesPerRun_; }
    [[nodiscard]] int maxOutputSamples() const noexcept { return static_cast<int>(buffer_.size()); }
    [[nodiscard]] long long samplesIn() const noexcept { return samplesIn_; }
    [[nodiscard]] long long samplesOut() const noexcept { return samplesOut_; }

private:
    int run(IChunkModel& model, float* out) noexcept;
    // True if the new input of a chunk is only background (see setHoldStateInPauses()).
    bool holdInPause(const float* input, int count) noexcept;

    int framesPerRun_;
    int maxPush_;
    std::vector<float> head_;      // first samples, until the start padding can be built
    int headCount_ = 0;
    bool started_ = false;
    std::vector<float> buffer_;    // padded input not yet consumed by a frame
    int bufferCount_ = 0;
    std::vector<float> ola_;       // overlap-add accumulator (kNfft between runs)
    std::vector<float> env_;       // summed squared synthesis window
    std::vector<float> window2_;   // hann(512, periodic)^2, float32 like the reference
    std::vector<float> frames_;    // K x 512 model output
    std::vector<float> h_[2];
    std::vector<float> c_[2];
    int state_ = 0;                // which of h_/c_ holds the current LSTM state
    int dropped_ = 0;              // leading padded samples still to drop from the output
    std::unique_ptr<NoiseFloorFilter> noiseFilter_;
    bool holdInPauses_ = false;
    bool floorKnown_ = false;
    float floorDb_ = 0.0f;         // background level of the input (dB of mean square)
    long long samplesIn_ = 0;
    long long samplesOut_ = 0;
};

} // namespace vs::voxlock
