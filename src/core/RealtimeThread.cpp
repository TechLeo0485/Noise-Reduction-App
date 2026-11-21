#include "core/RealtimeThread.h"

#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <avrt.h>
#include <xmmintrin.h>

#include <algorithm>
#include <atomic>
#include <vector>

namespace vs {

namespace {
constexpr unsigned int kFtzDazMask = 0x8040; // FTZ (bit 15) | DAZ (bit 6)

double queryFrequency() noexcept {
    LARGE_INTEGER f{};
    QueryPerformanceFrequency(&f);
    return static_cast<double>(f.QuadPart);
}
} // namespace

ScopedDenormalSuppression::ScopedDenormalSuppression() noexcept : previousCsr_(_mm_getcsr()) {
    _mm_setcsr(previousCsr_ | kFtzDazMask);
}

ScopedDenormalSuppression::~ScopedDenormalSuppression() {
    _mm_setcsr(previousCsr_);
}

ScopedMmcss::ScopedMmcss(const wchar_t* taskName) noexcept {
    DWORD taskIndex = 0;
    handle_ = AvSetMmThreadCharacteristicsW(taskName, &taskIndex);
    if (handle_ != nullptr) {
        // The top MMCSS level (what professional audio drivers use): audio and isolation threads keep their timing
        // even when the computer is fully busy.
        AvSetMmThreadPriority(handle_, AVRT_PRIORITY_CRITICAL);
    }
}

ScopedMmcss::~ScopedMmcss() {
    if (handle_ != nullptr) {
        AvRevertMmThreadCharacteristics(handle_);
    }
}

namespace {
std::atomic<int> g_computePriority{static_cast<int>(ComputePriority::TimeCritical)};
} // namespace

void setComputePriority(ComputePriority mode) noexcept {
    g_computePriority.store(static_cast<int>(mode), std::memory_order_relaxed);
}

ComputePriority computePriority() noexcept {
    return static_cast<ComputePriority>(g_computePriority.load(std::memory_order_relaxed));
}

ScopedComputePriority::ScopedComputePriority() noexcept {
    switch (computePriority()) {
    case ComputePriority::Mmcss: {
        DWORD taskIndex = 0;
        mmcss_ = AvSetMmThreadCharacteristicsW(L"Pro Audio", &taskIndex);
        if (mmcss_ != nullptr) {
            AvSetMmThreadPriority(mmcss_, AVRT_PRIORITY_CRITICAL);
        }
        break;
    }
    case ComputePriority::TimeCritical:
        previousPriority_ = GetThreadPriority(GetCurrentThread());
        priorityChanged_ = SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_TIME_CRITICAL) != FALSE;
        break;
    case ComputePriority::Normal:
        break;
    }
}

ScopedComputePriority::~ScopedComputePriority() {
    if (mmcss_ != nullptr) {
        AvRevertMmThreadCharacteristics(mmcss_);
    }
    if (priorityChanged_) {
        SetThreadPriority(GetCurrentThread(), previousPriority_);
    }
}

std::int64_t HighResClock::now() noexcept {
    LARGE_INTEGER t{};
    QueryPerformanceCounter(&t);
    return t.QuadPart;
}

double HighResClock::ticksToMicroseconds(std::int64_t ticks) noexcept {
    static const double frequency = queryFrequency();
    return static_cast<double>(ticks) * 1.0e6 / frequency;
}

void setCurrentThreadName(const wchar_t* name) noexcept {
    SetThreadDescription(GetCurrentThread(), name);
}

namespace {

// Restricts the current thread to the fastest or the slowest core class of a hybrid CPU.
int selectCoreClass(bool fastest) noexcept {
    ULONG length = 0;
    GetSystemCpuSetInformation(nullptr, 0, &length, GetCurrentProcess(), 0);
    if (length == 0) {
        return 0;
    }
    std::vector<unsigned char> buffer(length);
    auto* info = reinterpret_cast<SYSTEM_CPU_SET_INFORMATION*>(buffer.data());
    if (!GetSystemCpuSetInformation(info, length, &length, GetCurrentProcess(), 0)) {
        return 0;
    }
    BYTE best = 0;
    BYTE worst = 0xFF;
    std::vector<ULONG> ids;
    for (int pass = 0; pass < 2; ++pass) {
        for (ULONG offset = 0; offset < length;) {
            const auto* set = reinterpret_cast<const SYSTEM_CPU_SET_INFORMATION*>(buffer.data() + offset);
            if (set->Type == CpuSetInformation) {
                const BYTE cls = set->CpuSet.EfficiencyClass;
                if (pass == 0) {
                    best = std::max(best, cls);
                    worst = std::min(worst, cls);
                } else if (cls == (fastest ? best : worst)) {
                    ids.push_back(set->CpuSet.Id);
                }
            }
            offset += set->Size;
        }
    }
    if (best == worst || ids.empty()) {
        return 0; // one core class: let the scheduler decide
    }
    return SetThreadSelectedCpuSets(GetCurrentThread(), ids.data(), static_cast<ULONG>(ids.size()))
               ? static_cast<int>(ids.size())
               : 0;
}

} // namespace

int preferPerformanceCores() noexcept {
    THREAD_POWER_THROTTLING_STATE throttling{};
    throttling.Version = THREAD_POWER_THROTTLING_CURRENT_VERSION;
    throttling.ControlMask = THREAD_POWER_THROTTLING_EXECUTION_SPEED;
    throttling.StateMask = 0; // never EcoQoS
    SetThreadInformation(GetCurrentThread(), ThreadPowerThrottling, &throttling, sizeof(throttling));
    return selectCoreClass(true);
}

ProcessPriorityResult raiseProcessPriority() noexcept {
    ProcessPriorityResult result;
    HANDLE process = GetCurrentProcess();
    result.cpu = SetPriorityClass(process, HIGH_PRIORITY_CLASS) != FALSE;

    PROCESS_POWER_THROTTLING_STATE throttling{};
    throttling.Version = PROCESS_POWER_THROTTLING_CURRENT_VERSION;
    throttling.ControlMask = PROCESS_POWER_THROTTLING_EXECUTION_SPEED | PROCESS_POWER_THROTTLING_IGNORE_TIMER_RESOLUTION;
    throttling.StateMask = 0; // never throttled
    result.powerThrottlingOff =
        SetProcessInformation(process, ProcessPowerThrottling, &throttling, sizeof(throttling)) != FALSE;

    // D3DKMTSetProcessSchedulingPriorityClass (gdi32, Windows 7+): the GPU scheduler's priority for this process.
    // Looked up at run time; D3DKMT_SCHEDULINGPRIORITYCLASS_HIGH = 4 (REALTIME = 5 needs admin rights and can
    // starve the desktop compositor).
    using SetGpuPriority = LONG(WINAPI*)(HANDLE, int);
    if (HMODULE gdi = GetModuleHandleW(L"gdi32.dll"); gdi != nullptr) {
        const auto set = reinterpret_cast<SetGpuPriority>(
            reinterpret_cast<void*>(GetProcAddress(gdi, "D3DKMTSetProcessSchedulingPriorityClass")));
        constexpr int kGpuPriorityHigh = 4;
        result.gpu = set != nullptr && set(process, kGpuPriorityHigh) >= 0;
    }
    return result;
}

int preferEfficiencyCores() noexcept {
    SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_BELOW_NORMAL);
    return selectCoreClass(false);
}

} // namespace vs
