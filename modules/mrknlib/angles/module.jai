turn :: (degrees: float64) -> cosine: float64, sine: float64 {
    quarters := degrees / 90;
    if Math.abs(quarters) < LARGEST_WHOLE && quarters == Math.floor(quarters) {
        if (cast(s64) quarters) & 3 == {
            case 0; return 1, 0;
            case 1; return 0, 1;
            case 2; return -1, 0;
            case 3; return 0, -1;
        }
    }
    radians := degrees * (Math.PI64 / 180);
    return Math.cos(radians), Math.sin(radians);
}

#scope_file

Math :: #import "Math";

LARGEST_WHOLE :: 9.0e15;
