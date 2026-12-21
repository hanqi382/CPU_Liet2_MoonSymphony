# DIO-IO —— STM32 配套驱动（STM32F103）

> **作用**: 与 FPGA 板配套的 **STM32F103** 固件工程，通过 GPIO 与 FPGA 的 DIO 外设互联，
> 用于板级联调、DIO 输入/输出信号观测与辅助控制。
> 工程由 **STM32CubeMX** 生成（含 `.ioc` 配置），使用 STM32 HAL 库 + CMake 构建。

---

## 一、目录结构

```
DIO-IO/
├── DIO-IO/
│   ├── DIO-IO.ioc             # STM32CubeMX 工程配置
│   ├── CMakeLists.txt         # 构建脚本（含 CMakePresets.json）
│   ├── Core/
│   │   ├── Inc/               # main.h、stm32f1xx_hal_conf.h、stm32f1xx_it.h
│   │   └── Src/
│   │       ├── main.c         # 入口（GPIO 初始化 + 主循环）
│   │       ├── stm32f1xx_hal_msp.c / stm32f1xx_it.c
│   │       ├── system_stm32f1xx.c
│   │       └── syscalls.c / sysmem.c
│   └── Drivers/
│       ├── CMSIS/             # Cortex-M 内核支持 + DSP 库
│       └── STM32F1xx_HAL_Driver/  # HAL 库
└── .mxproject / CMakePresets.json
```

---

## 二、功能说明

- 入口 [main.c](file:///F:/project/FPGA/CPU_Liet2_138K/DIO-IO/DIO-IO/Core/Src/main.c) 由 CubeMX 生成，
  `MX_GPIO_Init()` 初始化 GPIO；主循环当前为**空**（预留 `input_dio[8]` 缓冲，用于读取
  FPGA DIO 状态 `GPIOA->IDR`，供后续联调填充）。
- 定位为**配套调试/驱动工具**，不参与 CPU 核心逻辑，仅在需要板级 DIO 联调时使用。

---

## 三、构建

```powershell
cmake --preset <preset>     # 配置（见 CMakePresets.json）
cmake --build build         # 编译
```

> 需 STM32F1 工具链（arm-none-eabi-gcc）。也可直接用 STM32CubeIDE/CLion 打开 `.ioc` 生成工程后编译烧录。