# /proc Filesystem for Process Debugging

The `/proc` filesystem is a virtual filesystem that provides a window into the kernel's view of running processes.

## Process-Specific Files

For each process with PID, the following files exist under `/proc/[pid]/`:

### Memory and Mappings

#### /proc/[pid]/maps
Shows the memory mapping of the process.

```bash
cat /proc/$(pgrep myapp)/maps
```

**Output format:**
```
address           perms offset  dev   inode      pathname
00400000-00452000 r-xp 00000000 08:02 173521     /usr/bin/myapp
00651000-00652000 r--p 00051000 08:02 173521     /usr/bin/myapp
00652000-00653000 rw-p 00052000 08:02 173521     /usr/bin/myapp
00e03000-00e24000 rw-p 00000000 00:00 0          [heap]
7f5b58c00000-7f5b58dc3000 r-xp 00000000 08:02 659        /lib64/libc.so.6
7f5b59200000-7f5b59400000 rw-p 00000000 00:00 0
7ffca12df000-7ffca1300000 rw-p 00000000 00:00 0          [stack]
7ffca13fe000-7ffca1400000 r-xp 00000000 00:00 0          [vdso]
```

**Permissions:**
- `r` - readable
- `w` - writable
- `x` - executable
- `p` - private (copy-on-write)
- `s` - shared

**Special mappings:**
- `[heap]` - Process heap
- `[stack]` - Main thread stack
- `[vdso]` - Virtual dynamic shared object
- `[vvar]` - Virtual variable page
- `[vsyscall]` - Virtual system call page

#### /proc/[pid]/mem
Direct access to process virtual memory.

**Reading memory:**
```bash
#!/bin/bash
PID=$1
ADDR=$2  # Hex address
SIZE=$3  # Bytes to read

# Convert hex to decimal for dd
OFFSET=$((ADDR))

# Requires ptrace attachment or root
dd if=/proc/$PID/mem bs=1 skip=$OFFSET count=$SIZE 2>/dev/null | xxd
```

**Python example:**
```python
import os

def read_process_memory(pid, address, size):
    """Read memory from a process. Requires appropriate permissions."""
    mem_path = f"/proc/{pid}/mem"

    with open(mem_path, 'rb') as mem:
        mem.seek(address)
        return mem.read(size)

def write_process_memory(pid, address, data):
    """Write memory to a process. Requires appropriate permissions."""
    mem_path = f"/proc/{pid}/mem"

    with open(mem_path, 'r+b') as mem:
        mem.seek(address)
        mem.write(data)
```

#### /proc/[pid]/smaps
Detailed memory mapping with sizes:

```
00400000-00452000 r-xp 00000000 08:02 173521    /usr/bin/myapp
Size:                328 kB
Rss:                 248 kB
Pss:                 248 kB
Shared_Clean:          0 kB
Shared_Dirty:          0 kB
Private_Clean:       248 kB
Private_Dirty:         0 kB
Referenced:          248 kB
Anonymous:             0 kB
```

### Process State

#### /proc/[pid]/status
Human-readable process status:

```bash
cat /proc/$$/status
```

Key fields:
```
Name:   bash
State:  S (sleeping)
Pid:    12345
PPid:   12344
Uid:    1000    1000    1000    1000
Gid:    1000    1000    1000    1000
VmPeak: 123456 kB
VmSize: 123456 kB
VmRSS:  12345 kB
Threads: 1
```

#### /proc/[pid]/stat
Machine-readable stats (single line, space-separated):

```
pid (comm) state ppid pgrp session tty_nr tpgid flags minflt cminflt
majflt cmajflt utime stime cutime cstime priority nice num_threads
itrealvalue starttime vsize rss rsslim startcode endcode startstack
kstkesp kstkeip signal blocked sigignore sigcatch wchan nswap cnswap
exit_signal processor rt_priority policy ...
```

**Parse example (bash):**
```bash
read -r pid comm state ppid _ < /proc/$$/stat
echo "PID: $pid, Command: $comm, State: $state, Parent: $ppid"
```

#### /proc/[pid]/statm
Memory statistics in pages:

```
size resident shared text lib data dt
```

- `size` - Total program size (pages)
- `resident` - Resident set size (pages)
- `shared` - Shared pages
- `text` - Text (code) pages
- `data` - Data + stack pages

Convert to bytes: multiply by page size (`getconf PAGESIZE`, usually 4096)

### File Descriptors

#### /proc/[pid]/fd/
Directory containing symbolic links to open files:

```bash
ls -la /proc/$$/fd/
```

