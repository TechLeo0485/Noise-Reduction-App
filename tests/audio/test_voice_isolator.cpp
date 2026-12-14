#include "audio/VoiceProcessingChain.h"
#include "audio/isolation/VoiceIsolator.h"
#include "settings/Presets.h"

#include "TestUtils.h"

#include <gtest/gtest.h>

#include <atomic>
#include <chrono>
#include <cmath>
#include <thread>
#include <vector>

using namespace vs;

namespace {

constexpr std::size_t kFrame = VoiceIsolator::kFrameSize;

// Identity stand-in for chunk.onnx (see test_voxlock_stream.cpp): the isolated output equals the input, so
// every delivered frame can be checked against the delayed microphone signal.
class IdentityModel final : public voxlock::IChunkModel {
public:
    IdentityModel(int k, std::atomic<int>* failAfter, int sleepMs, int msPerHop = 0, int fixedMs = 0)
        : k_(k), failAfter_(failAfter), sleepMs_(sleepMs), msPerHop_(msPerHop), fixedMs_(fixedMs) {
        for (int i = 0; i < voxlock::kNfft; ++i) {
            const auto w = static_cast<float>(0.5 - 0.5 * std::cos(test::kTwoPi * i / voxlock::kNfft));
            window2_.push_back(w * w);
        }
    }
    [[nodiscard]] int framesPerRun() const noexcept override { return k_; }
    bool run(const float* wav, const float*, const float*, float* frames, float*, float*) noexcept override {
        if (sleepMs_ > 0) {
            std::this_thread::sleep_for(std::chrono::milliseconds(sleepMs_));
        }
        if (msPerHop_ > 0 || fixedMs_ > 0) {
            // Cost that grows with the chunk, like a real CPU (spin: sleep is too coarse on Windows).
            const auto until = std::chrono::steady_clock::now() + std::chrono::milliseconds(msPerHop_ * k_ + fixedMs_);
            while (std::chrono::steady_clock::now() < until) {
            }
        }
        if (failAfter_ != nullptr && failAfter_->fetch_sub(1) <= 0) {
            return false;
        }
        for (int j = 0; j < k_; ++j) {
            for (int i = 0; i < voxlock::kNfft; ++i) {
                frames[j * voxlock::kNfft + i] =
                    window2_[static_cast<std::size_t>(i)] * wav[j * voxlock::kHop + i] / voxlock::kOutputGain;
            }
        }
        return true;
    }

private:
    int k_;
    std::atomic<int>* failAfter_;
    int sleepMs_;
    int msPerHop_;
    int fixedMs_;
    std::vector<float> window2_;
};

VoiceIsolator::ModelFactory identity(std::atomic<int>* failAfter = nullptr, int sleepMs = 0) {
    return [failAfter, sleepMs](int k) { return std::make_unique<IdentityModel>(k, failAfter, sleepMs); };
}

// A model whose every inference takes `ms`, whatever the chunk size: larger chunks are cheaper per second of audio.
VoiceIsolator::ModelFactory fixedCost(int ms) {
    return [ms](int k) { return std::make_unique<IdentityModel>(k, nullptr, 0, 0, ms); };
}

// A model whose inference takes msPerHop per 8 ms hop: larger chunks are no cheaper per second of audio.
VoiceIsolator::ModelFactory slowPerHop(int msPerHop) {
    return [msPerHop](int k) { return std::make_unique<IdentityModel>(k, nullptr, 0, msPerHop); };
}

// Speech-band test signal (well inside the 16 kHz model band).
std::vector<float> testSignal(std::size_t count) {
    std::vector<float> x(count);
    for (std::size_t i = 0; i < count; ++i) {
        const double t = static_cast<double>(i) / 48000.0;
        x[i] = static_cast<float>(0.2 * std::sin(test::kTwoPi * 300.0 * t) + 0.1 * std::sin(test::kTwoPi * 1210.0 * t) +
                                  0.05 * std::sin(test::kTwoPi * 2730.0 * t));
    }
    return x;
}

struct RunResult {
    std::vector<float> out;
    std::vector<IsolationFrameInfo> info;
};

// Feeds frames at roughly real-time pace so the worker thread keeps up.
RunResult run(VoiceIsolator& isolator, const std::vector<float>& x, bool enabled, int pauseMs = 2) {
    RunResult r;
    r.out = x;
    for (std::size_t off = 0; off + kFrame <= x.size(); off += kFrame) {
        IsolationFrameInfo info;
        isolator.process(r.out.data() + off, enabled, info);
        r.info.push_back(info);
        if (pauseMs > 0) {
            std::this_thread::sleep_for(std::chrono::milliseconds(pauseMs));
        }
    }
    return r;
}

// Every frame must be either silence, the input delayed by the reported latency, or a concealed late frame (the
// previous output frame mirrored in time and faded) - never the undelayed microphone.
void expectFailClosed(const std::vector<float>& x, const RunResult& r, std::size_t firstFrame = 0) {
    for (std::size_t f = firstFrame; f < r.info.size(); ++f) {
        const float* y = r.out.data() + f * kFrame;
        if (r.info[f].concealed) {
            ASSERT_GT(f, 0u) << "nothing to conceal with";
            const float* previous = y - kFrame;
            for (std::size_t i = 0; i < kFrame; ++i) {
                const float mirror = previous[kFrame - 1 - i];
                ASSERT_LE(std::fabs(y[i]), std::fabs(mirror) + 1e-6f) << "frame " << f << ": concealment louder than its source";
                ASSERT_GE(y[i] * mirror, 0.0f) << "frame " << f << ": concealment is not the mirrored previous frame";
            }
            continue;
        }
        // Faded in: the first frame after silence, and the frame after dropped backlog (the delay got shorter).
        const bool fadeIn = f == 0 || !r.info[f - 1].delivering ||
                            r.info[f].latencySamples < r.info[f - 1].latencySamples;
        if (!r.info[f].delivering) {
            for (std::size_t i = 0; i < kFrame; ++i) {
                ASSERT_EQ(y[i], 0.0f) << "frame " << f << " not silent while isolation could not deliver";
            }
            continue;
        }
        const auto latency = static_cast<std::size_t>(r.info[f].latencySamples);
        ASSERT_GE(latency, kFrame) << "isolated audio cannot be ahead of the microphone";
        for (std::size_t i = 0; i < kFrame; ++i) {
            const std::size_t src = f * kFrame + i - latency;
            const float gain = fadeIn ? static_cast<float>(i + 1) / static_cast<float>(kFrame) : 1.0f;
            ASSERT_NEAR(y[i], gain * x[src], 0.02f) << "frame " << f << " sample " << i;
        }
    }
}

} // namespace

