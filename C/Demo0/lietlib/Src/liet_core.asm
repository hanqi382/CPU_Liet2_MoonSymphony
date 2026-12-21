; ============================================================================
;  lietlib -- Runtime assembly functions
;
;  Append this file to the end of ccliet-generated main.asm before customasm.
;
;  Calling convention (matches ccliet codegen.rs):
;    C calls L2_Func(a, b):
;      push b; push a; call [L2_Func]; add sp, sp, [2]
;    Inside function:  sub r2, r13, [idx] to read params (idx starts at 1)
;    Return value in r1
; ============================================================================

; 说明: liet_parport 的「单个 IO」操作已改为 C 实现，见 lietlib/Src/liet_parport.c。
;       原汇编用固定地址 _L2_DIO_CACHE=0x300 做缓存，会与 C 全局数据区冲突，故移除；
;       现缓存由 C 的 static 变量维护（ccliet 自动分配地址，从 0x300 起）。


; ============================================================================
;  liet_uart
; ============================================================================

; void L2_UartWriteString(const char *s);
_L2_UartWriteString:
    push r13
    add r13, sp, [0]
    sub sp, sp, [1]

    sub r2, r13, [1]
    load_32 r1, r2             ; r1 = *s
    mov r2, zr                 ; r2 = offset

_2UARTStr_Loop:
    push r1
    push r2
    add r2, r2, r1             ; r2 = &s[offset]
    load_8 r1, r2
    pop r2
    pop r1
    IF_EQ r1, zr, [_2UARTStr_End]
    sys_uart_tx r1
    add r2, r2, [1]
    IF_JMP [_2UARTStr_Loop]

_2UARTStr_End:
    add sp, r13, [0]
    pop r13
    ret


; ============================================================================
;  liet_mem
; ============================================================================

; void L2_MemWrite32(uint32_t addr, uint32_t val);
_L2_MemWrite32:
    push r13
    add r13, sp, [0]
    sub sp, sp, [1]

    sub r2, r13, [1]
    load_32 r1, r2             ; r1 = addr
    sub r2, r13, [2]
    load_32 r2, r2             ; r2 = val
    store_32 zr, r2, r1

    add sp, r13, [0]
    pop r13
    ret

; uint32_t L2_MemRead32(uint32_t addr);
_L2_MemRead32:
    push r13
    add r13, sp, [0]
    sub sp, sp, [1]

    sub r2, r13, [1]
    load_32 r1, r2             ; r1 = addr
    load_32 r1, r1

    add sp, r13, [0]
    pop r13
    ret


; ============================================================================
;  liet_core
; ============================================================================

; void L2_DelayRaw(uint32_t ticks);
;   Soft loop, approximately ticks CPU cycles
_L2_DelayRaw:
    mov r2, zr
    IF_EQ r1, r2, [_2Delay_End]
_2Delay_Loop:
    sub r1, r1, [1]
    IF_NE r1, r2, [_2Delay_Loop]
_2Delay_End:
    ret