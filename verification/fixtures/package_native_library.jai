#import "Basic";
m :: #import "mrknlib";
native :: #system_library "native_library";

native_answer :: () -> s32 #c_call #foreign native;

main :: () {
    image, error := m.gen_image_color(2, 1, m.RED);
    if error {
        print("FAIL %\n", error);
        exit(1);
    }
    print("PASS with a native library % %\n", m.get_image_color(image, 1, 0), native_answer());
    m.unload_image(image);
    exit(0);
}
