// ============================================================================
//  liet_gpio —— 标准 GPIO (预留接口, 待硬件模块就绪后补全)
//
//  规划:
//    - 独立于高速并口, 是面向通用 IO 场景的标准 GPIO
//    - 每个通道有方向寄存器 (输入/输出), 寄存器分组
//    - 具体接口需根据最终的硬件地址映射确定
//
//  当前: 仅占位, 不影响其他模块使用
// ============================================================================

#ifndef LIET_GPIO_H
#define LIET_GPIO_H

#include "liet_core.h"

// ---- GPIO 方向 ----
typedef enum {
    L2_GPIO_DIR_INPUT  = 0,
    L2_GPIO_DIR_OUTPUT = 1,
} L2_GpioDir_t;

// ---- GPIO 电平 ----
#define L2_GPIO_LOW   0u
#define L2_GPIO_HIGH  1u

// ---- GPIO 操作 (待硬件地址映射确定后实现) ----
// 函数体留空, 编译不会报错, 链接时会找不到 (提醒用户硬件未就绪)

static inline void L2_GpioInit(void)      { /* TODO: 方向寄存器配置 */ }
static inline void L2_GpioSetDir(L2_uint8 pin, L2_GpioDir_t dir) { (void)pin; (void)dir; }
static inline void L2_GpioWritePin(L2_uint8 pin, L2_uint8 level) { (void)pin; (void)level; }
static inline L2_uint8 L2_GpioReadPin(L2_uint8 pin)              { (void)pin; return 0; }

#endif // LIET_GPIO_H