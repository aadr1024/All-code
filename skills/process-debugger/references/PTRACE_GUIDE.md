# Complete ptrace API Reference

The `ptrace()` system call provides process tracing capabilities - the foundation of all debuggers on Linux.

## Synopsis

```c
#include <sys/ptrace.h>

long ptrace(enum __ptrace_request request, pid_t pid,
            void *addr, void *data);
```

## Request Types

### Tracing Control

| Request | Description |
|---------|-------------|
| `PTRACE_TRACEME` | Mark current process as tracee (called by child) |
| `PTRACE_ATTACH` | Attach to existing process as tracer |
| `PTRACE_SEIZE` | Attach without stopping the process |
| `PTRACE_DETACH` | Detach from tracee, optionally delivering signal |
| `PTRACE_KILL` | Send SIGKILL to tracee (deprecated, use kill()) |

### Execution Control

| Request | Description |
|---------|-------------|
| `PTRACE_CONT` | Resume stopped tracee, optionally delivering signal |
| `PTRACE_SINGLESTEP` | Execute one instruction then stop |
| `PTRACE_SYSCALL` | Stop at next syscall entry/exit |
| `PTRACE_LISTEN` | Resume for wait/signal without executing |
| `PTRACE_INTERRUPT` | Stop a seized tracee |

### Memory Access

| Request | Description |
|---------|-------------|
| `PTRACE_PEEKTEXT` | Read word at address (code) |
| `PTRACE_PEEKDATA` | Read word at address (data) - same as PEEKTEXT on Linux |
| `PTRACE_PEEKUSER` | Read word from USER area |
| `PTRACE_POKETEXT` | Write word at address (code) |
| `PTRACE_POKEDATA` | Write word at address (data) - same as POKETEXT on Linux |
| `PTRACE_POKEUSER` | Write word to USER area |

### Register Access

| Request | Description |
|---------|-------------|
| `PTRACE_GETREGS` | Get general-purpose registers |
| `PTRACE_SETREGS` | Set general-purpose registers |
| `PTRACE_GETFPREGS` | Get floating-point registers |
| `PTRACE_SETFPREGS` | Set floating-point registers |
| `PTRACE_GETREGSET` | Get register set (flexible, architecture-independent) |
| `PTRACE_SETREGSET` | Set register set |

### Signal Handling

| Request | Description |
|---------|-------------|
| `PTRACE_GETSIGINFO` | Get signal info that caused stop |
| `PTRACE_SETSIGINFO` | Set signal info for delivery |
| `PTRACE_GETSIGMASK` | Get blocked signals mask |
| `PTRACE_SETSIGMASK` | Set blocked signals mask |

### Advanced Options

| Request | Description |
|---------|-------------|
| `PTRACE_SETOPTIONS` | Set tracing options |
| `PTRACE_GETEVENTMSG` | Get event message (fork pid, exit status, etc.) |

## Options (for PTRACE_SETOPTIONS)

```c
PTRACE_O_EXITKILL      // Send SIGKILL to tracee if tracer exits
PTRACE_O_TRACECLONE    // Stop at clone()
PTRACE_O_TRACEEXEC     // Stop at execve()
PTRACE_O_TRACEFORK     // Stop at fork()
PTRACE_O_TRACEVFORK    // Stop at vfork()
PTRACE_O_TRACEEXIT     // Stop at exit()
PTRACE_O_TRACESYSGOOD  // Set bit 7 in signal for syscall stops
PTRACE_O_TRACESECCOMP  // Stop on seccomp SECCOMP_RET_TRACE
```

## Complete Attach Example

```c
#include <stdio.h>
#include <stdlib.h>
#include <sys/ptrace.h>
#include <sys/wait.h>
#include <sys/user.h>
#include <unistd.h>

int main(int argc, char *argv[]) {
    if (argc != 2) {
        fprintf(stderr, "Usage: %s <pid>\n", argv[0]);
        return 1;
    }

    pid_t pid = atoi(argv[1]);
    int status;

    // Attach to the process
    if (ptrace(PTRACE_ATTACH, pid, NULL, NULL) == -1) {
        perror("PTRACE_ATTACH");
        return 1;
    }

    // Wait for the process to stop
    waitpid(pid, &status, 0);

    if (WIFSTOPPED(status)) {
        printf("Process %d stopped by signal %d\n",
               pid, WSTOPSIG(status));

        // Get registers
        struct user_regs_struct regs;
        ptrace(PTRACE_GETREGS, pid, NULL, &regs);

        #ifdef __x86_64__
        printf("RIP: 0x%llx\n", regs.rip);
        printf("RSP: 0x%llx\n", regs.rsp);
        printf("RAX: 0x%llx\n", regs.rax);
        #else
        printf("EIP: 0x%lx\n", regs.eip);
        printf("ESP: 0x%lx\n", regs.esp);
        printf("EAX: 0x%lx\n", regs.eax);
        #endif

        // Read instruction at current IP
        long inst = ptrace(PTRACE_PEEKTEXT, pid,
                          (void*)regs.rip, NULL);
        printf("Instruction bytes: %016lx\n", inst);
    }

    // Detach
    ptrace(PTRACE_DETACH, pid, NULL, NULL);
    printf("Detached from %d\n", pid);

    return 0;
}
```

