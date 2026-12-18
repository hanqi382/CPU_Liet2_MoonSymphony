"""
检查 SD 卡前 8 扇区内容, 对比是否已刷入 hello.bin / sdboot.bin
需要管理员权限读取物理盘
"""
import os, sys, hashlib

PHY = r"\\.\PhysicalDrive3"   # SD 卡盘号 (Get-Disk 确认)
SECTOR = 512

# 参考文件
hello_bin  = r"f:\project\FPGA\CPU_Liet2_138K\ASM\hello.bin"
sdboot_bin = r"f:\project\FPGA\CPU_Liet2_138K\ASM\sdboot.bin"

def md5(b): return hashlib.md5(b).hexdigest()

print("=== 1. 读取 SD 卡前 8 扇区 (4096 字节) ===")
try:
    fd = os.open(PHY, os.O_RDWR | os.O_BINARY)
    os.lseek(fd, 0, os.SEEK_SET)
    card = os.read(fd, 8 * SECTOR)
    os.close(fd)
    print(f"读取成功: {len(card)} 字节")
    print(f"前 32 字节 hex: {' '.join(f'{b:02X}' for b in card[:32])}")
except PermissionError:
    print("❌ 权限不足! 需要管理员 PowerShell: 右键 -> 以管理员身份运行 -> python check_sd.py")
    sys.exit(1)
except FileNotFoundError:
    print(f"❌ 找不到 {PHY}, 可能盘号变了, 用 Get-Disk 确认")
    sys.exit(1)
except Exception as e:
    print(f"❌ 读取失败: {type(e).__name__}: {e}")
    sys.exit(1)

print()
print("=== 2. 对比参考文件 ===")
for name, path in [("hello.bin", hello_bin), ("sdboot.bin", sdboot_bin)]:
    if os.path.isfile(path):
        data = open(path, "rb").read()
        print(f"{name}: {len(data)} 字节, md5={md5(data)}")
    else:
        print(f"{name}: ❌ 文件不存在")

print(f"SD卡前4096字节 md5: {md5(card)}")

print()
print("=== 3. 判断 ===")
pad_hello  = open(hello_bin, "rb").read()  + b'\x00'*(4096-len(open(hello_bin,"rb").read()))
pad_sdboot = open(sdboot_bin, "rb").read() + b'\x00'*(4096-len(open(sdboot_bin,"rb").read()))
if md5(card) == md5(pad_hello):
    print("✅ SD 卡已刷入 hello.bin (Hello World 默认程序)")
elif md5(card) == md5(pad_sdboot):
    print("✅ SD 卡已刷入 sdboot.bin (SD BOOT OK! 测试程序)")
elif card[:32] == bytes(32):
    print("⚠️  SD 卡是空的 (全 0)! 需要先刷卡!")
elif card[:32] == b'\xff'*32:
    print("⚠️  SD 卡是 FF 模式 (可能没有 MBR 或未格式化)")
else:
    print("❓ SD 卡内容未知, 不是我们的 bin 文件 (可能是文件系统/FAT)")
    # 看是不是 FAT32: 第 0x36 字节 'FAT'
    if card[0x36:0x3A] == b'FAT3' or card[0x52:0x55] == b'FAT':
        print("   检测到 FAT 文件系统! 需要用 sd_flash.py 裸写覆盖前 8 扇区")
