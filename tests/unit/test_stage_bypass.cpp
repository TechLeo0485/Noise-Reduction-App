// Stage and feature switches: a switched-off processor is a true bypass (no work, output == input), switching is
// click-free (a crossfade, never a step) and the settings survive. Also the chain's report of what actually ran.
#include "audio/VoiceProcessingChain.h"
#include "core/Parameters.h"
#include "dsp/ClickSuppressor.h"
#include "dsp/Equalizer.h"
#include "dsp/Limiter.h"

#include "TestUtils.h"

#include <gtest/gtest.h>

#include <algorithm>
#include <cmath>
#include <vector>

using namespace vs;

namespace {
constexpr float kRate = 48000.0f;
constexpr std::size_t kBlock = 480;

// Largest sample-to-sample step: a hard switch between two different signals shows up as a jump far above what
// a smooth signal of this level and frequency can do.
float maxStep(const std::vector<float>& x, std::size_t begin, std::size_t end) {
    float m = 0.0f;
    for (std::size_t i = std::max<std::size_t>(begin, 1); i < end && i < x.size(); ++i) {
        m = std::max(m, std::fabs(x[i] - x[i - 1]));
    }
    return m;
}

template <typename Processor>
void runBlocks(Processor& p, std::vector<float>& x, std::size_t firstBlock, std::size_t blocks) {
    for (std::size_t b = firstBlock; b < firstBlock + blocks; ++b) {
        p.process(x.data() + b * kBlock, kBlock);
    }
}

void boostedEq(EngineParameters& p) {
    p.resetToDefaults();
    p.set(ParamId::EffectsEnabled, 1);
    p.set(ParamId::EqEnabled, 1);
    p.set(ParamId::BassDb, 9.0f);
    p.set(ParamId::TrebleDb, -9.0f);
}
} // namespace

TEST(StageBypass, EqualizerOffIsExactPassthroughAndKeepsItsSettings) {
    Equalizer eq;
    eq.prepare(kRate, kBlock);
    EngineParameters p;
    boostedEq(p);
    eq.updateParameters(p);
    auto x = test::sine(150.0, kRate, 20 * kBlock, 0.3f);
    const auto input = x;
    runBlocks(eq, x, 0, 6);
    EXPECT_TRUE(eq.processing());
    EXPECT_GT(test::rmsOf(x, 5 * kBlock, 6 * kBlock), test::rmsOf(input, 5 * kBlock, 6 * kBlock) * 1.2); // bass boost

    // Stage switch off: one crossfade block, then nothing runs and the output is the input, bit for bit.
    p.set(ParamId::EffectsEnabled, 0);
    eq.updateParameters(p);
    runBlocks(eq, x, 6, 1);
    EXPECT_FALSE(eq.processing());
    runBlocks(eq, x, 7, 6);
    for (std::size_t i = 7 * kBlock; i < 13 * kBlock; ++i) {
        ASSERT_EQ(x[i], input[i]) << i;
    }
    // The band settings were not touched: back on, the boost returns.
    EXPECT_FLOAT_EQ(p.get(ParamId::BassDb), 9.0f);
    p.set(ParamId::EffectsEnabled, 1);
    eq.updateParameters(p);
    runBlocks(eq, x, 13, 7);
    EXPECT_TRUE(eq.processing());
    EXPECT_GT(test::rmsOf(x, 18 * kBlock, 20 * kBlock), test::rmsOf(input, 18 * kBlock, 20 * kBlock) * 1.2);
}

TEST(StageBypass, EqualizerSwitchIsAFadeNotAStep) {
    Equalizer eq;
    eq.prepare(kRate, kBlock);
    EngineParameters p;
    boostedEq(p);
    eq.updateParameters(p);
    auto x = test::sine(150.0, kRate, 12 * kBlock, 0.3f);
    runBlocks(eq, x, 0, 6);
    const float steady = maxStep(x, 3 * kBlock, 6 * kBlock);
    p.set(ParamId::EqEnabled, 0); // the feature switch alone also bypasses
    eq.updateParameters(p);
    runBlocks(eq, x, 6, 6);
    EXPECT_FALSE(eq.processing());
    // Around the switch the signal moves no faster than the louder of the two paths does on its own.
    EXPECT_LT(maxStep(x, 6 * kBlock - 8, 7 * kBlock + 8), steady * 1.1f);
}

