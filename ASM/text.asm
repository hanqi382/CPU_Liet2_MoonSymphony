#include "text.isa"


uart_put r6
uart_puct r6
outdio r6


add r1, r1, [0x01]
cmp r1, [0xfff0]
hdmi_str r3,r6
jle [0x0]
mov r1,0x00



jmp [0x00]