## Setting Breakpoints - Complete Example

```c
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ptrace.h>
#include <sys/wait.h>
#include <sys/user.h>
#include <unistd.h>

typedef struct {
    unsigned long addr;
    long orig_data;
    int enabled;
} breakpoint_t;

// Set a software breakpoint
int set_breakpoint(pid_t pid, breakpoint_t *bp, unsigned long addr) {
    bp->addr = addr;

    // Save original instruction
    bp->orig_data = ptrace(PTRACE_PEEKTEXT, pid, (void*)addr, NULL);
    if (bp->orig_data == -1) {
        perror("PTRACE_PEEKTEXT");
        return -1;
    }

    // Replace first byte with INT3 (0xCC)
    long trap_data = (bp->orig_data & ~0xFF) | 0xCC;

    if (ptrace(PTRACE_POKETEXT, pid, (void*)addr, (void*)trap_data) == -1) {
        perror("PTRACE_POKETEXT");
        return -1;
    }

    bp->enabled = 1;
    printf("Breakpoint set at 0x%lx\n", addr);
    return 0;
}

// Disable breakpoint (restore original instruction)
int disable_breakpoint(pid_t pid, breakpoint_t *bp) {
    if (!bp->enabled) return 0;

    if (ptrace(PTRACE_POKETEXT, pid, (void*)bp->addr,
               (void*)bp->orig_data) == -1) {
        perror("PTRACE_POKETEXT");
        return -1;
    }

    bp->enabled = 0;
    return 0;
}

// Continue after hitting breakpoint
int continue_from_breakpoint(pid_t pid, breakpoint_t *bp) {
    struct user_regs_struct regs;
    int status;

    // Get current registers
    ptrace(PTRACE_GETREGS, pid, NULL, &regs);

    // RIP points past INT3, move back to breakpoint address
    #ifdef __x86_64__
    regs.rip = bp->addr;
    #else
    regs.eip = bp->addr;
    #endif
    ptrace(PTRACE_SETREGS, pid, NULL, &regs);

    // Restore original instruction
    disable_breakpoint(pid, bp);

    // Single-step past the original instruction
    ptrace(PTRACE_SINGLESTEP, pid, NULL, NULL);
    waitpid(pid, &status, 0);

    // Re-enable breakpoint
    long trap_data = (bp->orig_data & ~0xFF) | 0xCC;
    ptrace(PTRACE_POKETEXT, pid, (void*)bp->addr, (void*)trap_data);
    bp->enabled = 1;

    // Continue execution
    ptrace(PTRACE_CONT, pid, NULL, NULL);

    return 0;
}
```

## Wait Status Macros

When waiting for tracee events, use these macros:

```c
WIFEXITED(status)    // True if process exited normally
WEXITSTATUS(status)  // Exit code (if WIFEXITED)
WIFSIGNALED(status)  // True if process killed by signal
WTERMSIG(status)     // Signal that killed process (if WIFSIGNALED)
WIFSTOPPED(status)   // True if process is stopped
WSTOPSIG(status)     // Signal that stopped process (if WIFSTOPPED)
WIFCONTINUED(status) // True if process was continued
```

## Signal Numbers for Debugging

| Signal | Number | Meaning in Debugging Context |
|--------|--------|------------------------------|
| SIGTRAP | 5 | Breakpoint hit, single-step complete |
| SIGSTOP | 19 | Process stopped (initial attach) |
| SIGSEGV | 11 | Segmentation fault |
| SIGILL | 4 | Illegal instruction |
| SIGBUS | 7 | Bus error |
| SIGFPE | 8 | Floating-point exception |

## Common Errors

| errno | Meaning |
|-------|---------|
| EPERM | Permission denied (not owner, no capability) |
| ESRCH | Process doesn't exist or is zombie |
| EIO | Invalid address for PEEK/POKE |
| EBUSY | Another tracer is attached |
| EFAULT | Invalid memory access in tracer |

## Security Requirements

1. **Same User**: Non-root can only trace processes with same real UID
2. **CAP_SYS_PTRACE**: Capability to trace any process
3. **Yama LSM**: `/proc/sys/kernel/yama/ptrace_scope` controls restrictions
   - 0: Classic ptrace permissions
   - 1: Restricted to descendants (parent can trace child)
   - 2: Admin-only (CAP_SYS_PTRACE required)
   - 3: No ptrace allowed

Check current setting:
```bash
cat /proc/sys/kernel/yama/ptrace_scope
```