TEST(VoiceIsolator, DisabledPassesMicrophoneUntouched) {
    VoiceIsolator isolator;
    const std::vector<float> x = testSignal(48000);
    const RunResult r = run(isolator, x, false, 0);
    EXPECT_EQ(r.out, x);
}

TEST(VoiceIsolator, EnabledWithoutModelIsSilent) {
    VoiceIsolator isolator; // never initialised: no runtime, no model, no voice
    const std::vector<float> x = testSignal(48000);
    const RunResult r = run(isolator, x, true, 0);
    for (float v : r.out) {
        ASSERT_EQ(v, 0.0f);
    }
}

TEST(VoiceIsolator, DeliversDelayedIsolatedVoiceUnderLatencyTarget) {
    VoiceIsolator isolator;
    isolator.initializeWithModel(identity(), 2);
    const std::vector<float> x = testSignal(48000 * 2);
    const RunResult r = run(isolator, x, true);
    expectFailClosed(x, r);
    std::size_t delivered = 0;
    for (const auto& i : r.info) {
        if (i.delivering) {
            ++delivered;
            EXPECT_LT(i.latencySamples, 4800) << "added latency must stay below 100 ms";
        }
    }
    EXPECT_GT(delivered, r.info.size() / 2);
    EXPECT_GT(isolator.metrics().isolatedFrames.load(), 0u);
}

TEST(VoiceIsolator, DelayStaysWithinWhatTheChunkNeeds) {
    VoiceIsolator isolator;
    isolator.setMaxLatencyMs(55.0);
    EXPECT_NEAR(isolator.maxLatencyMs(), 55.0, 0.1);
    // A worker that is sometimes late (12 ms per 16 ms chunk, frames fed in bursts) grows the cushion. The limit
    // (55 ms) is below what 16 ms chunks need (~85 ms): the delay may grow to that, but never further - and audio is
    // not dropped over and over to hold an impossible limit.
    isolator.initializeWithModel(identity(nullptr, 12), 2);
    const std::vector<float> x = testSignal(48000 * 3);
    const RunResult r = run(isolator, x, true, 1);
    std::size_t delivered = 0;
    for (const auto& i : r.info) {
        if (i.delivering) {
            ++delivered;
            ASSERT_LE(i.latencySamples, 90 * 48) << "the isolated voice fell further behind than its chunk needs";
        }
    }
    EXPECT_GT(delivered, r.info.size() / 3);
}

