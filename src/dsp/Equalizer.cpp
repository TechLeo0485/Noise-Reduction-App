#include "dsp/Equalizer.h"

#include "core/Parameters.h"

#include <algorithm>
#include <cmath>

namespace vs {

void Equalizer::prepare(float sampleRate, std::size_t maxBlockSize) {
    sampleRate_ = sampleRate;
    dry_.assign(std::max<std::size_t>(maxBlockSize, 1), 0.0f);
    for (std::size_t b = 0; b < BandCount; ++b) {
        const float g = gainsDb_[b];
        gainsDb_[b] = 1000.0f; // force recompute
        setBandGain(static_cast<Band>(b), g);
    }
    reset();
}

void Equalizer::reset() noexcept {
    for (auto& f : filters_) {
        f.reset();
    }
    mix_ = enabled_ ? 1.0f : 0.0f;
}

void Equalizer::setBandGain(Band band, float gainDb) noexcept {
    if (gainsDb_[band] == gainDb) {
        return;
    }
    gainsDb_[band] = gainDb;
    const bool wasActive = active_[band];
    active_[band] = std::fabs(gainDb) > kBypassThresholdDb;
    if (active_[band] && !wasActive) {
        filters_[band].reset();
    }

    BiquadCoeffs c;
    switch (band) {
    case Bass: c = designLowShelf(sampleRate_, 120.0f, gainDb); break;
    case Warmth: c = designPeaking(sampleRate_, 250.0f, 0.9f, gainDb); break;
    case Mid: c = designPeaking(sampleRate_, 1000.0f, 0.8f, gainDb); break;
    case Clarity: c = designPeaking(sampleRate_, 3500.0f, 1.0f, gainDb); break;
    case Treble: c = designHighShelf(sampleRate_, 7000.0f, gainDb); break;
    default: break;
    }
    filters_[band].setCoeffs(c);
}

void Equalizer::updateParameters(const EngineParameters& p) noexcept {
    enabled_ = equalizerActive(p);
    setBandGain(Bass, p.get(ParamId::BassDb));
    setBandGain(Warmth, p.get(ParamId::WarmthDb));
    setBandGain(Mid, p.get(ParamId::MidDb));
    setBandGain(Clarity, p.get(ParamId::ClarityDb));
    setBandGain(Treble, p.get(ParamId::TrebleDb));
}

bool Equalizer::processing() const noexcept {
    if (!enabled_ && mix_ == 0.0f) {
        return false;
    }
    for (bool a : active_) {
        if (a) {
            return true;
        }
    }
    return false;
}

void Equalizer::runBands(float* samples, std::size_t count) noexcept {
    for (std::size_t b = 0; b < BandCount; ++b) {
        if (active_[b]) {
            filters_[b].processBlock(samples, count);
        }
    }
}

void Equalizer::process(float* samples, std::size_t count) noexcept {
    const float target = enabled_ ? 1.0f : 0.0f;
    if (mix_ == target) {
        if (enabled_) {
            runBands(samples, count);
        }
        return; // off: no filter runs at all (true bypass)
    }
    if (dry_.empty()) { // not prepared: switch without a fade
        mix_ = target;
        if (enabled_) {
            runBands(samples, count);
        }
        return;
    }
    if (enabled_ && mix_ == 0.0f) {
        // Back on after a bypass: the filters hold the state of when they last ran. Start them from rest.
        for (auto& f : filters_) {
            f.reset();
        }
    }
    // One-block linear crossfade between the dry and the equalized signal (no click on the switch).
    for (std::size_t offset = 0; offset < count; offset += dry_.size()) {
        const std::size_t n = std::min(dry_.size(), count - offset);
        float* x = samples + offset;
        std::copy(x, x + n, dry_.begin());
        runBands(x, n);
        const float start = mix_;
        const float step = (target - start) / static_cast<float>(count);
        for (std::size_t i = 0; i < n; ++i) {
            const float m = start + step * static_cast<float>(offset + i + 1);
            x[i] = dry_[i] + m * (x[i] - dry_[i]);
        }
    }
    mix_ = target;
}

float Equalizer::magnitudeAt(float frequency) const noexcept {
    float m = 1.0f;
    for (std::size_t b = 0; b < BandCount; ++b) {
        if (active_[b]) {
            m *= filters_[b].magnitudeAt(sampleRate_, frequency);
        }
    }
    return m;
}

} // namespace vs
