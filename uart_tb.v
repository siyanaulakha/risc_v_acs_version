`timescale 1ns / 1ps

module uart_tb;

  reg clk, reset;
  reg [7:0] tx_data;
  reg       tx_strobe;
  wire      tx_busy;
  wire      tx_pin;

  wire      rx_pin;
  wire [7:0] rx_data;
  wire      rx_ready;

  // loopback: TX pin connected to RX pin
  assign rx_pin = tx_pin;

  // clock gen (10ns period = 100 MHz)
  initial begin
    clk = 0;
    forever #5 clk = ~clk;
  end

  // DUT instantiation
  uart_tx u_tx (
    .clk(clk),
    .reset(reset),
    .tx_data(tx_data),
    .tx_strobe(tx_strobe),
    .tx_pin(tx_pin),
    .tx_busy(tx_busy)
  );

  uart_rx u_rx (
    .clk(clk),
    .reset(reset),
    .rx_pin(rx_pin),
    .rx_data(rx_data),
    .rx_ready(rx_ready)
  );

  // stimulus
  initial begin
    // init
    reset = 1;
    tx_data = 8'h00;
    tx_strobe = 0;

    // release reset
    #100;
    reset = 0;

    // wait until TX not busy
    @(negedge tx_busy);

    // send "A"
    tx_data   = "A";
    tx_strobe = 1;
    #10;
    tx_strobe = 0;
    $display("[%t] Sent A", $time);

    // wait for completion
    @(negedge tx_busy);

    // send "B"
    tx_data   = "B";
    tx_strobe = 1;
    #10;
    tx_strobe = 0;
    $display("[%t] Sent B", $time);

    // wait for completion
    @(negedge tx_busy);

    // run some extra time to observe RX
    #100000;

    $finish;
  end

  // monitor RX
  always @(posedge rx_ready) begin
    $display("[%t] RX got: %s (0x%h)", $time, rx_data, rx_data);
  end

endmodule 