TEST(VoiceIsolator, DoesNotRaiseTheChunkBeyondWhatFitsTheDelayLimit) {
    // Like a slow CPU: 15 ms per 8 ms hop at every chunk size, so larger chunks only add delay. Before, the monitor
    // kept raising the chunk (to 48 ms) whose real delay no longer fitted the limit, and the latency cap then dropped
    // audio constantly. Now it stops at the largest chunk whose delay, inference included, fits.
    VoiceIsolator isolator;
    isolator.setMaxLatencyMs(120.0);
    isolator.initializeWithModel(slowPerHop(15), 2);
    const std::vector<float> x = testSignal(48000 * 6);
    const RunResult r = run(isolator, x, true, 10);
    expectFailClosed(x, r);
    const IsolationStatus st = isolator.status();
    EXPECT_LE(st.framesPerRun, 3) << "a chunk whose delay does not fit the limit was chosen";
    EXPECT_FALSE(st.light);
    EXPECT_EQ(st.state, IsolationState::Ready);
}

TEST(VoiceIsolator, DelayLimitIsClampedToASaneRange) {
    VoiceIsolator isolator;
    isolator.setMaxLatencyMs(5.0);
    EXPECT_NEAR(isolator.maxLatencyMs(), 50.0, 0.1);
    isolator.setMaxLatencyMs(900.0);
    EXPECT_NEAR(isolator.maxLatencyMs(), 250.0, 0.1);
}

TEST(VoiceIsolator, InferenceFailureMutesInsteadOfPassingMicrophone) {
    std::atomic<int> failAfter{30};
    VoiceIsolator isolator;
    isolator.initializeWithModel(identity(&failAfter), 2);
    const std::vector<float> x = testSignal(48000 * 2);
    const RunResult r = run(isolator, x, true);
    expectFailClosed(x, r);
    EXPECT_GT(isolator.metrics().modelFailures.load(), 0u);
    // After the model breaks for good, the output stays silent.
    for (std::size_t i = r.out.size() - 48000 / 2; i < r.out.size(); ++i) {
        ASSERT_EQ(r.out[i], 0.0f);
    }
}

TEST(VoiceIsolator, SlowWorkerInsertsSilenceNotMicrophone) {
    VoiceIsolator isolator;
    isolator.initializeWithModel(identity(nullptr, 25), 2); // 25 ms per 16 ms chunk: cannot keep up
    const std::vector<float> x = testSignal(48000);
    const RunResult r = run(isolator, x, true, 5);
    expectFailClosed(x, r);
}

TEST(VoiceIsolator, DeletingTheVoiceSilencesOutput) {
    VoiceIsolator isolator;
    isolator.initializeWithModel(identity(), 2);
    const std::vector<float> x = testSignal(48000);
    run(isolator, x, true);
    isolator.deleteEnrollment();
    isolator.waitIdle();
    EXPECT_EQ(isolator.state(), IsolationState::NeedsEnrollment);
    const RunResult r = run(isolator, x, true);
    for (std::size_t i = 2 * kFrame; i < r.out.size(); ++i) { // the switch takes effect within a frame or two
        ASSERT_EQ(r.out[i], 0.0f);
    }
}

TEST(VoiceIsolator, SwitchingOnFadesMicrophoneOutWithinTwoMilliseconds) {
    VoiceIsolator isolator;
    isolator.initializeWithModel(identity(), 2);
    const std::vector<float> x = testSignal(48000);
    run(isolator, x, false, 0);
    std::vector<float> frame(x.begin(), x.begin() + kFrame);
    IsolationFrameInfo info;
    isolator.process(frame.data(), true, info);
    EXPECT_FALSE(info.delivering);
    for (std::size_t i = 96; i < kFrame; ++i) {
        ASSERT_EQ(frame[i], 0.0f);
    }
}

