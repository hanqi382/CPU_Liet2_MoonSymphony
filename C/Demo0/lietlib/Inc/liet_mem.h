// ============================================================================
//  liet_mem —— 内存读写
//
//  ISA intrinsic:
//    __poke(val, addr)  ->  store_32 zr, r1, r2   (val=addr, addr=val... 注意参数顺序!)
//    __peek(addr)      ->  load_32 r1, r2
// ============================================================================

#ifndef LIET_MEM_H
#define LIET_MEM_H

#include "liet_core.h"

// 写 32-bit word
#define L2_MemWrite32(addr, val)    __poke((val), (addr))

// 读 32-bit word (结果放 r1)
#define L2_MemRead32(addr)          __peek((addr))

#endif // LIET_MEM_H