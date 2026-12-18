r"""
刷 bin 到 SD 卡 LBA0 (裸写物理盘, 无文件系统)
必须以管理员权限运行!

用法 (管理员 PowerShell):
  cd f:\project\FPGA\CPU_Liet2_138K
  python sd_flash.py            # 默认刷 ASM\sdboot.bin
  python sd_flash.py other.bin  # 刷指定 bin
"""
import os, sys, ctypes
from ctypes import wintypes

BIN = r"f:\project\FPGA\CPU_Liet2_138K\ASM\sdboot.bin"
PHY = r"\\.\PhysicalDrive3"    # SD 卡号 (Get-Disk 确认, FriendlyName=Mass Storage Device)
SECTOR_SIZE = 512
NUM_SECTORS = 8                # 前 8 扇区 = 4096 字节

# ---- Win32 常量 ----
GENERIC_READ  = 0x80000000
GENERIC_WRITE = 0x40000000
FILE_SHARE_READ  = 0x00000001
FILE_SHARE_WRITE = 0x00000002
OPEN_EXISTING = 3
FILE_ATTRIBUTE_NORMAL = 0x80
FILE_FLAG_NO_BUFFERING = 0x20000000
FILE_FLAG_WRITE_THROUGH = 0x80000000
INVALID_HANDLE_VALUE = ctypes.c_void_p(-1).value

kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
CreateFileW = kernel32.CreateFileW
CreateFileW.restype = wintypes.HANDLE
CreateFileW.argtypes = [wintypes.LPCWSTR, wintypes.DWORD, wintypes.DWORD,
                        ctypes.c_void_p, wintypes.DWORD, wintypes.DWORD, wintypes.HANDLE]
WriteFile = kernel32.WriteFile
WriteFile.restype = wintypes.BOOL
WriteFile.argtypes = [wintypes.HANDLE, ctypes.c_void_p, wintypes.DWORD,
                      ctypes.POINTER(wintypes.DWORD), ctypes.c_void_p]
CloseHandle = kernel32.CloseHandle
CloseHandle.restype = wintypes.BOOL
CloseHandle.argtypes = [wintypes.HANDLE]

def main():
    bin_path = sys.argv[1] if len(sys.argv) > 1 else BIN
    # 第4个参数: 可直接写盘号(3) 或完整路径(\\.\PhysicalDrive3)
    if len(sys.argv) > 3:
        a = sys.argv[3]
        phy = a if a.startswith("\\\\.\\") else rf"\\.\PhysicalDrive{int(a)}"
    else:
        phy = PHY
    if not os.path.isfile(bin_path):
        print(f"[X] 找不到 {bin_path}"); sys.exit(1)
    data = open(bin_path, "rb").read()
    print(f"bin: {bin_path}")
    print(f"大小: {len(data)} 字节  前4字节: {' '.join(f'{b:02X}' for b in data[:4])}")

    # 扇区数: 命令行指定 > 自动按大小取整 > 默认 8
    auto = max(NUM_SECTORS, (len(data) + SECTOR_SIZE - 1) // SECTOR_SIZE)
    nsec = int(sys.argv[2]) if len(sys.argv) > 2 else auto
    total = SECTOR_SIZE * nsec
    if len(data) > total:
        print(f"[X] bin 太大 ({len(data)} > {total}), 减小程序或增大扇区数")
        sys.exit(1)
    buf = data + b'\x00' * (total - len(data))

    print(f"准备写入 {phy}  LBA0~LBA{nsec-1} ({total} 字节)")

    # 设共享模式, 避免物理盘被占用导致拒绝访问
    h = CreateFileW(phy, GENERIC_READ | GENERIC_WRITE,
                    FILE_SHARE_READ | FILE_SHARE_WRITE, None,
                    OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, None)
    if h == INVALID_HANDLE_VALUE:
        err = ctypes.get_last_error()
        print(f"[X] 打开 {phy} 失败, Win32 错误码: {err}")
        if err == 5:
            print("    → 拒绝访问: 请用【管理员】PowerShell; 并关闭资源管理器里该 SD 卡的窗口")
        elif err == 32:
            print("    → 被其他进程占用: 关掉可能访问 SD 卡的程序 (资源管理器/磁盘工具/杀毒)")
        elif err == 2:
            print("    → 找不到该盘: 用 Get-Disk 确认 PhysicalDrive 号, 改脚本 PHY")
        else:
            print("    → 查 https://learn.microsoft.com/windows/win32/debug/system-error-codes")
        sys.exit(1)

    try:
        written = wintypes.DWORD(0)
        # 用 ctypes 缓冲区, 4096 字节已扇区对齐
        cbuf = (ctypes.c_ubyte * len(buf)).from_buffer_copy(buf)
        ok = WriteFile(h, cbuf, len(buf), ctypes.byref(written), None)
        if not ok:
            err = ctypes.get_last_error()
            print(f"[X] WriteFile 失败, Win32 错误码: {err}")
            sys.exit(1)
        print(f"[OK] 写入 {written.value} 字节")

        # ---- 回读校验: 确认卡里真的是这份 bin ----
        ReadFile = kernel32.ReadFile
        ReadFile.restype = wintypes.BOOL
        ReadFile.argtypes = [wintypes.HANDLE, ctypes.c_void_p, wintypes.DWORD,
                             ctypes.POINTER(wintypes.DWORD), ctypes.c_void_p]
        SetFilePointer = kernel32.SetFilePointer
        SetFilePointer.restype = wintypes.DWORD
        SetFilePointer.argtypes = [wintypes.HANDLE, wintypes.LONG,
                                   ctypes.POINTER(wintypes.LONG), wintypes.DWORD]
        SetFilePointer(h, 0, None, 0)   # FILE_BEGIN
        rbuf = (ctypes.c_ubyte * len(buf))()
        rgot = wintypes.DWORD(0)
        ReadFile(h, rbuf, len(buf), ctypes.byref(rgot), None)
        rb = bytes(rbuf)
        if rb[:len(data)] == data:
            print(f"[OK] 回读一致, 卡内前 16 字节: {' '.join(f'{b:02X}' for b in rb[:16])}")
        else:
            print("[X] 回读不一致! 卡内前 16 字节: " + ' '.join(f'{b:02X}' for b in rb[:16]))
            print("    bin 前 16 字节: " + ' '.join(f'{b:02X}' for b in data[:16]))
        print("[OK] 刷完! 安全弹出 SD 卡, 插回 FPGA, 断电重上电")
    finally:
        CloseHandle(h)

if __name__ == "__main__":
    main()
