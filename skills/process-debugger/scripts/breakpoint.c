/**
 * Breakpoint Implementation Example
 *
 * Demonstrates how to set and manage software breakpoints using ptrace.
 * This is the core mechanism used by GDB and other debuggers.
 *
 * Compile: gcc -o breakpoint breakpoint.c
 * Usage: ./breakpoint <pid> <hex_address>
 *
 * Example:
 *   # Find address of main in a running program
 *   nm /proc/1234/exe | grep " T main"
 *   # Set breakpoint
 *   ./breakpoint 1234 0x401150
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <errno.h>
#include <signal.h>
#include <sys/ptrace.h>
#include <sys/wait.h>
#include <sys/user.h>
#include <unistd.h>

#define INT3_OPCODE 0xCC
#define MAX_BREAKPOINTS 32

typedef struct {
    uint64_t addr;
    uint64_t orig_data;
    int enabled;
} breakpoint_t;

static breakpoint_t breakpoints[MAX_BREAKPOINTS];
static int num_breakpoints = 0;
static volatile int running = 1;

void sigint_handler(int sig) {
    running = 0;
}

/**
 * Set a software breakpoint at the given address
 */
int set_breakpoint(pid_t pid, uint64_t addr) {
    if (num_breakpoints >= MAX_BREAKPOINTS) {
        fprintf(stderr, "Maximum breakpoints reached\n");
        return -1;
    }

    // Read the original instruction
    errno = 0;
    long data = ptrace(PTRACE_PEEKTEXT, pid, (void*)addr, NULL);
    if (data == -1 && errno != 0) {
        perror("PTRACE_PEEKTEXT");
        return -1;
    }

    // Save breakpoint info
    breakpoint_t *bp = &breakpoints[num_breakpoints];
    bp->addr = addr;
    bp->orig_data = data;
    bp->enabled = 1;
    num_breakpoints++;

    // Replace first byte with INT3 (0xCC)
    uint64_t trap_data = (data & ~0xFF) | INT3_OPCODE;
    if (ptrace(PTRACE_POKETEXT, pid, (void*)addr, (void*)trap_data) == -1) {
        perror("PTRACE_POKETEXT");
        num_breakpoints--;
        return -1;
    }

    printf("[*] Breakpoint %d set at 0x%lx\n", num_breakpoints, addr);
    printf("    Original byte: 0x%02lx -> INT3 (0xcc)\n", data & 0xFF);

    return num_breakpoints - 1;
}

/**
 * Find breakpoint by address
 */
breakpoint_t* find_breakpoint(uint64_t addr) {
    for (int i = 0; i < num_breakpoints; i++) {
        if (breakpoints[i].addr == addr && breakpoints[i].enabled) {
            return &breakpoints[i];
        }
    }
    return NULL;
}

/**
 * Disable a breakpoint (restore original instruction)
 */
int disable_breakpoint(pid_t pid, breakpoint_t *bp) {
    if (!bp->enabled) return 0;

    if (ptrace(PTRACE_POKETEXT, pid, (void*)bp->addr, (void*)bp->orig_data) == -1) {
        perror("PTRACE_POKETEXT (disable)");
        return -1;
    }

    bp->enabled = 0;
    printf("[*] Breakpoint at 0x%lx disabled\n", bp->addr);
    return 0;
}

/**
 * Enable a breakpoint (insert INT3 again)
 */
int enable_breakpoint(pid_t pid, breakpoint_t *bp) {
    if (bp->enabled) return 0;

    uint64_t trap_data = (bp->orig_data & ~0xFF) | INT3_OPCODE;
    if (ptrace(PTRACE_POKETEXT, pid, (void*)bp->addr, (void*)trap_data) == -1) {
        perror("PTRACE_POKETEXT (enable)");
        return -1;
    }

    bp->enabled = 1;
    return 0;
}

/**
 * Handle breakpoint hit - restore, single-step, re-enable
 */
int handle_breakpoint(pid_t pid, uint64_t addr) {
    breakpoint_t *bp = find_breakpoint(addr);
    if (!bp) {
        printf("[!] Hit unknown breakpoint at 0x%lx\n", addr);
        return -1;
    }

    printf("\n[*] BREAKPOINT HIT at 0x%lx\n", addr);

    // Get current registers
    struct user_regs_struct regs;
    if (ptrace(PTRACE_GETREGS, pid, NULL, &regs) == -1) {
        perror("PTRACE_GETREGS");
        return -1;
    }

    // Print register state
    printf("    Registers:\n");
    printf("      RIP: 0x%llx  RSP: 0x%llx  RBP: 0x%llx\n",
           regs.rip, regs.rsp, regs.rbp);
    printf("      RAX: 0x%llx  RBX: 0x%llx  RCX: 0x%llx  RDX: 0x%llx\n",
           regs.rax, regs.rbx, regs.rcx, regs.rdx);
    printf("      RDI: 0x%llx  RSI: 0x%llx\n", regs.rdi, regs.rsi);

    // RIP points past INT3, move back to breakpoint address
    regs.rip = addr;
    if (ptrace(PTRACE_SETREGS, pid, NULL, &regs) == -1) {
        perror("PTRACE_SETREGS");
        return -1;
    }

    // Restore original instruction
    disable_breakpoint(pid, bp);

    // Single-step to execute the original instruction
    if (ptrace(PTRACE_SINGLESTEP, pid, NULL, NULL) == -1) {
        perror("PTRACE_SINGLESTEP");
        return -1;
    }

    int status;
    waitpid(pid, &status, 0);

    // Re-enable breakpoint
    enable_breakpoint(pid, bp);

    return 0;
}

