#pragma once

#include "core/Parameters.h"
#include "dsp/Biquad.h"
#include "dsp/IAudioProcessor.h"

#include <algorithm>
#include <vector>

namespace vs {

// 4th-order Butterworth high-pass (two cascaded biquads, 24 dB/octave). Removes rumble,
// desk thumps, DC offset and low-frequency HVAC energy before noise suppression.
// Switching it on or off crossfades over one block; while off it runs no filter at all. Switched on again, the
// filters start from rest (not from the state of when they last ran).
class HighPassFilter final : public IAudioProcessor {
public:
    [[nodiscard]] const char* name() const noexcept override { return "High-pass"; }

    void prepare(float sampleRate, std::size_t maxBlockSize) override {
        sampleRate_ = sampleRate;
        cutoff_ = -1.0f;
        dry_.assign(std::max<std::size_t>(maxBlockSize, 1), 0.0f);
        reset();
    }

    void reset() noexcept override {
        stage1_.reset();
        stage2_.reset();
        mix_ = enabled_ ? 1.0f : 0.0f;
    }

    void updateParameters(const EngineParameters& params) noexcept override {
        enabled_ = params.getBool(ParamId::HighPassEnabled);
        setCutoff(params.get(ParamId::HighPassHz));
    }

    void setCutoff(float hz) noexcept {
        if (hz == cutoff_) {
            return;
        }
        cutoff_ = hz;
        // Butterworth 4th-order pole-pair Qs.
        stage1_.setCoeffs(designHighPass(sampleRate_, hz, 0.54119610f));
        stage2_.setCoeffs(designHighPass(sampleRate_, hz, 1.30656296f));
    }

    void setEnabled(bool enabled) noexcept { enabled_ = enabled; }

    void process(float* samples, std::size_t count) noexcept override {
        const float target = enabled_ ? 1.0f : 0.0f;
        if (mix_ == target || dry_.empty()) {
            mix_ = target;
            if (enabled_) {
                stage1_.processBlock(samples, count);
                stage2_.processBlock(samples, count);
            }
            return;
        }
        if (enabled_ && mix_ == 0.0f) {
            stage1_.reset();
            stage2_.reset();
        }
        const float start = mix_;
        const float step = (target - start) / static_cast<float>(count);
        for (std::size_t offset = 0; offset < count; offset += dry_.size()) {
            const std::size_t n = std::min(dry_.size(), count - offset);
            float* x = samples + offset;
            std::copy(x, x + n, dry_.begin());
            stage1_.processBlock(x, n);
            stage2_.processBlock(x, n);
            for (std::size_t i = 0; i < n; ++i) {
                const float m = start + step * static_cast<float>(offset + i + 1);
                x[i] = dry_[i] + m * (x[i] - dry_[i]);
            }
        }
        mix_ = target;
    }

    [[nodiscard]] bool processing() const noexcept { return enabled_ || mix_ > 0.0f; }

private:
    float sampleRate_ = 48000.0f;
    float cutoff_ = -1.0f;
    bool enabled_ = true;
    float mix_ = 1.0f; // 0 = dry (bypassed), 1 = filtered
    std::vector<float> dry_;
    Biquad stage1_;
    Biquad stage2_;
};

} // namespace vs
