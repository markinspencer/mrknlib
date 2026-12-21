#import "Basic";
mrknlib :: #import "mrknlib";

main :: () {
    color := mrknlib.Color.{red = 17, green = 83, blue = 211};
    print("RGBA % % % %\n", color.red, color.green, color.blue, color.alpha);
}
