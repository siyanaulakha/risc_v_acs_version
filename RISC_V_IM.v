`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company:
// Engineer:
//
// Create Date: 22.06.2025
// Module Name: RISC_V_IM
// Description: Top-level module to connect the RISC-V CPU and UART controller.
//////////////////////////////////////////////////////////////////////////////////

module RISC_V_IM(
    input clk,
    input reset,
    // External memory interface ports are unused in this configuration,
    // as memory is internal.
    output uart_tx_pin, // UART TX line
    input  uart_rx_pin  // UART RX line
);

    wire [31:0] PC, Instr, ReadData, Result;
    wire        MemWrite_rv32;
    wire [31:0] DataAdr_rv32, WriteData_rv32;

    wire [7:0]  uart_tx_data, uart_rx_data;
    wire        uart_tx_valid, uart_rx_valid, uart_rx_ready_clear;
    wire        uart_tx_ready;
    wire        tx_busy;
	 wire reset_init = reset; 
    
    // New signal to tell the UART controller when the CPU is reading from it.
    wire        datamem_is_uart_rx_read;

    // The main RISC-V CPU core
    riscv_cpu rvcpu (
        .clk(clk),
        .reset(reset),
        .PC(PC),
        .Instr(Instr),
        .MemWrite(MemWrite_rv32),
        .Mem_WrAddr(DataAdr_rv32),
        .Mem_WrData(WriteData_rv32),
        .ReadData(ReadData),
        .Result(Result)
    );

    // Instruction Memory
     instr_mem  instrmem (
         // NEW port
    .instr_addr (PC),
    .instr      (Instr)
  );

    // Data Memory, correctly connected to the CPU's memory signals
    data_mem datamem (
        .clk(clk),
        .wr_en(MemWrite_rv32),
        .reset(reset),
        .funct3(Instr[14:12]),
        .wr_addr(DataAdr_rv32),
        .wr_data(WriteData_rv32),
        .rd_data_mem(ReadData), // Connect data_mem output to cpu input
        .uart_tx_valid(uart_tx_valid),
        .uart_tx_data(uart_tx_data),
        .uart_tx_ready(uart_tx_ready),
        .uart_rx_data(uart_rx_data),
        .uart_rx_valid(uart_rx_valid),
        .is_uart_rx_read(datamem_is_uart_rx_read) // New connection
    );

    // UART Controller
    uart_controller  #(
  .CLK_FREQ(50_000_000),
  .BAUD    (115_200)
		) uart (
        .raw_clk(clk),
        .tx_data(uart_tx_data),
        .tx_strobe(uart_tx_valid),
        .tx_busy(tx_busy),
        .tx_pin(uart_tx_pin),
        .rx_data(uart_rx_data),
        .rx_ready(uart_rx_valid),
		  .tx_ready       (uart_tx_ready),
        .rx_ready_clear(datamem_is_uart_rx_read), // Connect to new signal
        .rx_pin(uart_rx_pin),
		   .rst    (reset)			
    );

    // Assign handshake signals
   //assign uart_tx_ready = ~tx_busy;
    

    
endmodule