TEST(VoiceIsolator, ChainRunsIsolationBeforeSuppression) {
    VoiceProcessingChain chain;
    chain.isolator().initializeWithModel(identity(), 2);
    EngineParameters p;
    p.set(ParamId::IsolationEnabled, 1.0f);
    std::vector<float> x = testSignal(48000);
    FrameDiagnostics d;
    bool delivered = false;
    for (std::size_t off = 0; off + kFrame <= x.size(); off += kFrame) {
        chain.process(x.data() + off, p, d);
        delivered = delivered || d.isolationDelivering;
        EXPECT_TRUE(d.isolationEnabled);
        if (d.isolationDelivering) {
            EXPECT_GE(d.algorithmicLatencySamples, d.isolationLatencySamples);
        }
        std::this_thread::sleep_for(std::chrono::milliseconds(2));
    }
    EXPECT_TRUE(delivered);
}

TEST(VoiceIsolator, RecordingCapturesFramesAndResamplesTo16k) {
    VoiceIsolator isolator;
    ASSERT_TRUE(isolator.startRecording(3.0));
    const std::vector<float> x = test::sine(500.0, 48000.0, 48000 * 3 + kFrame, 0.3f);
    run(isolator, x, false, 0);
    ASSERT_EQ(isolator.recordingState(), VoiceIsolator::RecordingState::Ready);
    const std::vector<float> y = isolator.takeRecording16k();
    EXPECT_NEAR(static_cast<double>(y.size()), 16000.0 * 3, 4.0);
    EXPECT_NEAR(test::rmsOf(y, 1000), 0.3 / std::sqrt(2.0), 0.01);
    EXPECT_EQ(isolator.recordingState(), VoiceIsolator::RecordingState::Idle);
}

TEST(VoiceIsolator, LongRecordingRunsUntilStopped) {
    // Longer than the old 20 s cap and the 5 s ring: only works because pumpRecording() drains as it goes.
    VoiceIsolator isolator;
    ASSERT_TRUE(isolator.startRecording());
    std::vector<float> frame(kFrame);
    for (int f = 0; f < 100 * 45; ++f) { // 45 s
        const std::vector<float> x = test::sine(500.0, 48000.0, kFrame, 0.3f);
        frame = x;
        IsolationFrameInfo info;
        isolator.process(frame.data(), false, info);
        if (f % 10 == 0) {
            isolator.pumpRecording();
        }
    }
    EXPECT_EQ(isolator.recordingState(), VoiceIsolator::RecordingState::Recording);
    EXPECT_NEAR(isolator.recordingSeconds(), 45.0, 0.01);
    isolator.stopRecording();
    ASSERT_EQ(isolator.recordingState(), VoiceIsolator::RecordingState::Ready);
    const std::vector<float> y = isolator.takeRecording16k();
    EXPECT_NEAR(static_cast<double>(y.size()), 16000.0 * 45, 4.0);
    EXPECT_EQ(isolator.recordingDropped(), 0u);
    EXPECT_EQ(isolator.recordingState(), VoiceIsolator::RecordingState::Idle);
}

TEST(Parameters, IsolationIsOffByDefaultAndNotPresetScoped) {
    EngineParameters p;
    EXPECT_FALSE(p.getBool(ParamId::IsolationEnabled));
    EXPECT_EQ(std::string(paramSpec(ParamId::IsolationEnabled).key), "isolationEnabled");
    // Applying a preset must never switch strict isolation off behind the user's back.
    p.set(ParamId::IsolationEnabled, 1.0f);
    for (const Preset& preset : builtInPresets()) {
        applyPreset(preset, p);
        EXPECT_TRUE(p.getBool(ParamId::IsolationEnabled)) << preset.name;
    }
}

TEST(VoiceIsolator, RaisesChunkSizeWhenTheCpuFallsBehind) {
    VoiceIsolator isolator;
    isolator.initializeWithModel(identity(nullptr, 25), 2); // 25 ms per call: too slow for 16 ms chunks
    const std::vector<float> x = testSignal(48000 * 6);
    const RunResult r = run(isolator, x, true, 10);
    expectFailClosed(x, r);
    const IsolationStatus st = isolator.status();
    EXPECT_GE(st.framesPerRun, 3) << "the monitor should have switched to larger chunks";
    EXPECT_GE(st.adaptations, 1);
    EXPECT_EQ(st.state, IsolationState::Ready);
}