```
0 -> /dev/pts/0      # stdin
1 -> /dev/pts/0      # stdout
2 -> /dev/pts/0      # stderr
3 -> socket:[12345]  # network socket
4 -> /var/log/app.log
```

#### /proc/[pid]/fdinfo/[fd]
Detailed info about each file descriptor:

```bash
cat /proc/$$/fdinfo/0
```

```
pos:    0
flags:  0100002
mnt_id: 28
```

### Executable and Environment

#### /proc/[pid]/exe
Symbolic link to the executable:

```bash
readlink /proc/$$/exe
# /bin/bash
```

#### /proc/[pid]/cmdline
Command line arguments (null-separated):

```bash
cat /proc/$$/cmdline | tr '\0' ' '
# /bin/bash --login
```

#### /proc/[pid]/environ
Environment variables (null-separated):

```bash
cat /proc/$$/environ | tr '\0' '\n' | head
```

#### /proc/[pid]/cwd
Current working directory:

```bash
readlink /proc/$$/cwd
# /home/user
```

### Stack and CPU

#### /proc/[pid]/stack
Kernel stack trace (requires CAP_SYS_PTRACE):

```bash
cat /proc/$$/stack
```

```
[<0>] do_wait+0x1ab/0x230
[<0>] kernel_wait4+0x89/0x130
[<0>] __x64_sys_wait4+0x55/0x60
```

#### /proc/[pid]/syscall
Current system call info:

```bash
cat /proc/$$/syscall
```

```
0 0x1 0x7f123456 0x1000 0x0 0x0 0x0 0x7fff12345678 0x7f12345678
```
Format: `syscall_number arg1 arg2 arg3 arg4 arg5 arg6 stack_pointer program_counter`

### Threads

#### /proc/[pid]/task/
Directory containing subdirectories for each thread:

```bash
ls /proc/$$/task/
# 12345  12346  12347
```

Each thread directory has the same structure as the main `/proc/[pid]/`.

## Useful Shell Commands for Debugging

### Find function address in running process
```bash
# Get base address of executable
BASE=$(grep -m1 r-xp /proc/$PID/maps | cut -d'-' -f1)

# If binary is PIE, add offset from nm/objdump
OFFSET=$(nm /proc/$PID/exe | grep " T main" | cut -d' ' -f1)
ACTUAL_ADDR=$((0x$BASE + 0x$OFFSET))
```

### Dump specific memory region
```bash
#!/bin/bash
PID=$1
REGION=$2  # e.g., "heap" or "stack" or "libc"

# Find region in maps
LINE=$(grep "$REGION" /proc/$PID/maps | head -1)
START=$(echo $LINE | cut -d'-' -f1)
END=$(echo $LINE | cut -d' ' -f1 | cut -d'-' -f2)

START_DEC=$((16#$START))
END_DEC=$((16#$END))
SIZE=$((END_DEC - START_DEC))

echo "Dumping $SIZE bytes from 0x$START to 0x$END"
dd if=/proc/$PID/mem bs=1 skip=$START_DEC count=$SIZE 2>/dev/null > dump.bin
```

### Watch for new mappings
```bash
#!/bin/bash
PID=$1
while true; do
    NEW=$(cat /proc/$PID/maps | md5sum)
    if [ "$NEW" != "$OLD" ]; then
        echo "Memory map changed:"
        diff <(echo "$OLD_MAPS") <(cat /proc/$PID/maps) || true
        OLD="$NEW"
        OLD_MAPS=$(cat /proc/$PID/maps)
    fi
    sleep 0.1
done
```

### Get thread info
```bash
for tid in /proc/$PID/task/*; do
    TID=$(basename $tid)
    STATE=$(cat $tid/stat | awk '{print $3}')
    WCHAN=$(cat $tid/wchan 2>/dev/null || echo "N/A")
    echo "Thread $TID: state=$STATE wchan=$WCHAN"
done
```

## /proc System-Wide Info

### /proc/sys/kernel/yama/ptrace_scope
Controls ptrace restrictions:
- `0` - Classic behavior (any process can trace children)
- `1` - Restricted (only direct parents can trace children)
- `2` - Admin-only (CAP_SYS_PTRACE required)
- `3` - Disabled (no ptrace allowed)

### /proc/kallsyms
Kernel symbol addresses (useful for kernel debugging):

```bash
grep sys_open /proc/kallsyms
# ffffffff81234567 T __x64_sys_open
```

### /proc/modules
Loaded kernel modules:

```bash
cat /proc/modules | head
# module_name size used_count dependencies state address
```
