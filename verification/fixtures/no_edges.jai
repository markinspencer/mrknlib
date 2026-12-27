#import "Basic";
#import "mrknlib";
Win :: #import "Windows";
#load "pictures_3d.jai";

TITLE :: "mrknlib without edges";
CARD_ERROR :: "This graphics card cannot draw the edges of a model.";

main :: () {
    args := get_command_line_arguments();
    check(args.count == 2, "usage: no_edges.exe OUTPUT_DIRECTORY");
    output = args[1];
    round = "no-edges";
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    accept(#code init_window(200, 100, TITLE));
    cube, error := gen_mesh_cube(40, 40, 40);
    check(!error, error);
    model:, error = load_model_from_mesh(cube);
    check(!error, error);

    start_frame();
    begin_view();
    accept(#code draw_model(model, at(40, 50, 200), 1, GOLD));
    refuse(CARD_ERROR, #code draw_model_wires(model, at(100, 50, 200), 1, HIDDEN));
    refuse(CARD_ERROR, #code draw_model_wires(model, at(100, 50, 200), .{0, 1, 0}, 0, .{1, 1, 1}, HIDDEN));
    accept(#code draw_model(model, at(160, 50, 200), 1, LIME));
    end_view();
    paint(*expected, 20, 30, 40, 40, GOLD);
    paint(*expected, 140, 30, 40, 40, LIME);
    show("solid-models");
    accept(#code unload_model(model));
    close_window();
    print("PASS without edges\n");
}
