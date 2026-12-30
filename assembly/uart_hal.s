# UART Lite HAL, RV32IM. a0/a1 return value/status; status 0=OK, -1=timeout.
# Timeout arguments are maximum STATUS-register polls, not milliseconds.
# Only this file accesses UART registers. s0-s11 and sp are preserved.
.equ UART_BASE, 0x60000000
.equ UART_RX, 0
.equ UART_TX, 4
.equ UART_STATUS, 8
.equ UART_CONTROL, 12

uart_init:
    li t0, UART_BASE
    li t1, 3
    sw t1, UART_CONTROL(t0)
    li a0, 0
    ret

uart_status:
    li t0, UART_BASE
    lw a0, UART_STATUS(t0)
    ret

# a0=byte, a1=poll budget. a0=1 if accepted, 0 if not; a1=status.
uart_putc_timeout:
    li t0, UART_BASE
    mv t2, a1
upt_poll:
    beqz t2, upt_timeout
    lw t1, UART_STATUS(t0)
    addi t2, t2, -1
    andi t1, t1, 8
    bnez t1, upt_poll
    andi a0, a0, 255
    sw a0, UART_TX(t0)
    li a0, 1
    li a1, 0
    ret
upt_timeout:
    li a0, 0
    li a1, -1
    ret

# a0=poll budget. a0=received byte (0 on timeout), a1=status.
uart_getc_timeout:
    li t0, UART_BASE
ugt_poll:
    beqz a0, ugt_timeout
    lw t1, UART_STATUS(t0)
    addi a0, a0, -1
    andi t1, t1, 1
    beqz t1, ugt_poll
    lw a0, UART_RX(t0)
    andi a0, a0, 255
    li a1, 0
    ret
ugt_timeout:
    li a0, 0
    li a1, -1
    ret

# Reference buffer implementation: calls public putc for each byte.
# a0=buffer,a1=length,a2=per-byte poll budget; a0=bytes accepted,a1=status.
uart_write_buffer_ref:
    addi sp, sp, -32
    sw ra, 28(sp)
    sw s0, 24(sp)
    sw s1, 20(sp)
    sw s2, 16(sp)
    sw s3, 12(sp)
    mv s0, a0
    mv s1, a1
    mv s2, a2
    li s3, 0
uwr_loop:
    beq s3, s1, uwr_ok
    lbu a0, 0(s0)
    mv a1, s2
    call uart_putc_timeout
    bnez a1, uwr_done
    addi s0, s0, 1
    addi s3, s3, 1
    j uwr_loop
uwr_ok:
    li a1, 0
uwr_done:
    mv a0, s3
    lw s3, 12(sp)
    lw s2, 16(sp)
    lw s1, 20(sp)
    lw s0, 24(sp)
    lw ra, 28(sp)
    addi sp, sp, 32
    ret

# Same API and timeout semantics, but leaf implementation: no per-byte calls.
uart_write_buffer:
    li t0, UART_BASE
    mv t3, a0
    li t4, 0
uwb_next:
    beq t4, a1, uwb_ok
    mv t2, a2
uwb_poll:
    beqz t2, uwb_timeout
    lw t1, UART_STATUS(t0)
    addi t2, t2, -1
    andi t1, t1, 8
    bnez t1, uwb_poll
    lbu t1, 0(t3)
    sw t1, UART_TX(t0)
    addi t3, t3, 1
    addi t4, t4, 1
    j uwb_next
uwb_ok:
    mv a0, t4
    li a1, 0
    ret
uwb_timeout:
    mv a0, t4
    li a1, -1
    ret

# a0=poll budget. Wait until transmit FIFO is empty; shift register may be busy.
uart_wait_tx_empty:
    li t0, UART_BASE
uwt_poll:
    beqz a0, uwt_timeout
    lw t1, UART_STATUS(t0)
    addi a0, a0, -1
    andi t1, t1, 4
    beqz t1, uwt_poll
    li a0, 0
    li a1, 0
    ret
uwt_timeout:
    li a0, 0
    li a1, -1
    ret
