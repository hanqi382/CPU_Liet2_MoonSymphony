// 第二轮回归：全局常量初始化、数组初始化列表、指针读写、sizeof、复合赋值、
// 前后自增、位运算、错位、内联汇编。期望 main 返回 126。

int table[5] = {1, 2, 3, 4, 5};
char name[] = "CVM";
int counter = 10;
char *ptr;

int sum5(int a, int b, int c, int d, int e) {
    return a + b + c + d + e;
}

int twice(int v) {
    return v * 2;
}

int main() {
    int i;
    int t = 0;
    ptr = table;                  // 数组退化为指针
    ptr[1] = 20;                  // 通过指针写
    t = t + table[1];             // 20
    t = t + *(ptr + 2);           // +3
    t = t + name[0] - 64;         // 'C'=67 -> +3
    t = t + sizeof(int) + sizeof(char); // +2
    t = t + sum5(1, 2, 3, 4, 5);  // +15
    t = t + twice(twice(3));      // +12
    counter += 5;                 // 15
    counter--;                    // 14
    t = t + counter;              // +14
    t = t + (7 ^ 3) + (7 & 3) + (7 | 8); // +4+3+15
    t = t + (1 << 4) + (256 >> 4);       // +16+16
    for (i = 0; i < 3; i++) {
        t = t + i;                // +3
    }
    __asm("nop\nnop");
    __outdio(t);
    return t;
}
