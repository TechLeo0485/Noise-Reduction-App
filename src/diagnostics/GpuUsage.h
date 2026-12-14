#pragma once

#include <memory>

namespace vs {

// This process's GPU use, measured from the Windows "GPU Engine" performance counters (the ones Task Manager shows,
// WDDM 2.4+). For every GPU engine this process uses, the counter gives its busy share; the engines are summed per
// engine type (3D, Compute, Copy, ...) and the busiest type is the result, as in Task Manager's GPU column.
//
// Nothing is estimated: sample() returns -1 when the counters are not available (older Windows, a driver without
// them) and until two samples exist (the counter is a rate). Call it from one non-real-time thread, every second or
// two: each call enumerates the GPU engine instances of all processes, which takes a few milliseconds.
class GpuUsage {
public:
    GpuUsage();
    ~GpuUsage();
    GpuUsage(const GpuUsage&) = delete;
    GpuUsage& operator=(const GpuUsage&) = delete;

    // Percent of the busiest engine type (0..100), or -1 if not measurable.
    double sample();
    [[nodiscard]] bool available() const noexcept;

private:
    struct Impl;
    std::unique_ptr<Impl> impl_;
};

} // namespace vs
