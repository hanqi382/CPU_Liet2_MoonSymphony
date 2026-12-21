r"""
刷 bin 到 SD 卡 LBA0 (裸写物理盘, 无文件系统)
非管理员运行时自动弹 UAC 提权，并把烧录结果回显到当前终端。

用法:
  python sd_flash.py            # 默认刷 ASM\sdboot.bin
  python sd_flash.py other.bin  # 刷指定 bin
"""
import os, sys, ctypes, subprocess
from ctypes import wintypes

# 让输出用 UTF-8，避免 CLion/ninja 终端中文乱码
try:
    sys.stdout.reconfigure(encoding="utf-8")
    sys.stderr.reconfigure(encoding="utf-8")
except Exception:
    pass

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

LOG_FLAG = "--sdflash-log"


def is_admin():
    try:
        return ctypes.windll.shell32.IsUserAnAdmin() != 0
    except Exception:
        return False


def redirect_to_log(log_path):
    """把 stdout/stderr 重定向到日志文件（UTF-8），供提权子进程使用。"""
    class _Tee:
        def __init__(self, f):
            self.f = f

        def write(self, s):
            self.f.write(s)
            self.f.flush()

        def flush(self):
            self.f.flush()

    f = open(log_path, "w", encoding="utf-8")
    sys.stdout = _Tee(f)
    sys.stderr = _Tee(f)


def elevate():
    """非管理员时用 PowerShell 提权重启自身并等待，回显日志。返回烧录是否成功。"""
    script = os.path.abspath(sys.argv[0])
    base = os.path.dirname(script)
    log = os.path.join(base, "_flash_log.txt")
    ps1 = os.path.join(base, "_flash_elevate.ps1")

    # 管理员子进程命令行：python <脚本> <参数> <LOG_FLAG>=<日志>
    child_argv = [sys.executable, script] + sys.argv[1:] + [LOG_FLAG + "=" + log]
    cmdline = "& " + subprocess.list2cmdline(child_argv)
    with open(ps1, "w", encoding="utf-8-sig") as f:
        f.write(cmdline + "\n")

    # 用 Start-Process -Verb RunAs -Wait 执行该 ps1（触发 UAC）
    ps1_fwd = ps1.replace("\\", "/")
    inner = ("Start-Process -Verb RunAs -Wait -FilePath 'powershell' "
             "-ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File',"
             f"'{ps1_fwd}'")
    subprocess.run(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass",
                    "-Command", inner])

    ok = False
    if os.path.isfile(log):
        text = open(log, encoding="utf-8", errors="replace").read()
        sys.stdout.write(text)
        ok = "[OK] 写入" in text
    else:
        print("[X] 未获取到提权进程输出（UAC 可能被取消）")
    for p in (ps1, log):
        try:
            os.remove(p)
        except OSError:
            pass
    return ok


def main():
    # 去掉 LOG_FLAG 参数后按位置取参数
    args = [a for a in sys.argv[1:] if not a.startswith(LOG_FLAG)]
    bin_path = args[0] if len(args) > 0 else BIN
    # 第4个参数: 可直接写盘号(3) 或完整路径(\\.\PhysicalDrive3)
    if len(args) > 2:
        a = args[2]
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
    nsec = int(args[1]) if len(args) > 1 else auto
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
        cbuf = (ctypes.c_ubyte * len(buf)).from_buffer_copy(buf)
        ok = WriteFile(h, cbuf, len(buf), ctypes.byref(written), None)
        if not ok:
            err = ctypes.get_last_error()
            print(f"[X] WriteFile 失败, Win32 错误码: {err}")
            sys.exit(1)
        print(f"[OK] 写入 {written.value} 字节")

        # 回读校验
        ReadFile = kernel32.ReadFile
        ReadFile.restype = wintypes.BOOL
        ReadFile.argtypes = [wintypes.HANDLE, ctypes.c_void_p, wintypes.DWORD,
                             ctypes.POINTER(wintypes.DWORD), ctypes.c_void_p]
        SetFilePointer = kernel32.SetFilePointer
        SetFilePointer.restype = wintypes.DWORD
        SetFilePointer.argtypes = [wintypes.HANDLE, wintypes.LONG,
                                   ctypes.POINTER(wintypes.LONG), wintypes.DWORD]
        SetFilePointer(h, 0, None, 0)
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
    # 提权子进程：把输出写入日志
    for a in sys.argv:
        if a.startswith(LOG_FLAG + "="):
            redirect_to_log(a[len(LOG_FLAG) + 1:])
            break
    if os.name == "nt" and not is_admin():
        print("[!] 需要管理员权限写入 SD 卡，正在请求 UAC 提权（请点“是”）...")
        sys.exit(0 if elevate() else 1)
    main()