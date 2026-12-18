// 语言特性回归测试（用于模拟器/硬件验证）
// 期望：屏幕 0..2 显示 "152"，main 返回 152。

char *tag = "T:";
int vals[8];

int fact(int n) {
    if (n <= 1) {
        return 1;
    }
    return n * fact(n - 1);
}

int add3(int a, int b, int c) {
    return a + b + c;
}

void fill(int *arr, int n) {
    int i;
    for (i = 0; i < n; i = i + 1) {
        arr[i] = (i + 1) * 2;
    }
}

int sum_to(int n) {
    int s = 0;
    int i;
    for (i = 1; i <= n; i = i + 1) {
        s = s + i;
    }
    return s;
}

void print3(int n, int addr) {
    __hdmi(addr, n / 100 + 48);
    __hdmi(addr + 1, (n / 10) % 10 + 48);
    __hdmi(addr + 2, n % 10 + 48);
}

int main() {
    int total = 0;
    int i;
    fill(vals, 8);
    for (i = 0; i < 8; i++) {
        total = total + vals[i];
    }
    total = total + add3(1, 2, 3) + fact(4);
    total = total + sum_to(100) % 100;
    print3(total, 0);
    return total;
}