/**
 * Print usage information
 */
void usage(const char *prog) {
    printf("Usage: %s <pid> <hex_address>\n\n", prog);
    printf("Set a software breakpoint and wait for it to be hit.\n");
    printf("Press Ctrl+C to stop and detach.\n\n");
    printf("Example:\n");
    printf("  %s 1234 0x401150\n", prog);
}

int main(int argc, char *argv[]) {
    if (argc < 3) {
        usage(argv[0]);
        return 1;
    }

    pid_t pid = atoi(argv[1]);
    uint64_t bp_addr = strtoull(argv[2], NULL, 0);

    if (pid <= 0) {
        fprintf(stderr, "Invalid PID: %s\n", argv[1]);
        return 1;
    }

    if (bp_addr == 0) {
        fprintf(stderr, "Invalid address: %s\n", argv[2]);
        return 1;
    }

    printf("[*] Attaching to process %d\n", pid);

    // Attach to the target process
    if (ptrace(PTRACE_ATTACH, pid, NULL, NULL) == -1) {
        perror("PTRACE_ATTACH");
        return 1;
    }

    // Wait for process to stop
    int status;
    waitpid(pid, &status, 0);

    if (!WIFSTOPPED(status)) {
        fprintf(stderr, "Process did not stop as expected\n");
        ptrace(PTRACE_DETACH, pid, NULL, NULL);
        return 1;
    }

    printf("[*] Attached, process stopped by signal %d\n", WSTOPSIG(status));

    // Set the breakpoint
    if (set_breakpoint(pid, bp_addr) < 0) {
        ptrace(PTRACE_DETACH, pid, NULL, NULL);
        return 1;
    }

    // Set up signal handler for clean exit
    signal(SIGINT, sigint_handler);

    // Continue execution
    printf("[*] Continuing execution... (Ctrl+C to stop)\n");
    ptrace(PTRACE_CONT, pid, NULL, NULL);

    // Wait for events
    while (running) {
        pid_t wpid = waitpid(pid, &status, WNOHANG);

        if (wpid == -1) {
            if (errno == ECHILD) {
                printf("[*] Process exited\n");
                break;
            }
            perror("waitpid");
            break;
        }

        if (wpid == 0) {
            usleep(10000);  // Sleep 10ms
            continue;
        }

        if (WIFEXITED(status)) {
            printf("[*] Process exited with code %d\n", WEXITSTATUS(status));
            break;
        }

        if (WIFSIGNALED(status)) {
            printf("[*] Process killed by signal %d\n", WTERMSIG(status));
            break;
        }

        if (WIFSTOPPED(status)) {
            int sig = WSTOPSIG(status);

            if (sig == SIGTRAP) {
                // Breakpoint or single-step
                struct user_regs_struct regs;
                ptrace(PTRACE_GETREGS, pid, NULL, &regs);

                // Check if this is our breakpoint (RIP will be past INT3)
                uint64_t stop_addr = regs.rip - 1;
                breakpoint_t *bp = find_breakpoint(stop_addr);

                if (bp) {
                    handle_breakpoint(pid, stop_addr);
                    printf("[*] Continuing...\n");
                    ptrace(PTRACE_CONT, pid, NULL, NULL);
                } else {
                    printf("[*] SIGTRAP at 0x%llx (not our breakpoint)\n", regs.rip);
                    ptrace(PTRACE_CONT, pid, NULL, NULL);
                }
            } else {
                printf("[*] Stopped by signal %d, forwarding...\n", sig);
                ptrace(PTRACE_CONT, pid, NULL, (void*)(long)sig);
            }
        }
    }

    // Clean up - disable all breakpoints and detach
    printf("\n[*] Cleaning up...\n");
    for (int i = 0; i < num_breakpoints; i++) {
        if (breakpoints[i].enabled) {
            disable_breakpoint(pid, &breakpoints[i]);
        }
    }

    ptrace(PTRACE_DETACH, pid, NULL, NULL);
    printf("[*] Detached from process %d\n", pid);

    return 0;
}
