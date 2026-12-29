#include <locale.h>
#include <stdio.h>

int native_answer(void) {
    printf("text of the C library\n");
    return setlocale(LC_NUMERIC, "C") ? 37 : 1;
}