TEST(VoiceIsolator, LateChunksAreConcealedBrieflyFromIsolatedAudioOnly) {
    VoiceIsolator isolator;
    isolator.initializeWithModel(identity(nullptr, 25), 2); // too slow for 16 ms chunks: late chunks
    const std::vector<float> x = testSignal(48000 * 4);
    const RunResult r = run(isolator, x, true, 10);
    expectFailClosed(x, r); // concealed frames are the mirrored previous output, never the microphone
    int run = 0;
    int longest = 0;
    std::size_t concealed = 0;
    for (const auto& i : r.info) {
        run = i.concealed ? run + 1 : 0;
        longest = std::max(longest, run);
        concealed += i.concealed ? 1 : 0;
    }
    EXPECT_GT(concealed, 0u) << "late chunks should be concealed instead of left silent";
    EXPECT_LE(longest, 2) << "concealment must fade to silence within 20 ms";
    EXPECT_EQ(isolator.metrics().concealedFrames.load(), concealed);
}

TEST(VoiceIsolator, RaisesTheChunkBeforeChunksAreLate) {
    // 13 ms per inference: 81 % of 16 ms chunks - it keeps up, but with no room for anything else on the computer.
    // The monitor moves to a larger chunk before chunks are late (at a pause, or after at most 15 s).
    VoiceIsolator isolator;
    isolator.initializeWithModel(fixedCost(13), 2);
    std::vector<float> x = testSignal(48000 * 8);
    for (std::size_t i = 0; i < x.size(); ++i) {
        if ((i / 48000) % 2 == 1 && (i % 48000) < 24000) {
            x[i] = 0.0f; // half-second pauses in which the switch can happen unheard
        }
    }
    const RunResult r = run(isolator, x, true, 10);
    expectFailClosed(x, r);
    const IsolationStatus st = isolator.status();
    EXPECT_GE(st.framesPerRun, 3) << "a chunk at 81 % load should be raised before it falls behind";
    EXPECT_GE(st.adaptations, 1);
}

// Like a computer whose memory is busy (a browser with video, a game): 23 ms per 32 ms chunk, and about every 0.8 s
// three chunks in a row take 40 ms (measured in a user's log: p50 23-29 ms, p99 33-45 ms per 32 ms chunk).
class BusyComputerModel final : public voxlock::IChunkModel {
public:
    explicit BusyComputerModel(int k) : inner_(k, nullptr, 0) {}
    [[nodiscard]] int framesPerRun() const noexcept override { return inner_.framesPerRun(); }
    bool run(const float* wav, const float* h, const float* c, float* frames, float* ho, float* co) noexcept override {
        const int ms = (calls_++ % 25) >= 22 ? 40 : 23;
        const auto until = std::chrono::steady_clock::now() + std::chrono::milliseconds(ms);
        while (std::chrono::steady_clock::now() < until) {
        }
        return inner_.run(wav, h, c, frames, ho, co);
    }

private:
    IdentityModel inner_;
    int calls_ = 0;
};

struct GapCount {
    std::size_t silent = 0;     // frames of silence after the voice started (gaps)
    std::uint64_t dropped = 0;  // times queued voice was dropped to hold the delay limit (cut words)
    std::uint64_t droppedLater = 0; // ... in the second half, once the monitor has reacted
    std::size_t silentLater = 0;
    int maxLatencyMs = 0;
};