TEST(StageBypass, ClickRemoverIdlesWhenOffAndPrimesBeforeFadingIn) {
    ClickSuppressor c;
    c.prepare(kRate, kBlock);
    c.setEnabled(false);
    auto x = test::sine(220.0, kRate, 30 * kBlock, 0.3f);
    const auto input = x;

    runBlocks(c, x, 0, 4);
    EXPECT_FALSE(c.processing()); // off from the start: no analysis at all
    for (std::size_t i = 0; i < 4 * kBlock; ++i) {
        ASSERT_EQ(x[i], input[i]) << i;
    }

    // On again: the dry input continues while the look-ahead fills, then a crossfade to the delayed path.
    c.setEnabled(true);
    runBlocks(c, x, 4, 16);
    EXPECT_TRUE(c.processing());
    const int primingBlocks = (ClickSuppressor::kLatencySamples + static_cast<int>(kBlock) - 1) / static_cast<int>(kBlock);
    for (std::size_t i = 4 * kBlock; i < (4 + static_cast<std::size_t>(primingBlocks)) * kBlock; ++i) {
        ASSERT_EQ(x[i], input[i]) << "priming must output the dry input, sample " << i;
    }
    const float steady = maxStep(input, 0, 4 * kBlock);
    EXPECT_LT(maxStep(x, 4 * kBlock, 20 * kBlock), steady * 1.6f) << "switching on must not click";

    // Off: one crossfade back to dry, then idle again with exact passthrough.
    c.setEnabled(false);
    runBlocks(c, x, 20, 2);
    runBlocks(c, x, 22, 1);
    EXPECT_FALSE(c.processing());
    runBlocks(c, x, 23, 7);
    for (std::size_t i = 23 * kBlock; i < 30 * kBlock; ++i) {
        ASSERT_EQ(x[i], input[i]) << i;
    }
    EXPECT_LT(maxStep(x, 20 * kBlock, 23 * kBlock), steady * 1.6f) << "switching off must not click";
}

TEST(StageBypass, LimiterSwitchedOffMidReductionReleasesInsteadOfJumping) {
    Limiter l;
    l.prepare(kRate, kBlock);
    EngineParameters p;
    p.resetToDefaults();
    p.set(ParamId::LimiterEnabled, 1);
    p.set(ParamId::LimiterCeilingDb, -12.0f);
    p.set(ParamId::LimiterReleaseMs, 100.0f);
    l.updateParameters(p);
    auto x = test::sine(200.0, kRate, 60 * kBlock, 0.9f);
    const auto input = x;
    runBlocks(l, x, 0, 4); // limiting a signal 11 dB over the ceiling
    EXPECT_TRUE(l.processing());

    p.set(ParamId::LimiterEnabled, 0);
    l.updateParameters(p);
    runBlocks(l, x, 4, 56);
    // The first block after the switch is still turned down (released, not dropped)...
    EXPECT_LT(test::rmsOf(x, 4 * kBlock, 5 * kBlock), test::rmsOf(input, 4 * kBlock, 5 * kBlock) * 0.6);
    // ...and once released, the limiter is a true bypass.
    EXPECT_FALSE(l.processing());
    for (std::size_t i = 55 * kBlock; i < 60 * kBlock; ++i) {
        ASSERT_EQ(x[i], input[i]) << i;
    }
}

