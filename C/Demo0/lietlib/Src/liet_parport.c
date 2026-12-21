// ============================================================================
//  liet_parport —— 高速并口「单个 IO」操作的 C 实现
//
//  硬件约束: 并口只有 8-bit 整体输出指令 (outdio)，没有读回 DIO_OUT 的指令，
//  因此「改单个 pin、其它 pin 不变」必须软件维护一份缓存：
//  改缓存对应位 -> 再把整字节写回硬件。
//
//  缓存用 static 变量，由 ccliet 自动分配到全局数据区 (0x300 起)，
//  不再占用汇编 runtime 里固定的 0x300 地址。
// ============================================================================

#include "liet_parport.h"

// 并口输出缓存：记录最近一次写入 DIO_OUT[7:0] 的值
static unsigned int g_parport_cache = 0;

// 复位缓存（并同步输出 0）
void L2_ParportInitCache(void) {
    g_parport_cache = 0;
    L2_ParportWrite(0);
}

// 写单个 pin（pin=0~7，state=0/1），其它 pin 保持不变
void L2_ParportWritePin(L2_uint8 pin, L2_uint8 state) {
    if (state) {
        g_parport_cache = g_parport_cache | L2_BIT(pin);
    } else {
        g_parport_cache = g_parport_cache & ~L2_BIT(pin);
    }
    L2_ParportWrite(g_parport_cache);
}

// 翻转单个 pin，其它 pin 保持不变
void L2_ParportToggle(L2_uint8 pin) {
    g_parport_cache = g_parport_cache ^ L2_BIT(pin);
    L2_ParportWrite(g_parport_cache);
}