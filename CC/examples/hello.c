// 演示程序：清屏 + 打印字符串 + LED 流水灯 + 内建指令直映射
// 编译：ccliet examples\hello.c --bin

char *banner = "HELLO C!";
int led = 1;

// 内建 __hdmi(addr, ch) 直接映射 hdmi_str 指令
void puts_at(int addr, char *s) {
    int i = 0;
    while (s[i] != 0) {
        __hdmi(addr + i, s[i]);
        i = i + 1;
    }
}

int main() {
    int i;
    __clear_screen();
    puts_at(0, banner);
    puts_at(11, "-- ccliet --");

    while (1) {
        __outdio(led);          // 直接映射 outdio
        led = (led << 1) & 0xFF;
        if (led == 0) {
            led = 1;
        }
        i = 0;
        while (i < 3000) {
            i = i + 1;
        }
    }
    return 0;
}
