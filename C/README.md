# C —— C 语言演示工程（Demo0）

> **作用**: 基于 [CC/](../CC) 中 `ccliet` 编译器、用 **CMake** 组织构建的 C 语言演示工程。
> 它演示了「写 C → ccliet 编译 → customasm 汇编 → SD 卡烧录」的完整上位机开发流程，
> 是上层应用开发的标准模板。

---

## 一、目录结构

```
C/Demo0/
├── CMakeLists.txt        # CMake 构建脚本（编译 + 烧录目标）
├── main.c                # 入口 C 源文件
├── main.asm / main.bin   # 构建产物（ccliet 生成）
├── _fmt_test.c           # 格式化输出测试（stdio 内建库测试）
└── build/                # CMake 输出目录（main.asm/main.bin/sd_flash.py）
    └── sd_flash.py       # ccliet 自动拷贝的烧录脚本
```

---

## 二、构建流程

[CMakeLists.txt](file:///F:/project/FPGA/CPU_Liet2_138K/C/Demo0/CMakeLists.txt) 定义了
`ccliet` 单入口模型（无链接器）的构建规则：

```powershell
# 1. 配置
cmake -B build-cmake

# 2. 编译（ccliet 编译 main.c -> main.asm + main.bin）
cmake --build build-cmake

# 3. 烧录到 SD 卡（需管理员权限）
cmake --build build-cmake --target flash
```

关键可覆盖变量（`-D` 传入）：

| 变量 | 默认值 | 说明 |
| ---- | ------ | ---- |
| `CCLIET` | `CC/target/release/ccliet.exe` | 编译器路径（必须 release 版） |
| `ENTRY_SRC` | `main.c` | 入口 C 源文件 |
| `ISA_FILE` | `ASM/text.isa` | ISA 定义文件 |
| `OUT_DIR` | `build/` | 产物输出目录 |

---

## 三、源文件说明

- **main.c**：标准 C 入口（`#include <stdio.h>` + `printf`），验证编译器的 stdio 内建库。
- **_fmt_test.c**：格式化输出（`printf`/`putdec`/`puthex` 等）测试，验证 codegen 的
  `need_stdio` / `need_putstr` / `need_putdec` / `need_puthex` 内建例程。

---

## 四、注意事项

- 编译目标 `app` 依赖 `ccliet` 可执行文件本身；重新编译 ccliet 后必须重跑，否则沿用旧产物。
- `flash` 目标调用 `build/sd_flash.py` 裸写 SD 卡 LBA0，需管理员权限。