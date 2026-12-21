// ============================================================================
//  liet_timer —— 定时器 / PWM 配置
//
//  ISA intrinsic: __cpumode(cfg, ch_or_val, val)
//
//  cfg 区号映射 (见 text.isa / main.asm:25-37):
//    4   CFG_TMR0_PER
//    5   CFG_TMR0_DUTY
//    6   CFG_TMR1_PER
//    7   CFG_TMR1_DUTY
//    8   CFG_TMR2_PER
//    9   CFG_TMR2_DUTY
//    10  CFG_TMR3_PER
//    11  CFG_TMR3_DUTY
//    12  CFG_TMR0_ISR   (中断)
//    13  CFG_TMR1_ISR
//    14  CFG_TMR2_ISR
//    15  CFG_TMR3_ISR
//
//  通道号: 0~31, 每 8 个通道归一个 TMR 区 (0~7=TMR0, 8~15=TMR1, ...)
//  计数值: LSE 节拍数 (0~65535)
// ============================================================================

#ifndef LIET_TIMER_H
#define LIET_TIMER_H

#include "liet_core.h"

// ---- 使能时间功能区 (必须先做!) ----
#define L2_TimerEnable()    __cpumode(0, L2_CPU_TIME_EN)

// ---- 周期配置 ----
#define L2_Timer0Period(ch, val)   __cpumode(4,  (ch), (val))
#define L2_Timer1Period(ch, val)   __cpumode(6,  (ch), (val))
#define L2_Timer2Period(ch, val)   __cpumode(8,  (ch), (val))
#define L2_Timer3Period(ch, val)   __cpumode(10, (ch), (val))

// ---- 占空比配置 ----
#define L2_Timer0Duty(ch, val)     __cpumode(5,  (ch), (val))
#define L2_Timer1Duty(ch, val)     __cpumode(7,  (ch), (val))
#define L2_Timer2Duty(ch, val)     __cpumode(9,  (ch), (val))
#define L2_Timer3Duty(ch, val)     __cpumode(11, (ch), (val))

// ---- 定时器中断配置 ----
// val = 0x8000 | ISR_ID  时, 该通道中断使能
#define L2_Timer0ISR(ch, val)      __cpumode(12, (ch), (val))
#define L2_Timer1ISR(ch, val)      __cpumode(13, (ch), (val))
#define L2_Timer2ISR(ch, val)      __cpumode(14, (ch), (val))
#define L2_Timer3ISR(ch, val)      __cpumode(15, (ch), (val))

#endif // LIET_TIMER_H