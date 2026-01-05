#!/bin/bash
#
# Quick Process Debugging Script
# Inspect a running process without GDB
#
# Usage: ./quick-debug.sh <pid> [command]
#
# Commands:
#   info    - Basic process info (default)
#   maps    - Memory mappings
#   stack   - Stack trace (kernel view)
#   fds     - Open file descriptors
#   env     - Environment variables
#   threads - Thread info
#   dump <region> - Dump memory region (heap, stack, or address range)
#

set -e

if [ $# -lt 1 ]; then
    echo "Usage: $0 <pid> [command]"
    echo ""
    echo "Commands:"
    echo "  info    - Basic process info (default)"
    echo "  maps    - Memory mappings"
    echo "  stack   - Stack trace (kernel view)"
    echo "  fds     - Open file descriptors"
    echo "  env     - Environment variables"
    echo "  threads - Thread info"
    echo "  dump <region> - Dump memory region"
    exit 1
fi

PID=$1
CMD=${2:-info}

# Verify process exists
if [ ! -d "/proc/$PID" ]; then
    echo "Error: Process $PID not found"
    exit 1
fi

case "$CMD" in
    info)
        echo "=== Process $PID Info ==="
        echo ""
        echo "--- Status ---"
        grep -E "^(Name|State|Pid|PPid|Uid|Gid|VmSize|VmRSS|Threads):" /proc/$PID/status
        echo ""
        echo "--- Executable ---"
        readlink /proc/$PID/exe
        echo ""
        echo "--- Command Line ---"
        cat /proc/$PID/cmdline | tr '\0' ' '
        echo ""
        echo ""
        echo "--- Working Directory ---"
        readlink /proc/$PID/cwd
        echo ""
        echo "--- Current Syscall ---"
        cat /proc/$PID/syscall 2>/dev/null || echo "(not available)"
        ;;

    maps)
        echo "=== Memory Mappings for PID $PID ==="
        echo ""
        echo "Address Range           Perms  Offset   Dev    Inode   Path"
        echo "--------------------------------------------------------------------------------"
        cat /proc/$PID/maps
        echo ""
        echo "Legend: r=read, w=write, x=execute, p=private, s=shared"
        ;;

    stack)
        echo "=== Kernel Stack for PID $PID ==="
        echo ""
        if [ -r /proc/$PID/stack ]; then
            cat /proc/$PID/stack
        else
            echo "(requires CAP_SYS_PTRACE or root)"
        fi
        ;;

    fds)
        echo "=== File Descriptors for PID $PID ==="
        echo ""
        ls -la /proc/$PID/fd/ 2>/dev/null || echo "(permission denied)"
        ;;

    env)
        echo "=== Environment for PID $PID ==="
        echo ""
        cat /proc/$PID/environ 2>/dev/null | tr '\0' '\n' | sort || echo "(permission denied)"
        ;;

    threads)
        echo "=== Threads for PID $PID ==="
        echo ""
        echo "TID      State  Syscall/Waiting"
        echo "-------------------------------"
        for tid in /proc/$PID/task/*; do
            TID=$(basename $tid)
            STATE=$(awk '{print $3}' $tid/stat)
            WCHAN=$(cat $tid/wchan 2>/dev/null || echo "?")
            printf "%-8s %-6s %s\n" "$TID" "$STATE" "$WCHAN"
        done
        echo ""
        echo "States: R=Running, S=Sleeping, D=Disk sleep, Z=Zombie, T=Stopped"
        ;;

    dump)
        REGION=${3:-heap}
        echo "=== Dumping '$REGION' region for PID $PID ==="

        if [[ "$REGION" == "0x"* ]]; then
            # Direct address specified
            ADDR_START=$(echo $REGION | cut -d'-' -f1)
            ADDR_END=$(echo $REGION | cut -d'-' -f2)
            if [ -z "$ADDR_END" ]; then
                SIZE=256  # Default size
                ADDR_END=$((ADDR_START + SIZE))
            fi
        else
            # Find region by name
            LINE=$(grep "\[$REGION\]" /proc/$PID/maps | head -1)
            if [ -z "$LINE" ]; then
                LINE=$(grep "$REGION" /proc/$PID/maps | head -1)
            fi
            if [ -z "$LINE" ]; then
                echo "Region '$REGION' not found in memory maps"
                echo "Available regions:"
                grep -oE '\[.*\]' /proc/$PID/maps | sort -u
                exit 1
            fi
            RANGE=$(echo $LINE | cut -d' ' -f1)
            ADDR_START=$(echo $RANGE | cut -d'-' -f1)
            ADDR_END=$(echo $RANGE | cut -d'-' -f2)
        fi

        START_DEC=$((16#${ADDR_START#0x}))
        END_DEC=$((16#${ADDR_END#0x}))
        SIZE=$((END_DEC - START_DEC))

        # Limit dump size
        MAX_SIZE=$((64 * 1024))  # 64KB max
        if [ $SIZE -gt $MAX_SIZE ]; then
            echo "Warning: Limiting dump to $MAX_SIZE bytes (region is $SIZE bytes)"
            SIZE=$MAX_SIZE
        fi

        echo "Address: 0x$ADDR_START - 0x$ADDR_END ($SIZE bytes)"
        echo ""

        # Try to read memory
        if dd if=/proc/$PID/mem bs=1 skip=$START_DEC count=$SIZE 2>/dev/null | xxd; then
            :
        else
            echo "(permission denied - need ptrace attachment or root)"
        fi
        ;;

    *)
        echo "Unknown command: $CMD"
        exit 1
        ;;
esac
