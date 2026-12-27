#import "Basic";
#import "mrknlib";

main :: () {
    ok, error := init_window(320, 160, "A program without own shaders");
    if !ok {
        print("%\n", error);
        exit(1);
    }
    begin_drawing();
    clear_background(RAYWHITE);
    draw_text("shaderc_shared.dll", 20, 60, 20, DARKGRAY);
    end_drawing();
    close_window();
}
