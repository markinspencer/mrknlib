#import "Basic";
mrknlib :: #import "mrknlib";

main :: () {
    color := mrknlib.Color.{r = 17, g = 83, b = 211};
    print("RGBA % % % %\n", color.r, color.g, color.b, color.a);
}
