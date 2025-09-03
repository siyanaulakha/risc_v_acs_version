`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company:
// Engineer:
//
// Create Date: 22.06.2025
// Module Name: riscv_uart_tb
// Description: Test bench for the RISC_V_IM top-level module.
//////////////////////////////////////////////////////////////////////////////////

module riscvuar_tb;

    // --- Clock & UART parameters ---
    parameter integer CLK_FREQ     = 18_432_000;   // Hz
    parameter integer BAUD         = 115_200;      // UART baud
    // Exact cycles per bit (18.432 MHz / 115200 = 160 exactly)
    localparam integer BIT_CYCLES  = CLK_FREQ / BAUD;

    // Derive an accurate real-valued clock period for delays
    real CLK_PERIOD_NS;
    initial CLK_PERIOD_NS = 1e9 / CLK_FREQ;        // ns

    // Test bench internal signals
    reg  clk;
    reg  reset;
    reg  uart_rx_pin;
    wire uart_tx_pin;

    // --- Instantiate the Device Under Test (DUT) ---
    RISC_V_IM DUT (
        .clk(clk),
        .reset(reset),
        .uart_tx_pin(uart_tx_pin),
        .uart_rx_pin(uart_rx_pin)
    );

    // --- Clock Generation ---
    initial begin
        clk = 1'b0;
        // Use the real-valued period to avoid rounding error
        forever #(CLK_PERIOD_NS/2.0) clk = ~clk;
    end

    // --- UART TX Monitor Task ---
    // This task monitors the TX line and decodes one 8N1 character by sampling mid-bit.
    task monitor_uart_tx;
        reg [7:0] received_char;
        integer bit_idx;
        begin
            // Wait for start bit (idle high -> low)
            @(negedge uart_tx_pin);
            $display("[%0t] UART TX: Start bit detected", $time);

            // Move to the middle of bit 0
            repeat (BIT_CYCLES/2) @(posedge clk);

            // Sample 8 data bits, LSB first
            for (bit_idx = 0; bit_idx < 8; bit_idx = bit_idx + 1) begin
                received_char[bit_idx] = uart_tx_pin;
                repeat (BIT_CYCLES) @(posedge clk);
            end

            // Wait one stop bit
            repeat (BIT_CYCLES) @(posedge clk);

            $display("[%0t] UART TX: Received character '%s' (0x%02h)",
                     $time,
                     (received_char >= 8'h20 && received_char <= 8'h7E) ? {received_char} : ".",
                     received_char);
        end
    endtask

    // --- UART RX Simulation Task ---
    // Drives one 8N1 character into DUT's RX pin.
    task send_char_to_uart;
        input [7:0] send_data;
        integer i;
        reg [9:0] frame; // {stop, data[7:0], start}
        begin
            if (uart_rx_pin !== 1'b1)
                $display("[%0t] UART RX: Line not idle; proceeding anyway.", $time);

            $display("[%0t] UART RX: Sending character '%s' (0x%02h)",
                     $time,
                     (send_data >= 8'h20 && send_data <= 8'h7E) ? {send_data} : ".",
                     send_data);

            frame = {1'b1, send_data, 1'b0}; // stop(1), data, start(0)

            // Shift out LSB-first: start -> d0..d7 -> stop
            for (i = 0; i < 10; i = i + 1) begin
                uart_rx_pin = frame[i];
                repeat (BIT_CYCLES) @(posedge clk);
            end

            uart_rx_pin = 1'b1; // back to idle
        end
    endtask

    // --- Main Simulation Block ---
    initial begin
        // Initialize signals
        reset       = 1'b1;
        uart_rx_pin = 1'b1;

        // Apply reset for 100 ns
        #100;
        reset = 1'b0;

        $display("[%0t] Simulation started.", $time);
        $display("[%0t] Letting CPU run the program", $time);

        // Optionally, feed something into RX after a while:
        // repeat (BIT_CYCLES*50) @(posedge clk);
        // send_char_to_uart("A");

        // Run long enough to see at least one TX byte
        #(500_000);

        $display("[%0t] Simulation finished.", $time);
        $finish;
    end

    // --- Separate UART Monitor Block (runs in parallel) ---
    initial begin
        monitor_uart_tx;
    end

endmodule
