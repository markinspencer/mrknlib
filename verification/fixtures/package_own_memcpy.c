#include <stdio.h>

#pragma function(memcpy)

void *memcpy(void *to, const void *from, size_t size) {
    volatile char *target = to;
    const char *source = from;
    while (size--) *target++ = *source++;
    return to;
}

int native_answer(void) {
    static const char text[] = "text of a library with its own memcpy";
    volatile size_t size = sizeof(text);
    char copy[sizeof(text)];
    memcpy(copy, text, size);
    puts(copy);
    return 37;
}
