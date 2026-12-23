// SPDX-License-Identifier: MPL-2.0
// A shared library of the Linux target, loaded and unloaded by library-probe.
#include <cstdlib>
#include <stdexcept>

namespace {
int* unloaded = nullptr;
struct Static {
    int ready = 0;
    Static() { ready = 1; }
    ~Static() {
        if (unloaded)
            *unloaded += 1;
    }
};
Static object;
thread_local int per_thread = 5;
void at_unload() {
    if (unloaded)
        *unloaded += 10;
}
}  // namespace

extern "C" __attribute__((visibility("default"))) int library_check(int* on_unload) {
    unloaded = on_unload;
    if (std::atexit(at_unload) != 0 || object.ready != 1 || per_thread++ != 5)
        return 1;
    try {
        throw std::runtime_error("inside");
    } catch (const std::exception&) {
        return 0;
    }
    return 2;
}
