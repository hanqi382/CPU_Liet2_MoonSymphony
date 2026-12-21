#include <stdio.h>
#include "third_party_amalgamation.c"
#include "lietlib.h"
#include "liet_parport.h"
int main() {
    while (1) {
        L2_Delay(500);
        L2_ParportWritePin(0, 1);
        L2_Delay(500);
        L2_ParportWritePin(7, 0);
    }

    return 0;
}