# uBee_monitor revision 2, frozen coherent readout. No UART printing while timed.
# Record layout 64 bytes: id,len,return,status,cycles,retired,stall,axi_wait,
# branch,mispredict,load,store,mem_wait,bus_error,irq,reserved.
.equ MON_BASE, 0x40005000
monitor_begin:
    li t0, MON_BASE
    li t1, 4
    sw t1, 0(t0)
    li t1, 1
    sw t1, 0(t0)
    ret

# a0=record pointer. Freeze first, then read stable counters.
monitor_end:
    li t0, MON_BASE
    li t1, 2
    sw t1, 0(t0)
    lw t1, 4(t0)
    sw t1, 16(a0)
    lw t1, 8(t0)
    sw t1, 20(a0)
    lw t1, 12(t0)
    sw t1, 24(a0)
    lw t1, 52(t0)
    sw t1, 28(a0)
    lw t1, 32(t0)
    sw t1, 32(a0)
    lw t1, 40(t0)
    sw t1, 36(a0)
    lw t1, 80(t0)
    sw t1, 40(a0)
    lw t1, 84(t0)
    sw t1, 44(a0)
    lw t1, 92(t0)
    sw t1, 48(a0)
    lw t1, 56(t0)
    sw t1, 52(a0)
    lw t1, 60(t0)
    sw t1, 56(a0)
    ret
