`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Testbench: RISC-V + UART TX monitor (ModelSim 13 compatible)
// NOTE:
// - Uses real-time sampling for UART (no dependence on CPU clock phase)  ‹CHANGED›
// - MMIO logger now watches 0x1000_0060 (your UART TX)                  ‹CHANGED›
//////////////////////////////////////////////////////////////////////////////////

module riscv_uart_tb;

  // ------------------ Knobs ------------------
  localparam integer VERBOSE  = 1; // 1 = log each data bit; 0 = only chars
  localparam integer LOG_MMIO = 1; // 1 = log MMIO writes to UART TX
  // -------------------------------------------

  // --- Clock & UART parameters ---
  parameter integer CLK_FREQ = 18_432_000;   // Hz
  parameter integer BAUD     = 115_200;      // UART baud
  localparam integer BIT_CYCLES = CLK_FREQ / BAUD; // 160 cycles/bit @ 18.432 MHz

  // Pretty time in ns
  initial $timeformat(-9, 3, " ns", 10);

  // --- Real-valued timing (no rounding) ---
  real CLK_PERIOD_NS;
  initial CLK_PERIOD_NS = 1e9 / CLK_FREQ;

  real BIT_TIME_NS;                       // ‹CHANGED›
  initial BIT_TIME_NS = 1e9 / BAUD;       // e.g. ~8680.555 ns @ 115200  ‹CHANGED›

  // --- Signals ---
  reg  clk;
  reg  reset;
  reg  uart_rx_pin;
  wire uart_tx_pin;

  // --- DUT ---
  RISC_V_IM DUT (
    .clk(clk),
    .reset(reset),
    .uart_tx_pin(uart_tx_pin),
    .uart_rx_pin(uart_rx_pin)
  );

  // --- Clock generator ---
  initial begin
    clk = 1'b0;
    forever #(CLK_PERIOD_NS/2.0) clk = ~clk;
  end

  // --- Waveform-visible capture of each TX byte ---
  reg [7:0] uart_char;        // add to wave; set radix=ASCII/Hex
  reg       uart_char_valid;  // 1-cycle pulse when uart_char updates

  // --- UART TX monitor (time-based sampling) ---        ‹CHANGED›
  task monitor_uart_tx;
    reg [7:0] received_char;
    integer bit_idx;
    begin
      forever begin
        // Wait for start bit (falling edge; idle is high)
        @(negedge uart_tx_pin);
        $display("[%0t] [UART] Start bit", $time);

        // Move to middle of DATA bit0: 1.5 bit-times after edge
        #(1.5 * BIT_TIME_NS);

        // Sample 8 data bits, LSB first, every 1 bit-time
        for (bit_idx = 0; bit_idx < 8; bit_idx = bit_idx + 1) begin
          received_char[bit_idx] = uart_tx_pin;
          if (VERBOSE) $display("[%0t] [UART] Bit%0d = %0d", $time, bit_idx, uart_tx_pin);
          #(BIT_TIME_NS);
        end

        // Stop bit at its center (optional check/log)
        if (VERBOSE) $display("[%0t] [UART] Stop bit = %0d", $time, uart_tx_pin);
        #(BIT_TIME_NS);

        // Publish to waveform-visible regs
        uart_char       <= received_char;
        uart_char_valid <= 1'b1;
        $display("[%0t] [UART] CHAR '%s' (0x%02h)",
                 $time,
                 (received_char >= 8'h20 && received_char <= 8'h7E) ? {received_char} : ".",
                 received_char);
        @(posedge clk);
        uart_char_valid <= 1'b0;
      end
    end
  endtask

  // --- Launch the monitor ---
  initial begin
    monitor_uart_tx;  // runs forever in parallel
  end

  // --- Optional MMIO logging (hierarchical taps) ---
  always @(posedge clk) begin
    if (LOG_MMIO) begin
      // MMIO write to UART TX register (0x1000_0060)                ‹CHANGED›
      if (DUT.MemWrite_rv32 && (DUT.DataAdr_rv32 == 32'h1000_0060)) // ‹CHANGED›
        $display("[%0t] [MMIO] SW 0x%02h -> UART_TX (0x1000_0060)", $time, DUT.WriteData_rv32[7:0]); // ‹CHANGED›

      // One-cycle strobe into UART (already correct if exposed)
      if (DUT.uart_tx_valid)
        $display("[%0t] [MMIO] tx_strobe=1, tx_byte=0x%02h", $time, DUT.uart_tx_data);
    end
  end

  // --- Main simulation control ---
  initial begin
    // Initialize
    reset           = 1'b1;
    uart_rx_pin     = 1'b1;   // UART idle high
    uart_char       = 8'h00;
    uart_char_valid = 1'b0;

    $display("[%0t] [TB] Asserting reset.", $time);
    #100;
    reset = 1'b0;
    $display("[%0t] [TB] Deasserted reset. Running…", $time);

    // Let program run long enough for "HELLO\n" (~0.52 ms @115200)
    #5_000_000;  // 5 ms is plenty                                   ‹CHANGED›

    $display("[%0t] [TB] Finished.", $time);
    $finish;
  end

endmodule
