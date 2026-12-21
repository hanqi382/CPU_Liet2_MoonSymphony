# CPU_Liet2 单入口 C 工程构建脚本
#
# 用法:
#   cmake -B build-cmake          # 配置（生成 build 系统）
#   cmake --build build-cmake     # 编译 -> build/main.asm + build/main.bin
#   cmake --build build-cmake --target flash   # 编译 + 烧录 SD 卡（需管理员）
#
# 说明: ccliet 是单文件入口模型（无链接器），入口 main.c 通过 #include
#       引入其它头文件；产物统一输出到源文件同目录的 build/ 目录。

cmake_minimum_required(VERSION 3.20)
project(cpu_liet2 NONE)

# ---- 可覆盖变量 ----
# ccliet 编译器路径（可用 -DCCLIET=... 覆盖）
# 必须用 release 版: debug 版可能是很久以前的旧代码(例如 codegen 加启动填充之前),
# 用它编出来的 .bin 上板会停在 PC=0 不出字符。
set(CCLIET    "F:/project/FPGA/CPU_Liet2_138K/CC/target/release/ccliet.exe" CACHE FILEPATH "ccliet 编译器")
set(ENTRY_SRC "${CMAKE_CURRENT_SOURCE_DIR}/main.c" CACHE FILEPATH "入口 C 源文件")
set(ISA_FILE  "F:/project/FPGA/CPU_Liet2_138K/ASM/text.isa" CACHE FILEPATH "ISA 定义文件")
set(OUT_DIR   "${CMAKE_CURRENT_SOURCE_DIR}/build")
set(OUT_ASM   "${OUT_DIR}/main.asm")
set(OUT_BIN   "${OUT_DIR}/main.bin")

# ---- 编译规则: 调用 ccliet（内部会再调用 customasm 生成 .bin，并拷贝 sd_flash.py）----
add_custom_command(
    OUTPUT  ${OUT_BIN}
    COMMAND ${CCLIET} ${ENTRY_SRC} --isa ${ISA_FILE}
    # 依赖编译器本身: ccliet 重新编译后必须重跑, 否则会一直沿用旧产物
    DEPENDS ${ENTRY_SRC} ${ISA_FILE} ${CCLIET}
    COMMENT "ccliet 编译 main.c -> main.asm + main.bin"
    VERBATIM
)

add_custom_target(app ALL DEPENDS ${OUT_BIN})

# ---- 烧录目标: 用 build/ 下的 sd_flash.py 写入 SD 卡（需管理员权限）----
add_custom_target(flash
    COMMAND python "${OUT_DIR}/sd_flash.py" "${OUT_BIN}"
    DEPENDS app
    COMMENT "烧录 main.bin 到 SD 卡"
)