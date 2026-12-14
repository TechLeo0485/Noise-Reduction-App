#pragma once

#include "audio/wasapi/WasapiCommon.h"
#include "core/Parameters.h"

#include <map>
#include <string>
#include <utility>
#include <vector>

namespace vs {

using ParamValues = std::vector<std::pair<ParamId, float>>;

struct Preset {
    std::string name;
    std::string description;
    ParamValues values; // overrides on top of defaults for preset-scoped parameters
};

// Parameters a preset controls. Microphone gain, master mute, monitor volume, strict voice isolation
// and the voice character are per-user values and are deliberately left untouched when switching presets.
[[nodiscard]] bool isPresetScoped(ParamId id) noexcept;

[[nodiscard]] constexpr bool isVoiceCharacterParam(ParamId id) noexcept {
    return id == ParamId::PitchEnabled || id == ParamId::PitchSemitones || id == ParamId::PitchBodySt ||
           id == ParamId::PitchPresenceDb;
}

// A ready-made voice character ("look"): depth, body and presence. Applied on top of any preset.
struct VoiceLook {
    const char* key;
    const char* label;
    const char* description;
    float depthSt;
    float bodySt;
    float presenceDb;
};

// "natural" first (character off); the others switch it on.
[[nodiscard]] const std::vector<VoiceLook>& voiceLooks();
// Sets the voice-character parameters to the look (Natural switches the character off).
void applyVoiceLook(const VoiceLook& look, EngineParameters& params);
// The look the current values match, or nullptr (custom).
[[nodiscard]] const VoiceLook* matchVoiceLook(const EngineParameters& params);

// The three voice-character values (depth, body, presence). All zero is the natural voice.
struct VoiceValues {
    float depthSt = 0.0f;
    float bodySt = 0.0f;
    float presenceDb = 0.0f;
    [[nodiscard]] bool natural() const noexcept;
    [[nodiscard]] bool matches(const VoiceValues& other) const noexcept;
};
// A voice the user saved under their own name (shown after the built-in looks).
struct CustomVoice {
    std::string name;
    VoiceValues values;
};
inline constexpr std::size_t kMaxCustomVoices = 24;
inline constexpr std::size_t kMaxCustomVoiceName = 32;

[[nodiscard]] VoiceValues voiceValues(const VoiceLook& look) noexcept;
// The current voice-character values (all zero while the character is off).
[[nodiscard]] VoiceValues currentVoiceValues(const EngineParameters& params);
// Sets the voice character to `values` (clamped); all zero switches it off (no delay added).
void applyVoiceValues(const VoiceValues& values, EngineParameters& params);

[[nodiscard]] const std::vector<Preset>& builtInPresets();
[[nodiscard]] const Preset* findBuiltInPreset(const std::string& name);

// Resets preset-scoped parameters to defaults, then applies the preset's values.
void applyPreset(const Preset& preset, EngineParameters& params);

// Captures the current preset-scoped values (used to save a custom preset).
[[nodiscard]] std::map<std::string, float> capturePresetValues(const EngineParameters& params);
void applyPresetValues(const std::map<std::string, float>& values, EngineParameters& params);

// Performance profiles decide how much work VoiceStudio does (buffers, which stages run, which noise engine), never
// how the voice sounds: that is the voice preset (Preset), the voice character (VoiceLook) and the stage settings.
// A profile only sets the switches and engine choices listed in its values; every other setting is untouched.
enum class PerformanceMode : int {
    Minimal = 0,         // routing only: every optional stage off
    LowResource = 1,     // DSP noise removal, no voice effects
    Balanced = 2,        // RNNoise, stabilizer and voice effects (default)
    MaximumQuality = 3,  // like Balanced with a larger safety buffer
    UltraLowLatency = 4, // smallest device buffers; no added-delay extras (click remover)
    Custom = 5,          // the user's own combination (set automatically when a profile setting is changed)
};

struct PerformanceProfile {
    PerformanceMode mode;
    const char* key;
    const char* label;
    const char* description;
    BufferMode bufferMode;
    double outputTargetMs;
    ParamValues values;
    // The profile is meant to run without voice isolation. Isolation is a privacy setting, so it is never switched
    // off silently: the UI asks first (EngineController::setPerformanceMode()).
    bool disablesIsolation = false;
};

[[nodiscard]] const std::vector<PerformanceProfile>& performanceProfiles();
// Also accepts the keys of earlier versions ("maximumNoiseReduction" is now "maximumQuality").
[[nodiscard]] const PerformanceProfile* findPerformanceProfile(const std::string& key);
// The current key for a stored one (earlier versions' keys are renamed; unknown keys become "custom").
[[nodiscard]] std::string canonicalPerformanceKey(const std::string& key);
// The current values match everything the profile sets (used to fall back to "custom" after a manual change).
[[nodiscard]] bool profileMatches(const PerformanceProfile& profile, const EngineParameters& params);
// Parameters any profile sets (a manual change of one of them makes the profile "custom").
[[nodiscard]] bool isProfileControlled(ParamId id) noexcept;

} // namespace vs
