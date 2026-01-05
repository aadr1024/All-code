#!/usr/bin/env python3
"""
Process Debugging Attachment Script
Attach to a running process and inspect its state using ptrace.
Usage: python3 attach.py <pid> [command]

Commands:
  info      - Show process info and registers (default)
  maps      - Show memory mappings
  read <addr> <size> - Read memory at address
  bt        - Show backtrace (stack trace)
"""

import sys
import os
import struct
import ctypes
from ctypes import c_long, c_ulong, c_int, c_void_p, POINTER, Structure

# ptrace constants
PTRACE_TRACEME = 0
PTRACE_PEEKTEXT = 1
PTRACE_PEEKDATA = 2
PTRACE_PEEKUSER = 3
PTRACE_POKETEXT = 4
PTRACE_POKEDATA = 5
PTRACE_POKEUSER = 6
PTRACE_CONT = 7
PTRACE_KILL = 8
PTRACE_SINGLESTEP = 9
PTRACE_GETREGS = 12
PTRACE_SETREGS = 13
PTRACE_ATTACH = 16
PTRACE_DETACH = 17

# Load libc
libc = ctypes.CDLL("libc.so.6", use_errno=True)

# Define ptrace
libc.ptrace.argtypes = [c_int, c_int, c_void_p, c_void_p]
libc.ptrace.restype = c_long

# x86_64 register structure
class UserRegsStruct(Structure):
    _fields_ = [
        ("r15", c_ulong),
        ("r14", c_ulong),
        ("r13", c_ulong),
        ("r12", c_ulong),
        ("rbp", c_ulong),
        ("rbx", c_ulong),
        ("r11", c_ulong),
        ("r10", c_ulong),
        ("r9", c_ulong),
        ("r8", c_ulong),
        ("rax", c_ulong),
        ("rcx", c_ulong),
        ("rdx", c_ulong),
        ("rsi", c_ulong),
        ("rdi", c_ulong),
        ("orig_rax", c_ulong),
        ("rip", c_ulong),
        ("cs", c_ulong),
        ("eflags", c_ulong),
        ("rsp", c_ulong),
        ("ss", c_ulong),
        ("fs_base", c_ulong),
        ("gs_base", c_ulong),
        ("ds", c_ulong),
        ("es", c_ulong),
        ("fs", c_ulong),
        ("gs", c_ulong),
    ]


def ptrace(request, pid, addr=0, data=0):
    """Wrapper for ptrace syscall."""
    result = libc.ptrace(request, pid, addr, data)
    if result == -1:
        errno = ctypes.get_errno()
        if errno != 0:
            raise OSError(errno, os.strerror(errno))
    return result


def attach(pid):
    """Attach to a process."""
    ptrace(PTRACE_ATTACH, pid)
    os.waitpid(pid, 0)
    print(f"Attached to process {pid}")


def detach(pid):
    """Detach from a process."""
    ptrace(PTRACE_DETACH, pid)
    print(f"Detached from process {pid}")


def get_regs(pid):
    """Get registers from traced process."""
    regs = UserRegsStruct()
    ptrace(PTRACE_GETREGS, pid, 0, ctypes.byref(regs))
    return regs


def peek_memory(pid, addr):
    """Read a word from process memory."""
    return ptrace(PTRACE_PEEKTEXT, pid, addr) & 0xFFFFFFFFFFFFFFFF


def read_memory(pid, addr, size):
    """Read arbitrary bytes from process memory."""
    data = b""
    words = (size + 7) // 8
    for i in range(words):
        word = peek_memory(pid, addr + i * 8)
        data += struct.pack("<Q", word)
    return data[:size]


def show_maps(pid):
    """Display memory mappings."""
    with open(f"/proc/{pid}/maps") as f:
        print("Memory Mappings:")
        print("-" * 80)
        for line in f:
            print(line.rstrip())


