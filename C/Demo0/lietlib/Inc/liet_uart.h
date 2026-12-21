// ============================================================================
//  liet_uart —— 串口
//
//  ISA:  sys_uart_tx r1    发送一字节 (opcode 4'b1000)
//        sys_uart_rx r1    接收一字节 (opcode 4'b1001, 结果放 r1)
//  硬件: IO.v UART FIFO (tx_fifo / rx_fifo), txen 控制物理发送
// ============================================================================

#ifndef LIET_UART_H
#define LIET_UART_H

#include "liet_core.h"

// 发送一字节
#define L2_UartWrite(c)     __uart((c))

// 接收一字节 (结果放 r1, 无参数 intrinsic)
#define L2_UartRead()       __uart_get()

// 发送字符串 (需要 Src/liet_core.asm runtime)
#ifdef L2_USE_RUNTIME
extern void L2_UartWriteString(const char *s);
#endif

#endif // LIET_UART_H