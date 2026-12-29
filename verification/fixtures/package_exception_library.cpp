#pragma comment(lib, "package_exception_dll.lib")

extern "C" __declspec(dllimport) int sees_exception();

extern "C" int native_answer() {
    try {
        throw 37;
    } catch (int answer) {
        return sees_exception() ? answer : 1;
    }
}
