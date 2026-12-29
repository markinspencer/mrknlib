#include <cstdio>
#include <exception>
#include <stdexcept>

static std::exception_ptr kept_exception() {
    try {
        throw std::runtime_error("text of the C++ library");
    } catch (...) {
        return std::current_exception();
    }
}

extern "C" int native_answer() {
    try {
        std::rethrow_exception(kept_exception());
    } catch (const std::runtime_error &error) {
        std::puts(error.what());
        return 37;
    }
}
