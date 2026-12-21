// ============================================================================
//  liet_core —— 系统核心
// ============================================================================

#ifndef LIET_CORE_H
#define LIET_CORE_H

// ---- 基础类型 (与 ccliet 内建对齐, int = 32-bit word) ----
typedef unsigned char   L2_uint8;
typedef unsigned short  L2_uint16;
typedef unsigned int    L2_uint32;
typedef int             L2_int32;
typedef unsigned int    L2_bool;

#define L2_TRUE   1u
#define L2_FALSE  0u

// ---- 位操作 ----
#define L2_BIT(n)         (1u << (n))
#define L2_BIT_SET(v, n)  ((v) | L2_BIT(n))
#define L2_BIT_CLR(v, n)  ((v) & ~L2_BIT(n))
#define L2_BIT_GET(v, n)  (((v) >> (n)) & 1u)

// ---- CPU 主频 (Hz), 用于延时换算 ----
// 实际值请根据硬件修改
#ifndef L2_CPU_HZ
#define L2_CPU_HZ     50000000u
#endif

// ============================================================================
//  延时
//  底层: __delay(ticks) intrinsic -> 软循环约 ticks 个 CPU 周期
// ============================================================================

#define L2_Delay(ticks)    __delay((ticks))
#define L2_Ms(n)           L2_Delay((n) * (L2_CPU_HZ / 1000u))
#define L2_Us(n)           L2_Delay((n) * (L2_CPU_HZ / 1000000u))

// ============================================================================
//  系统控制
// ============================================================================

#define L2_Nop()           __nop()
#define L2_Halt()          __halt()

// 直接写原始汇编 (当 intrinsic 覆盖不到时)
#define L2_Asm(str)        __asm(str)

// CFG_CPU 功能位
#define L2_CPU_COND_DIRECT   0x0002u
#define L2_CPU_JUMP_BYTE     0x0004u
#define L2_CPU_TIME_EN        0x0008u

#define L2_CpuMode(bits)     __cpumode(0, (bits))

// ============================================================================
//  Intrinsic 原型声明 (仅供 IDE 索引)
//  ccliet 编译时已定义内建宏 __CCLIET__，本块被整体跳过；这些 intrinsic 由
//  ccliet 编译器内建实现，没有传统 C 原型。IDE / 静态分析器 (clangd、
//  IntelliSense 等) 不会定义 __CCLIET__，因此能看到以下原型，消除
//  "未定义标识符 __xxx" 的报错。原型仅用于索引，不影响 ccliet 编译。
// ============================================================================
#ifndef __CCLIET__

void          __delay(unsigned int ticks);
void          __nop(void);
void          __halt(void);
void          __cpumode(unsigned int cfg, ...);
void          __outdio(unsigned int val);
void          __poke(unsigned int val, unsigned int addr);
unsigned int  __peek(unsigned int addr);
void          __hdmi(unsigned int addr, unsigned int data);
void          __clear_screen(void);
void          __uart(unsigned int ch);
unsigned int  __uart_get(void);

#endif // __CCLIET__

#endif // LIET_CORE_H