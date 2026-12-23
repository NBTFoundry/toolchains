// SPDX-License-Identifier: MPL-2.0
// Loads library.so as iDrive loads a plugin, calls it and unloads it: its
// constructors, thread-local data, exceptions, and destructors at unload.
#include <cstdio>
#include <dlfcn.h>

int main() {
    for (int round = 0; round < 3; ++round) {
        void* library = dlopen("./library.so", RTLD_NOW | RTLD_LOCAL);
        if (!library) {
            std::printf("library-probe: FAIL %s\n", dlerror());
            return 1;
        }
        auto check = reinterpret_cast<int (*)(int*)>(dlsym(library, "library_check"));
        int unloaded = 0;
        const int answer = check ? check(&unloaded) : -1;
        const int closed = dlclose(library);
        if (answer != 0 || closed != 0 || unloaded != 11) {
            std::printf("library-probe: FAIL round %d answer %d unloaded %d\n", round, answer, unloaded);
            return 1;
        }
    }
    std::printf("library-probe: PASS\n");
    return 0;
}
