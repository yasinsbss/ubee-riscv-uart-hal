`timescale 1ns/1ps
`include "hw2_paths.svh"

// Same uBee RTL and AXI UART Lite configuration as HW1, without BD clock/reset IP.
// Behavioral verification only; no FPGA timing or power claims are made.
module tb_hw2_uart_hal;
  localparam integer BAUD = 9600;
  localparam integer BIT_NS = 1000000000 / BAUD;
  localparam integer SMOKE = `HW2_SMOKE;
  reg clk = 0;
  reg rst_n = 0;
  reg uart_rx = 1;
  wire uart_tx;
  always #5 clk = ~clk;

  wire [31:0] awaddr, wdata, araddr, rdata;
  wire [3:0] wstrb;
  wire awvalid, awready, wvalid, wready, bvalid, bready;
  wire arvalid, arready, rvalid, rready;
  wire [1:0] bresp, rresp;
  wire [31:0] pc, mcause;
  wire irq;
  uBee_soc #(
    .IMEM_INIT_FILE(`HW2_IMEM), .DMEM_INIT_FILE(`HW2_DMEM),
    .MONITOR_ENABLE(1), .DEBUG_ENABLE(1), .TRACE_ENABLE(0)
  ) soc (
    .clk_i(clk), .rst_ni(rst_n), .ext_irq_i(16'b0),
    .gpio_in_i(32'b0), .uart_rx_i(1'b1),
    .m_axi_awaddr_o(awaddr), .m_axi_awvalid_o(awvalid), .m_axi_awready_i(awready),
    .m_axi_wdata_o(wdata), .m_axi_wstrb_o(wstrb),
    .m_axi_wvalid_o(wvalid), .m_axi_wready_i(wready),
    .m_axi_bresp_i(bresp), .m_axi_bvalid_i(bvalid), .m_axi_bready_o(bready),
    .m_axi_araddr_o(araddr), .m_axi_arvalid_o(arvalid), .m_axi_arready_i(arready),
    .m_axi_rdata_i(rdata), .m_axi_rresp_i(rresp),
    .m_axi_rvalid_i(rvalid), .m_axi_rready_o(rready),
    .dbg_fetch_pc_o(pc), .dbg_csr_mcause_o(mcause)
  );
  hw2_uartlite uart (
    .s_axi_aclk(clk), .s_axi_aresetn(rst_n),
    .s_axi_awaddr(awaddr[3:0]), .s_axi_awvalid(awvalid), .s_axi_awready(awready),
    .s_axi_wdata(wdata), .s_axi_wstrb(wstrb),
    .s_axi_wvalid(wvalid), .s_axi_wready(wready),
    .s_axi_bresp(bresp), .s_axi_bvalid(bvalid), .s_axi_bready(bready),
    .s_axi_araddr(araddr[3:0]), .s_axi_arvalid(arvalid), .s_axi_arready(arready),
    .s_axi_rdata(rdata), .s_axi_rresp(rresp),
    .s_axi_rvalid(rvalid), .s_axi_rready(rready),
    .rx(uart_rx), .tx(uart_tx), .interrupt(irq)
  );

  function automatic [31:0] mem(input integer index);
    mem = soc.u_dmem.u_bram.memory_q[index];
  endfunction

  byte unsigned received[$];
  reg [7:0] serial_byte;
  integer bit_i;
  integer frame_errors = 0;
  initial begin
    wait(rst_n);
    forever begin
      @(negedge uart_tx);
      #(BIT_NS/2);
      if (uart_tx === 1'b0) begin
        for (bit_i=0; bit_i<8; bit_i=bit_i+1) begin
          #(BIT_NS);
          serial_byte[bit_i] = uart_tx;
        end
        #(BIT_NS);
        if (uart_tx !== 1'b1) frame_errors = frame_errors + 1;
        received.push_back(serial_byte);
      end
    end
  end

  task automatic send_byte(input [7:0] value);
    integer k;
    begin
      uart_rx = 0;
      #(BIT_NS);
      for (k=0; k<8; k=k+1) begin
        uart_rx = value[k];
        #(BIT_NS);
      end
      uart_rx = 1;
      #(BIT_NS);
    end
  endtask
  initial begin
    if (!SMOKE) begin
      wait(rst_n);
      wait(soc.u_dmem.u_bram.memory_q[1] == 2);
      #(BIT_NS);
      send_byte(8'h5a);
    end
  end

  integer errors=0, checked=0;
  string payload="0123456789ABCDEFGHIJKLMNOPQRSTUV";
  task automatic check_byte(input [7:0] expected);
    begin
      if (checked >= received.size()) begin
        $display("FAIL: missing UART byte index=%0d",checked);
        errors=errors+1;
      end else if (received[checked] !== expected) begin
        $display("FAIL: UART byte %0d expected=%02x actual=%02x",checked,expected,received[checked]);
        errors=errors+1;
      end
      checked=checked+1;
    end
  endtask

  integer csv, status_file, row, k, count, rep, li_idx, method, n;
  integer lens[0:4];
  reg [31:0] final_status;
  initial begin
    lens[0]=0; lens[1]=1; lens[2]=8; lens[3]=16; lens[4]=32;
    $display("HW2: UART HAL mode=%s, 100MHz, 9600 baud, 8N1",SMOKE?"smoke":"full");
    repeat(200) @(posedge clk);
    @(negedge clk) rst_n=1;
    wait(soc.u_dmem.u_bram.memory_q[0] != 0);
    final_status=mem(0);
    if (final_status != 1) begin
      $display("FAIL: Assembly error code=%0d stage=%0d PC=%08x mcause=%08x",final_status,mem(1),pc,mcause);
      errors=errors+1;
    end else begin
      check_byte(8'h48); check_byte(8'h32); check_byte(8'h0a);
      if (!SMOKE) begin
        for(rep=0;rep<3;rep=rep+1)
          for(li_idx=0;li_idx<5;li_idx=li_idx+1)
            for(method=0;method<2;method=method+1)
              for(k=0;k<lens[li_idx];k=k+1) check_byte(payload[k]);
        for(k=0;k<mem(6);k=k+1) check_byte(payload[k]);
        if(mem(2)!=30 || mem(5)!=90 || mem(7)!=32'hffffffff) begin
          $display("FAIL: suite metadata count=%0d rx=%02x partial_status=%08x",mem(2),mem(5),mem(7));
          errors=errors+1;
        end
      end
      if(received.size()!=checked || frame_errors!=0) begin
        $display("FAIL: UART total received=%0d expected=%0d framing_errors=%0d",received.size(),checked,frame_errors);
        errors=errors+1;
      end
    end
    csv=$fopen(`HW2_CSV,"w");
    $fdisplay(csv,"id,length,accepted,status,cycles,retired,stall,axi_wait,branch,mispredict,loads,stores,mem_wait,bus_error,irq,reserved");
    count=mem(2)+1;
    if(count>31) count=31;
    for(row=0;row<count;row=row+1) begin
      for(k=0;k<16;k=k+1) begin
        $fwrite(csv,"%0d",mem(16+row*16+k));
        if(k<15) $fwrite(csv,",");
      end
      $fwrite(csv,"\n");
    end
    $fclose(csv);
    status_file=$fopen(`HW2_STATUS,"w");
    if(errors==0) begin
      if(SMOKE) $display("PASS: HW2_UART_HAL_SMOKE");
      else $display("PASS: HW2_UART_HAL_FULL");
      $fdisplay(status_file,"PASS");
    end else begin
      $display("FAIL: HW2_UART_HAL errors=%0d",errors);
      $fdisplay(status_file,"FAIL errors=%0d assembly=%0d",errors,final_status);
    end
    $fclose(status_file);
    $display("Monitor capability=%08x, records=%0d, UART bytes=%0d, partial bytes=%0d",mem(4),count,received.size(),mem(6));
    $finish;
  end

  initial begin
    if(SMOKE) #10000000; else #600000000;
    $display("FAIL: watchdog PC=%08x mcause=%08x stage=%0d count=%0d",pc,mcause,mem(1),mem(2));
    status_file=$fopen(`HW2_STATUS,"w");
    $fdisplay(status_file,"FAIL watchdog PC=%08x mcause=%08x stage=%0d",pc,mcause,mem(1));
    $fclose(status_file);
    $finish;
  end
endmodule