namespace {
constexpr std::size_t kFrame = VoiceProcessingChain::kFrameSize;

std::uint32_t runChain(VoiceProcessingChain& chain, const EngineParameters& p, std::vector<float>& x,
                       FrameDiagnostics& last) {
    std::uint32_t any = 0;
    for (std::size_t off = 0; off + kFrame <= x.size(); off += kFrame) {
        chain.process(x.data() + off, p, last);
        any |= last.activeStages;
    }
    return any;
}

// Every optional processor switched on, DSP suppression (no model needed), no voice character.
void everythingOn(EngineParameters& p) {
    p.resetToDefaults();
    p.set(ParamId::NoiseRemovalEnabled, 1);
    p.set(ParamId::SuppressionEnabled, 1);
    p.set(ParamId::SuppressionMode, 0); // DSP
    p.set(ParamId::GateEnabled, 1);
    p.set(ParamId::HighPassEnabled, 1);
    p.set(ParamId::StabilizerEnabled, 1);
    p.set(ParamId::EffectsEnabled, 1);
    p.set(ParamId::EqEnabled, 1);
    p.set(ParamId::BassDb, 3.0f);
    p.set(ParamId::CompressorEnabled, 1);
    p.set(ParamId::LimiterEnabled, 1);
    p.set(ParamId::IsolationEnabled, 0);
    p.set(ParamId::PitchEnabled, 0);
}
} // namespace

TEST(StageBypass, ChainReportsTheStagesThatRan) {
    VoiceProcessingChain chain;
    EngineParameters p;
    everythingOn(p);
    auto x = test::sine(300.0, kRate, 100 * kFrame, 0.2f);
    FrameDiagnostics d;
    const std::uint32_t ran = runChain(chain, p, x, d);
    for (std::uint32_t bit : {ChainStage::HighPass, ChainStage::Suppressor, ChainStage::Gate, ChainStage::Stabilizer,
                              ChainStage::Equalizer, ChainStage::Compressor, ChainStage::Limiter}) {
        EXPECT_NE(ran & bit, 0u) << "bit " << bit;
    }
    EXPECT_EQ(ran & (ChainStage::Isolation | ChainStage::Pitch | ChainStage::ClickRemoval), 0u);
}

TEST(StageBypass, StageSwitchesBypassTheirProcessorsAndKeepTheirSettings) {
    VoiceProcessingChain chain;
    EngineParameters p;
    everythingOn(p);
    auto warm = test::sine(300.0, kRate, 50 * kFrame, 0.2f);
    FrameDiagnostics d;
    runChain(chain, p, warm, d);

    // Noise removal and voice effects off at stage level: their feature switches stay on.
    p.set(ParamId::NoiseRemovalEnabled, 0);
    p.set(ParamId::EffectsEnabled, 0);
    auto x = test::sine(300.0, kRate, 50 * kFrame, 0.2f);
    runChain(chain, p, x, d); // includes the switch-over frames
    x = test::sine(300.0, kRate, 20 * kFrame, 0.2f);
    const std::uint32_t ran = runChain(chain, p, x, d);
    EXPECT_EQ(ran & (ChainStage::Suppressor | ChainStage::Gate | ChainStage::Equalizer | ChainStage::Compressor), 0u);
    EXPECT_NE(ran & ChainStage::Stabilizer, 0u);
    EXPECT_EQ(d.suppressorLatencySamples, 0);
    EXPECT_TRUE(p.getBool(ParamId::SuppressionEnabled));
    EXPECT_TRUE(p.getBool(ParamId::GateEnabled));
    EXPECT_TRUE(p.getBool(ParamId::CompressorEnabled));
    EXPECT_TRUE(p.getBool(ParamId::EqEnabled));
}

TEST(StageBypass, MinimalChainIsAPassthrough) {
    VoiceProcessingChain chain;
    EngineParameters p;
    everythingOn(p);
    p.set(ParamId::NoiseRemovalEnabled, 0);
    p.set(ParamId::EffectsEnabled, 0);
    p.set(ParamId::StabilizerEnabled, 0);
    p.set(ParamId::HighPassEnabled, 0);
    p.set(ParamId::ClickRemovalEnabled, 0);
    p.set(ParamId::LimiterEnabled, 0);
    auto x = test::sine(300.0, kRate, 40 * kFrame, 0.2f);
    FrameDiagnostics d;
    runChain(chain, p, x, d); // settle
    x = test::sine(300.0, kRate, 20 * kFrame, 0.2f);
    const auto input = x;
    const std::uint32_t ran = runChain(chain, p, x, d);
    EXPECT_EQ(ran, 0u);
    EXPECT_EQ(d.algorithmicLatencySamples, 0);
    for (std::size_t i = 0; i < x.size(); ++i) {
        ASSERT_NEAR(x[i], input[i], 1e-6f) << i;
    }
}
