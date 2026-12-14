#pragma once

#include "dsp/Biquad.h"
#include "dsp/IAudioProcessor.h"

#include <array>
#include <vector>

namespace vs {

// Five-band voice equaliser:
//   Bass    - low shelf   @ 120 Hz
//   Warmth  - peaking     @ 250 Hz, Q 0.9 (body / chest resonance)
//   Mid     - peaking     @ 1 kHz,  Q 0.8
//   Clarity - peaking     @ 3.5 kHz, Q 1.0 (presence / intelligibility)
//   Treble  - high shelf  @ 7 kHz
// Bands at 0 dB are skipped entirely. Coefficients are recomputed only when a gain changes.
// Switched off (EqEnabled, or the voice-effects stage), it crossfades to the dry signal over one block and then
// runs no filters at all; the band gains are kept. Switching on starts the filters from rest and crossfades in.
class Equalizer final : public IAudioProcessor {
public:
    enum Band : std::size_t { Bass = 0, Warmth, Mid, Clarity, Treble, BandCount };

    [[nodiscard]] const char* name() const noexcept override { return "Equalizer"; }
    void prepare(float sampleRate, std::size_t maxBlockSize) override;
    void reset() noexcept override;
    void updateParameters(const EngineParameters& params) noexcept override;
    void process(float* samples, std::size_t count) noexcept override;

    void setBandGain(Band band, float gainDb) noexcept;
    void setEnabled(bool enabled) noexcept { enabled_ = enabled; }
    [[nodiscard]] float magnitudeAt(float frequency) const noexcept;
    // Some band is not flat and the equalizer is on (or still fading out): filters run this block.
    [[nodiscard]] bool processing() const noexcept;

private:
    static constexpr float kBypassThresholdDb = 0.05f;

    void runBands(float* samples, std::size_t count) noexcept;

    bool enabled_ = true;
    float mix_ = 1.0f; // 0 = dry (bypassed), 1 = equalized
    std::vector<float> dry_;
    float sampleRate_ = 48000.0f;
    std::array<Biquad, BandCount> filters_{};
    std::array<float, BandCount> gainsDb_{};
    std::array<bool, BandCount> active_{};
};

} // namespace vs
