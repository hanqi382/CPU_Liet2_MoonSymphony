// ============================================================================
//  lietlib —— Liet2 CPU 专属库
//  主头文件: #include "lietlib.h"
//
//  模块:
//    liet_core      系统核心 (延时 / NOP / HALT / 类型)
//    liet_parport   高速并口 (当前硬件 DIO, 8-bit 输出, 立即响应)
//    liet_gpio      标准 GPIO (未来扩展, 预留接口)
//    liet_uart      串口收发
//    liet_timer     定时器 / PWM 配置
//    liet_mem       内存读写
//    liet_hdmi      HDMI 屏幕
//
//  命名风格:  L2_xxx (Liet2 缩写, 类似 STM32 HAL_ / NXP L2C_)
//
//  编译依赖:  ccliet 编译器的 intrinsic (__outdio, __uart, __delay, ...)
//  链接:      把 Src/liet_core.asm 追加到 .asm 末尾 (customasm 统一识别 .asm)
// ============================================================================

#ifndef LIETLIB_H
#define LIETLIB_H

#include "liet_core.h"
#include "liet_parport.h"
#include "liet_gpio.h"
#include "liet_uart.h"
#include "liet_timer.h"
#include "liet_mem.h"
#include "liet_hdmi.h"

#endif // LIETLIB_H