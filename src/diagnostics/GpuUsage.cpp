#include "diagnostics/GpuUsage.h"

#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <pdh.h>
#include <pdhmsg.h>

#include <algorithm>
#include <map>
#include <string>
#include <vector>

namespace vs {

struct GpuUsage::Impl {
    PDH_HQUERY query = nullptr;
    PDH_HCOUNTER counter = nullptr;
    std::wstring prefix; // "pid_1234_" - the instance names of this process's engines start with it
    bool primed = false; // the first collection only sets the baseline of the rate counter
    std::vector<unsigned char> buffer;
};

GpuUsage::GpuUsage() : impl_(std::make_unique<Impl>()) {
    impl_->prefix = L"pid_" + std::to_wstring(GetCurrentProcessId()) + L"_";
    if (PdhOpenQueryW(nullptr, 0, &impl_->query) != ERROR_SUCCESS) {
        impl_->query = nullptr;
        return;
    }
    // All instances: a partial wildcard ("pid_1234_*") is not expanded by every Windows version, so the instances are
    // filtered by name below. English path, so it works on every display language.
    if (PdhAddEnglishCounterW(impl_->query, L"\\GPU Engine(*)\\Utilization Percentage", 0, &impl_->counter) !=
        ERROR_SUCCESS) {
        PdhCloseQuery(impl_->query);
        impl_->query = nullptr;
        impl_->counter = nullptr;
    }
}

GpuUsage::~GpuUsage() {
    if (impl_->query != nullptr) {
        PdhCloseQuery(impl_->query);
    }
}

bool GpuUsage::available() const noexcept {
    return impl_->counter != nullptr;
}

double GpuUsage::sample() {
    if (impl_->counter == nullptr || PdhCollectQueryData(impl_->query) != ERROR_SUCCESS) {
        return -1.0;
    }
    if (!impl_->primed) {
        impl_->primed = true;
        return -1.0;
    }
    DWORD bytes = 0;
    DWORD count = 0;
    PDH_STATUS status = PdhGetFormattedCounterArrayW(impl_->counter, PDH_FMT_DOUBLE | PDH_FMT_NOCAP100, &bytes,
                                                     &count, nullptr);
    if (status != PDH_MORE_DATA) {
        // No GPU engine instance at all (e.g. no WDDM GPU): nothing is used.
        return status == ERROR_SUCCESS ? 0.0 : -1.0;
    }
    impl_->buffer.resize(bytes);
    auto* items = reinterpret_cast<PDH_FMT_COUNTERVALUE_ITEM_W*>(impl_->buffer.data());
    status = PdhGetFormattedCounterArrayW(impl_->counter, PDH_FMT_DOUBLE | PDH_FMT_NOCAP100, &bytes, &count, items);
    if (status != ERROR_SUCCESS) {
        return -1.0;
    }
    std::map<std::wstring, double> byType; // engine type -> summed busy %
    for (DWORD i = 0; i < count; ++i) {
        const std::wstring name = items[i].szName != nullptr ? items[i].szName : L"";
        if (name.compare(0, impl_->prefix.size(), impl_->prefix) != 0) {
            continue;
        }
        if (items[i].FmtValue.CStatus != PDH_CSTATUS_VALID_DATA && items[i].FmtValue.CStatus != PDH_CSTATUS_NEW_DATA) {
            continue;
        }
        const std::size_t at = name.find(L"engtype_");
        const std::wstring type = at == std::wstring::npos ? std::wstring(L"other") : name.substr(at + 8);
        byType[type] += items[i].FmtValue.doubleValue;
    }
    double busiest = 0.0;
    for (const auto& [type, value] : byType) {
        busiest = std::max(busiest, value);
    }
    return std::clamp(busiest, 0.0, 100.0);
}

} // namespace vs
