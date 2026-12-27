#import "Basic";
m :: #import "mrknlib";

main :: () {
    image, error := m.gen_image_color(2, 1, m.RED);
    if error {
        print("FAIL %\n", error);
        exit(1);
    }
    print("PASS without a window %\n", m.get_image_color(image, 1, 0));
    m.unload_image(image);
}
