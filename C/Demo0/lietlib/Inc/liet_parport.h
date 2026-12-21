// ============================================================================
//  liet_parport —— 高速并口
//
//  硬件: IO.v opcode 4'b1010 -> DIO_OUT[7:0], DIO_OUT_EN=1
//  ISA:  outdio r1   /   outdio [imm16]
//
//  特点: 立即响应, 一条指令完成 8-bit 输出, 无需配置.
//        是 FPGA 内的高速并行数据通路, 不等同于慢速 GPIO.
// ============================================================================

#ifndef LIET_PARPORT_H
#define LIET_PARPORT_H

#include "liet_core.h"

// ============================================================================
//  基础写操作 (仅 8-bit 输出)
// ============================================================================

// 一次性写 8 位值到并口 (最常用)
#define L2_ParportWrite(val)    __outdio((val))

// 全部拉高 / 拉低 (立即数形式, 指令更短)
#define L2_ParportAllHigh()     __asm("outdio [0xFF]")
#define L2_ParportAllLow()      __asm("outdio [0x00]")

// 写某一位 (pin = 0~7)
// 需要 Src/liet_core.asm 提供 runtime 函数 (硬件没有读回指令, 软件维护缓存)
#define L2_PARPORT_USE_RUNTIME   // 开启需要 runtime 的接口

#ifdef L2_PARPORT_USE_RUNTIME
extern void L2_ParportWritePin(L2_uint8 pin, L2_uint8 state);
extern void L2_ParportToggle(L2_uint8 pin);
extern void L2_ParportInitCache(void);
#endif

// ============================================================================
//  便捷宏: 位域拼装
// ============================================================================

// 把多个位拼成一个 8-bit 值
// 例如: L2_PARPORT_VALUE(bit0=1, bit1=0, bit2=1)  -> 0b101 = 5
#define L2_PARPORT_VALUE(b7,b6,b5,b4,b3,b2,b1,b0)  \
    (((b7)&1u)<<7 | ((b6)&1u)<<6 | ((b5)&1u)<<5 | ((b4)&1u)<<4 | \
     ((b3)&1u)<<3 | ((b2)&1u)<<2 | ((b1)&1u)<<1 | ((b0)&1u)<<0)

#endif // LIET_PARPORT_H