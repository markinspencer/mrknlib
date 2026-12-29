#import "Basic";
Win :: #import "Windows";

active: bool;
waited, submitted, count: s64;
gpu_ns: [120] u64;

now :: inline () -> s64 {
    value: s64;
    Win.QueryPerformanceCounter(*value);
    return value;
}

record :: (duration: float64) {
    if count >= gpu_ns.count || !(duration > 0) {
        print("FAIL invalid GPU sample\n");
        exit(1);
    }
    gpu_ns[count] = xx duration;
    count += 1;
}
