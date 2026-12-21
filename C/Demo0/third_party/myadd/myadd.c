// ============================================================================
//  myadd 实现 —— 纯整数运算，不依赖标准库，ccliet 可直接编译
// ============================================================================

#include "myadd.h"

int myadd_add(int a, int b) {
    return a + b;
}

int myadd_sum(int n) {
    int total = 0;
    int i = 0;
    for (i = 1; i <= n; i++) {
        total = total + i;
    }
    return total;
}