def show_info(pid):
    """Show process info and registers."""
    # Process info
    with open(f"/proc/{pid}/status") as f:
        for line in f:
            if line.startswith(("Name:", "State:", "Pid:", "PPid:", "Uid:", "Gid:")):
                print(line.rstrip())

    print()

    # Registers
    regs = get_regs(pid)
    print("Registers (x86_64):")
    print("-" * 40)
    print(f"  RIP: 0x{regs.rip:016x}  (instruction pointer)")
    print(f"  RSP: 0x{regs.rsp:016x}  (stack pointer)")
    print(f"  RBP: 0x{regs.rbp:016x}  (base pointer)")
    print()
    print(f"  RAX: 0x{regs.rax:016x}  RBX: 0x{regs.rbx:016x}")
    print(f"  RCX: 0x{regs.rcx:016x}  RDX: 0x{regs.rdx:016x}")
    print(f"  RSI: 0x{regs.rsi:016x}  RDI: 0x{regs.rdi:016x}")
    print(f"  R8:  0x{regs.r8:016x}  R9:  0x{regs.r9:016x}")
    print(f"  R10: 0x{regs.r10:016x}  R11: 0x{regs.r11:016x}")
    print(f"  R12: 0x{regs.r12:016x}  R13: 0x{regs.r13:016x}")
    print(f"  R14: 0x{regs.r14:016x}  R15: 0x{regs.r15:016x}")
    print()
    print(f"  EFLAGS: 0x{regs.eflags:08x}")
    print(f"  orig_rax: 0x{regs.orig_rax:016x}  (syscall number)")

    # Current instruction
    print()
    print("Current instruction bytes:")
    try:
        inst = peek_memory(pid, regs.rip)
        inst_bytes = struct.pack("<Q", inst)
        print(f"  0x{regs.rip:x}: {inst_bytes.hex()}")
    except OSError as e:
        print(f"  Error reading instruction: {e}")


def show_backtrace(pid):
    """Show stack backtrace."""
    regs = get_regs(pid)
    rbp = regs.rbp
    rip = regs.rip

    print("Stack Backtrace:")
    print("-" * 60)
    print(f"  #0  0x{rip:016x}")

    # Walk the stack frames
    for i in range(1, 20):  # Limit to 20 frames
        try:
            # Read return address (rbp+8) and previous rbp (rbp)
            prev_rbp = peek_memory(pid, rbp)
            ret_addr = peek_memory(pid, rbp + 8)

            if ret_addr == 0 or prev_rbp == 0:
                break

            print(f"  #{i}  0x{ret_addr:016x}")
            rbp = prev_rbp

        except OSError:
            break


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)

    pid = int(sys.argv[1])
    command = sys.argv[2] if len(sys.argv) > 2 else "info"

    try:
        attach(pid)

        if command == "info":
            show_info(pid)
        elif command == "maps":
            show_maps(pid)
        elif command == "read" and len(sys.argv) >= 5:
            addr = int(sys.argv[3], 0)  # Support hex
            size = int(sys.argv[4])
            data = read_memory(pid, addr, size)
            print(f"Memory at 0x{addr:x} ({size} bytes):")
            # Pretty print hex dump
            for i in range(0, len(data), 16):
                chunk = data[i:i+16]
                hex_part = " ".join(f"{b:02x}" for b in chunk)
                ascii_part = "".join(chr(b) if 32 <= b < 127 else "." for b in chunk)
                print(f"  {addr+i:08x}  {hex_part:<48}  {ascii_part}")
        elif command == "bt":
            show_backtrace(pid)
        else:
            print(f"Unknown command: {command}")
            print(__doc__)

    except PermissionError:
        print(f"Permission denied. Try running as root or same user as process {pid}")
        sys.exit(1)
    except ProcessLookupError:
        print(f"Process {pid} not found")
        sys.exit(1)
    finally:
        try:
            detach(pid)
        except:
            pass


if __name__ == "__main__":
    main()
