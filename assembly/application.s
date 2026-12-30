# Built by build.py with MODE_SMOKE=1 or 0. IMEM=0x80000000, DMEM=0x20000000.
# No application access to UART MMIO. Testbench reads DMEM mailbox and records.
.text
_start:
    li sp, 0x2000fff0
    la s10, mailbox
    sw zero, 0(s10)
    li t0, 1
    sw t0, 4(s10)
    call uart_init
    li t0, 0x40005000
    lw t1, 76(t0)
    sw t1, 16(s10)
    srli t2, t1, 8
    andi t2, t2, 255
    li t3, 2
    bne t2, t3, fail_monitor
    la a0, ready_msg
    li a1, 3
    li a2, 1000000
    call uart_write_buffer
    li t0, 3
    bne a0, t0, fail_smoke
    bnez a1, fail_smoke
    call wait_idle
    la s0, records
    li t0, 1
    sw t0, 0(s0)
    call monitor_begin
    li t2, 64
smoke_work:
    addi t2, t2, -1
    bnez t2, smoke_work
    mv a0, s0
    call monitor_end
    lw t0, 16(s0)
    beqz t0, fail_monitor
    lw t0, 20(s0)
    beqz t0, fail_monitor
    lw t0, 52(s0)
    bnez t0, fail_monitor
    li t0, MODE_SMOKE
    bnez t0, success

    # Empty buffer must succeed even with a zero timeout budget.
    la a0, payload
    li a1, 0
    li a2, 0
    call uart_write_buffer
    bnez a0, fail_empty
    bnez a1, fail_empty
    # Zero budget must time out without consuming RX or writing TX.
    li a0, 88
    li a1, 0
    call uart_putc_timeout
    bnez a0, fail_timeout
    li t0, -1
    bne a1, t0, fail_timeout
    li a0, 0
    call uart_getc_timeout
    li t0, -1
    bne a1, t0, fail_timeout
    # An idle RX must time out after a finite, nonzero number of polls.
    li a0, 8
    call uart_getc_timeout
    li t0, -1
    bne a1, t0, fail_timeout

    # Receive test: testbench sends 0x5a when mailbox.stage becomes 2.
    li t0, 2
    sw t0, 4(s10)
    li a0, 1000000
    call uart_getc_timeout
    bnez a1, fail_rx
    li t0, 90
    bne a0, t0, fail_rx
    sw a0, 20(s10)
    li t0, 3
    sw t0, 4(s10)

    # Three repetitions, lengths 0/1/8/16/32, ref and leaf buffer each time.
    # Order alternates by repetition to reduce deterministic order bias.
    li s1, 0
    addi s0, s0, 64
repeat_loop:
    li s2, 0
length_loop:
    la t0, lengths
    slli t1, s2, 2
    add t0, t0, t1
    lw s3, 0(t0)
    li s4, 0
method_loop:
    andi t0, s1, 1
    xor s5, s4, t0
    call wait_idle
    slli t0, s1, 8
    slli t1, s2, 2
    or t0, t0, t1
    or t0, t0, s5
    addi t0, t0, 256
    sw t0, 0(s0)
    sw s3, 4(s0)
    # Callee-saved register canaries also checked after each transfer.
    li s6, 0x13579bdf
    li s7, 0x2468ace0
    call monitor_begin
    la a0, payload
    mv a1, s3
    li a2, 1000000
    bnez s5, run_leaf
    call uart_write_buffer_ref
    j measured
run_leaf:
    call uart_write_buffer
measured:
    mv s8, a0
    mv s9, a1
    mv a0, s0
    call monitor_end
    sw s8, 8(s0)
    sw s9, 12(s0)
    bne s8, s3, fail_transfer
    bnez s9, fail_transfer
    li t0, 0x13579bdf
    bne s6, t0, fail_abi
    li t0, 0x2468ace0
    bne s7, t0, fail_abi
    li t0, 0x2000fff0
    bne sp, t0, fail_abi
    lw t0, 52(s0)
    bnez t0, fail_bus
    addi s0, s0, 64
    lw t0, 8(s10)
    addi t0, t0, 1
    sw t0, 8(s10)
    addi s4, s4, 1
    li t0, 2
    blt s4, t0, method_loop
    addi s2, s2, 1
    li t0, 5
    blt s2, t0, length_loop
    addi s1, s1, 1
    li t0, 3
    blt s1, t0, repeat_loop

    # FIFO pressure: one poll per byte guarantees bounded partial transfer
    # before a 32-byte buffer fits in the 16-byte FIFO. No baud-rate change.
    call wait_idle
    la a0, payload
    li a1, 32
    li a2, 1
    call uart_write_buffer
    sw a0, 24(s10)
    sw a1, 28(s10)
    li t0, -1
    bne a1, t0, fail_partial
    beqz a0, fail_partial
    li t0, 32
    bgeu a0, t0, fail_partial
    call wait_idle
success:
    li t0, 99
    sw t0, 4(s10)
    li t0, 1
    sw t0, 0(s10)
done:
    j done
fail_monitor:
    li a0, 10
    j fail
fail_smoke:
    li a0, 11
    j fail
fail_empty:
    li a0, 12
    j fail
fail_timeout:
    li a0, 13
    j fail
fail_rx:
    li a0, 14
    j fail
fail_transfer:
    li a0, 15
    j fail
fail_abi:
    li a0, 16
    j fail
fail_bus:
    li a0, 17
    j fail
fail_partial:
    li a0, 18
fail:
    sw a0, 0(s10)
    j done

# Test orchestration helper. Actual UART access stays inside the HAL.
# FIFO empty does not imply shift-register empty: wait > one 9600-baud 8N1 frame.
# mcycle here is the REAL core CSR in RTL, used only outside timed intervals.
wait_idle:
    addi sp, sp, -16
    sw ra, 12(sp)
    li a0, 10000000
    call uart_wait_tx_empty
    bnez a1, idle_fail
    csrr t0, mcycle
idle_guard:
    csrr t1, mcycle
    sub t1, t1, t0
    li t2, 110000
    bltu t1, t2, idle_guard
    lw ra, 12(sp)
    addi sp, sp, 16
    ret
idle_fail:
    li a0, 19
    j fail

.data
.align 2
mailbox:
    .space 64
records:
    .space 2048
lengths:
    .word 0, 1, 8, 16, 32
ready_msg:
    .ascii "H2\n"
payload:
    .ascii "0123456789ABCDEFGHIJKLMNOPQRSTUV"
