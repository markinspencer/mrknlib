#include <cstdio>
#include <exception>

extern "C" __declspec(dllexport) int sees_exception() {
    if (!std::current_exception()) return 0;
    std::puts("text of a DLL that sees the exception");
    std::fflush(stdout);
    return 1;
}
