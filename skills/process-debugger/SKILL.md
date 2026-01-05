---
name: process-debugger
description: Manual process debugging skill using ptrace and /proc filesystem. Use when debugging running processes, setting breakpoints, inspecting memory/registers, or performing GDB-like operations without needing GDB installed. Works on any Linux system with standard kernel interfaces.
---

# Process Debugger Skill

This skill enables manual process debugging using Linux kernel interfaces (ptrace, /proc filesystem) without requiring GDB or any external debugger. You can attach to processes, set breakpoints, inspect memory and registers, and control execution flow.

## Core Capabilities

1. **Process Attachment** - Attach to running processes as a tracer
2. **Breakpoints** - Set software breakpoints by replacing instructions with INT3 (0xCC)
3. **Memory Inspection** - Read/write process memory via /proc/[pid]/mem
4. **Register Access** - Read and modify CPU registers
5. **Execution Control** - Single-step, continue, and stop process execution
6. **Memory Mapping** - Analyze process memory layout via /proc/[pid]/maps

## Quick Reference

### Attach to a Process
```c
#include <sys/ptrace.h>
ptrace(PTRACE_ATTACH, pid, NULL, NULL);
waitpid(pid, &status, 0);  // Wait for process to stop
```

### Read Memory
```bash
# Via /proc (requires ptrace attachment or root)
dd if=/proc/$PID/mem bs=1 skip=$((0x ADDRESS)) count=BYTES 2>/dev/null | xxd
```

### Read Registers
```c
struct user_regs_struct regs;
ptrace(PTRACE_GETREGS, pid, NULL, &regs);
// regs.rip = instruction pointer (x86_64)
// regs.rsp = stack pointer
// regs.rax, rbx, rcx, rdx... = general purpose
```

### Set Software Breakpoint
```c
// 1. Save original instruction
long orig = ptrace(PTRACE_PEEKTEXT, pid, addr, NULL);
// 2. Replace first byte with INT3 (0xCC)
long trap = (orig & ~0xFF) | 0xCC;
ptrace(PTRACE_POKETEXT, pid, addr, trap);
// 3. Continue execution
ptrace(PTRACE_CONT, pid, NULL, NULL);
// 4. Wait for breakpoint hit (SIGTRAP)
waitpid(pid, &status, 0);
```

### Continue After Breakpoint
```c
// 1. Restore original instruction
ptrace(PTRACE_POKETEXT, pid, addr, orig);
// 2. Rewind instruction pointer by 1 (past INT3)
regs.rip -= 1;
ptrace(PTRACE_SETREGS, pid, NULL, &regs);
// 3. Single-step to execute original instruction
ptrace(PTRACE_SINGLESTEP, pid, NULL, NULL);
waitpid(pid, &status, 0);
// 4. Re-insert breakpoint if needed
ptrace(PTRACE_POKETEXT, pid, addr, trap);
// 5. Continue
ptrace(PTRACE_CONT, pid, NULL, NULL);
```

### Detach from Process
```c
ptrace(PTRACE_DETACH, pid, NULL, NULL);
```

## Memory Map Analysis

Read `/proc/[pid]/maps` to understand process memory layout:

```
address           perms offset  dev   inode   pathname
08048000-08049000 r-xp 00000000 08:01 123456  /bin/program   # Code segment
08049000-0804a000 rw-p 00001000 08:01 123456  /bin/program   # Data segment
0804a000-0806b000 rw-p 00000000 00:00 0       [heap]
b7e00000-b7f00000 r-xp 00000000 08:01 789012  /lib/libc.so.6
bffdf000-c0000000 rw-p 00000000 00:00 0       [stack]
```

**Permission flags:**
- `r` = readable, `w` = writable, `x` = executable
- `p` = private (copy-on-write), `s` = shared

## Debugging Workflow

### 1. Identify Target
```bash
# Find process by name
pgrep -f "process_name"
# Or list all with details
ps aux | grep process_name
```

### 2. Analyze Memory Layout
```bash
cat /proc/$PID/maps
```

### 3. Find Code Location
Use `objdump`, `nm`, or read ELF headers to find function addresses:
```bash
objdump -d /path/to/binary | grep -A 20 "<function_name>"
nm /path/to/binary | grep function_name
```

### 4. Attach and Debug
Use the ptrace operations described above or the provided scripts.

## Important Considerations

1. **Permissions**: You need CAP_SYS_PTRACE capability or must be the process owner
2. **ASLR**: Address Space Layout Randomization changes addresses on each run. Read `/proc/[pid]/maps` for actual runtime addresses
3. **PIE**: Position Independent Executables have randomized base addresses
4. **Security Modules**: SELinux/AppArmor may restrict ptrace access

## Error Handling

| Error | Cause | Solution |
|-------|-------|----------|
| EPERM | Permission denied | Run as root or same user |
| ESRCH | No such process | Verify PID exists |
| EIO | I/O error on /proc/mem | Address not mapped - check maps |
| EBUSY | Another tracer attached | Only one tracer per process |

## Architecture-Specific Notes

### x86_64 Registers
- `rip` - Instruction pointer
- `rsp` - Stack pointer
- `rbp` - Base pointer
- `rax` - Return value / syscall number
- `rdi, rsi, rdx, rcx, r8, r9` - Function arguments

### x86 (32-bit) Registers
- `eip` - Instruction pointer
- `esp` - Stack pointer
- `eax` - Return value / syscall number
- Arguments on stack

### ARM64 Registers
- `pc` - Program counter
- `sp` - Stack pointer
- `x0-x7` - Function arguments
- `x0` - Return value

## See Also

- `references/PTRACE_GUIDE.md` - Complete ptrace API reference
- `references/PROC_FILESYSTEM.md` - /proc filesystem details
- `scripts/attach.py` - Python script for process attachment
- `scripts/breakpoint.c` - C example for breakpoint handling