// Feeds `seconds` of signal at the capture thread's pace: one 10 ms frame every 10 ms.
GapCount runBusy(bool busyDelayAllowed, double seconds) {
    VoiceIsolator isolator;
    isolator.setMaxLatencyMs(105.0); // what the budget leaves with voice character and an output device
    isolator.setBusyDelayAllowed(busyDelayAllowed);
    isolator.initializeWithModel([](int k) { return std::make_unique<BusyComputerModel>(k); }, 4);
    const std::vector<float> x = testSignal(static_cast<std::size_t>(48000 * seconds));
    std::vector<float> frame(kFrame);
    GapCount g;
    bool started = false;
    const auto start = std::chrono::steady_clock::now();
    for (std::size_t f = 0; (f + 1) * kFrame <= x.size(); ++f) {
        const auto due = start + std::chrono::microseconds(10000 * static_cast<long long>(f));
        std::this_thread::sleep_until(due - std::chrono::milliseconds(2));
        while (std::chrono::steady_clock::now() < due) {
        }
        std::copy(x.begin() + static_cast<std::ptrdiff_t>(f * kFrame), x.begin() + static_cast<std::ptrdiff_t>((f + 1) * kFrame),
                  frame.begin());
        IsolationFrameInfo info;
        isolator.process(frame.data(), true, info);
        started = started || info.delivering;
        const bool later = 2 * (f + 1) * kFrame > x.size();
        if (later && 2 * f * kFrame <= x.size()) {
            g.droppedLater = isolator.metrics().latencyCaps.load(); // drops so far (first half)
        }
        if (started && !info.delivering && !info.concealed) {
            ++g.silent;
            g.silentLater += later ? 1 : 0;
        }
        if (info.delivering) {
            g.maxLatencyMs = std::max(g.maxLatencyMs, info.latencySamples / 48);
        }
    }
    g.dropped = isolator.metrics().latencyCaps.load();
    g.droppedLater = g.dropped - g.droppedLater;
    return g;
}

TEST(VoiceIsolator, BusyComputerGetsMoreDelayInsteadOfGaps) {
    const GapCount before = runBusy(false, 12.0);
    const GapCount after = runBusy(true, 12.0);
    for (const auto& [name, g] : {std::pair{"without the allowance", before}, std::pair{"with the allowance   ", after}}) {
        std::printf("%s: %zu silent frames, %llu drops (second half: %zu silent, %llu drops), delay up to %d ms\n", name,
                    g.silent, static_cast<unsigned long long>(g.dropped), g.silentLater,
                    static_cast<unsigned long long>(g.droppedLater), g.maxLatencyMs);
    }
    // The scenario cuts the voice without the allowance (audio dropped again and again) ...
    EXPECT_GE(before.droppedLater, 5u);
    // ... and with it, once the monitor has reacted (within a few seconds), nothing is cut any more.
    EXPECT_LE(after.droppedLater + after.silentLater, 1u);
    EXPECT_LT(after.dropped, before.dropped);
    EXPECT_LE(after.maxLatencyMs, 105 + 60 + 40) << "the extra delay is bounded";
}

TEST(VoiceIsolator, NeverSwitchesToLightIsolationByItself) {
    VoiceIsolator isolator;
    isolator.setMaxLatencyMs(50.0); // no larger chunk fits: the monitor cannot adapt
    isolator.initializeWithModel(identity(nullptr, 25), 2);
    const std::vector<float> x = testSignal(48000 * 6);
    const RunResult r = run(isolator, x, true, 10);
    expectFailClosed(x, r);
    const IsolationStatus st = isolator.status();
    EXPECT_FALSE(st.light) << "a busy computer must not swap the selected model for light isolation";
    EXPECT_FALSE(st.lightFallback);
    EXPECT_EQ(st.framesPerRun, 2);
    EXPECT_EQ(st.state, IsolationState::Ready);
}

TEST(VoiceIsolator, PersistentInferenceFailureEndsInErrorStateAndStaysSilent) {
    std::atomic<int> failAfter{0};
    VoiceIsolator isolator;
    isolator.initializeWithModel(identity(&failAfter), 2);
    const std::vector<float> x = testSignal(48000 * 4);
    const RunResult r = run(isolator, x, true, 10);
    for (float v : r.out) {
        ASSERT_EQ(v, 0.0f);
    }
    EXPECT_EQ(isolator.state(), IsolationState::Error);
    EXPECT_NE(isolator.status().message.find("keeps failing"), std::string::npos);
}

TEST(VoiceIsolator, RemembersTheEnrollmentMicrophone) {
    VoiceIsolator isolator;
    isolator.initializeWithModel(identity(), 2);
    std::vector<float> speech = test::whiteNoise(16000 * 5, 0.1f);
    for (std::size_t i = 0; i < speech.size(); ++i) {
        if ((i / 2400) % 3 == 2) {
            speech[i] *= 0.01f;
        }
    }
    isolator.enroll(speech, "Microphone (USB Audio Device)");
    isolator.waitIdle();
    EXPECT_EQ(isolator.status().enrolledMicrophone, "Microphone (USB Audio Device)");
    isolator.deleteEnrollment();
    isolator.waitIdle();
    EXPECT_TRUE(isolator.status().enrolledMicrophone.empty());
}
