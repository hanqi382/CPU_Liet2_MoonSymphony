@echo off
rem ============================================================
rem  CPU_Liet2 full-program simulation (iverilog + vvp)
rem  Usage: run sim\sim.cmd from project root, or double-click
rem  Gowin IP (DPB/DDR3/HDMI) is replaced by behavioral models
rem  inside sim\tb_cpu.v
rem ============================================================
setlocal
cd /d "%~dp0.."

echo [1/2] Compile...
iverilog -o sim\sim.vvp -g2012 ^
  "sim\tb_cpu.v" ^
  "CPU_Liet2_138K\src\CU.v" ^
  "CPU_Liet2_138K\src\ALU.v" ^
  "CPU_Liet2_138K\src\RegFile.v" ^
  "CPU_Liet2_138K\src\COND.v" ^
  "CPU_Liet2_138K\src\PC.v" ^
  "CPU_Liet2_138K\src\RAM controller.v" ^
  "CPU_Liet2_138K\src\WR_BUS.v" ^
  "CPU_Liet2_138K\src\Stack.v"
if errorlevel 1 (
  echo.
  echo [FAILED] Compile error, see messages above
  exit /b 1
)

echo [2/2] Run simulation...
vvp sim\sim.vvp

endlocal
