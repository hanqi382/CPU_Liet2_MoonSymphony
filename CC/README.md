# CC —— ccliet：CPU\_Liet2 的 C 编译器（Rust）

> **作用**: 用 **Rust** 从零编写的 C 语言编译器，把 C 源码编译成 customasm 汇编文本，
> 再调用 customasm 生成 `.bin` 机器码，最终加载到 FPGA 上运行。
> 它是上层 C 开发（`C/` 目录）的核心工具链。

---

## 一、编译流水线

```
C 源码 (.c)
   │  preprocessor     #include 预处理（相对文件目录 + -I 搜索路径）
   ▼
lexer   词法分析 → Token 流
   ▼
parser  语法分析 → AST（ast.rs）
   ▼
codegen 代码生成 → customasm 汇编文本 (.asm)
   ▼
customasm          → .bin 机器码
```

源码模块对应关系：

| 模块 | 文件 | 职责 |
| ---- | ---- | ---- |
| 词法分析 | [lexer.rs](file:///F:/project/FPGA/CPU_Liet2_138K/CC/src/lexer.rs) | 源码 → Token |
| 预处理 | [preprocessor.rs](file:///F:/project/FPGA/CPU_Liet2_138K/CC/src/preprocessor.rs) | 处理 `#include` |
| 语法分析 | [parser.rs](file:///F:/project/FPGA/CPU_Liet2_138K/CC/src/parser.rs) | Token → AST |
| 抽象语法树 | [ast.rs](file:///F:/project/FPGA/CPU_Liet2_138K/CC/src/ast.rs) | AST 节点定义 |
| 代码生成 | [codegen.rs](file:///F:/project/FPGA/CPU_Liet2_138K/CC/src/codegen.rs) | AST → 汇编 + 调用 customasm |
| 入口 | [main.rs](file:///F:/project/FPGA/CPU_Liet2_138K/CC/src/main.rs) | CLI 参数解析、流程驱动 |

---

## 二、内存模型（与硬件对齐）

见 [codegen.rs](file:///F:/project/FPGA/CPU_Liet2_138K/CC/src/codegen.rs) 顶部约定：

| 区域 | 地址（字） | 说明 |
| ---- | ---------- | ---- |
| 代码区 | `0x000 - 0x2FF` | 最多 768 条指令 |
| 全局数据区 | `0x300` 起向上 | 全局变量 / 字符串 |
| 软件栈 | `0x3FF` 起向下 | `r14(sp)` 指向栈顶元素 |
| 帧指针 | `r13` | 进函数时保存调用者 r13，指向入口 sp |
| 返回值 | `r1` | 函数返回值 / 表达式累加器 |
| 参数 | 软件栈 | 调用者按序压栈，参数 i 位于 `r13 + (n-1-i)` |
| char 类型 | `store_8/load_8` | 其余类型按 word 存取 |

---

## 三、内建指令（Intrinsics）

`codegen.rs` 内置的硬件直映射函数（直接编译为对应机器指令）：

| Intrinsic | 映射指令 | 用途 |
| --------- | -------- | ---- |
| `__nop()` | `nop` | 空操作 |
| `__halt()` | - | 停机/死循环 |
| `__outdio(v)` | `outdio` | 输出到 DIO 外设（LED 等） |
| `__uart(ch)` | `sys_uart_tx` | UART 发送字符 |
| `__uart_get()` | `sys_uart_rx` | UART 接收字符 |
| `__hdmi(addr, ch)` | `hdmi_str` | HDMI 字符显示（地址+字符） |
| `__clear_screen()` | `screen` | 清屏 |
| `__delay(n)` | - | 软件延时 |
| `__cpumode(...)` | `cpumode` | CPU 配置（功能位 / 定时器 / ISR） |
| `__asm("...")` | - | 内联汇编（字符串字面量） |
| `__poke(addr, v)` / `__peek(addr)` | `store/load` | 直接内存读写 |

---

## 四、命令行用法

```powershell
ccliet hello.c                    # 生成 build/hello.asm + build/hello.bin
ccliet hello.c -o build/h.asm     # 指定输出
ccliet hello.c -S                 # 只生成汇编，不调用 customasm
ccliet hello.c -I include         # 追加头文件搜索目录
ccliet hello.c --isa ASM/text.isa # 指定 ISA 定义文件
```

默认输出到源文件同目录的 `build/` 子目录，并自动调用 customasm 生成 `.bin`，
同时把烧录脚本 `sd_flash.py` 拷贝到 `build/` 目录。

---

## 五、构建编译器

```powershell
cargo build --release
# 产物: target/release/ccliet.exe
```

> **注意**: 必须使用 `release` 版。debug 版可能是旧代码（codegen 加启动填充之前），
> 编出的 `.bin` 上板会停在 `PC=0` 不出字符。

---

## 六、示例

见 [examples/hello.c](file:///F:/project/FPGA/CPU_Liet2_138K/CC/examples/hello.c)：

```c
char *banner = "HELLO C!";
void puts_at(int addr, char *s) {
    int i = 0;
    while (s[i] != 0) { __hdmi(addr + i, s[i]); i = i + 1; }
}
int main() {
    __clear_screen();
    puts_at(0, banner);
    while (1) { __outdio(1); /* LED 流水灯 + 软件延时 */ }
}
```