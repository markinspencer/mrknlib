#import "Basic";
mrknlib :: #import "mrknlib";

measure_sample :: () -> string {
    font, error := mrknlib.load_font("assets/fonts/6x13.bdf");
    if error return error;
    defer mrknlib.unload_font(font);

    for scale: s32.[1, 2] {
        metrics, reason := mrknlib.measure_text_lines(font, "Café ?\nA B", xx (font.base_size * scale), 0);
        if reason return reason;

        print("%x scale gives % by % pixels with baselines at % and %.\n",
              scale, metrics.width, metrics.height, metrics.first_baseline,
              metrics.first_baseline + metrics.line_height);
    }
    return "";
}

main :: () {
    error := measure_sample();
    if error {
        print("%\n", error);
        exit(1);
    }
}
