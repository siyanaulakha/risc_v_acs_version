module uart_controller
#(
  parameter integer CLK_FREQ = 50_000_000,
  parameter integer BAUD     = 115_200
)(
  input  wire        raw_clk,
  input  wire [7:0]  tx_data,
  input  wire        tx_strobe,     // 1-cycle pulse when a byte should start
  output wire        tx_busy,       // 1 when transmitting
  output wire        tx_ready,      // NEW: high when idle (connect to data_mem.uart_tx_ready)
  output reg         tx_pin,        // UART TX line (idle high)
  output reg  [7:0]  rx_data,       // received byte
  output wire        rx_ready,      // 1 when new byte available
  input  wire        rx_ready_clear,// pulse to clear rx_ready
  input  wire        rx_pin,        // UART RX line
  input  wire        rst
);

  // Rounded to nearest integer tick for general clocks (e.g., 50 MHz)
  localparam integer BIT_CYCLES  = (CLK_FREQ + BAUD/2) / BAUD;
  localparam integer HALF_CYCLES = BIT_CYCLES / 2;

  // ---------------- TX/RX state & storage ----------------
  localparam [1:0] STATE_IDLE         = 2'd0;
  localparam [1:0] STATE_TX_NEXT_BIT  = 2'd1;
  localparam [1:0] STATE_RX_BIT_FRONT = 2'd1;
  localparam [1:0] STATE_RX_BIT_BACK  = 2'd2;

  reg [1:0] tx_state;
  reg [1:0] rx_state;

  reg [3:0] tx_count, rx_count;
  reg [9:0] tx_buffer, rx_buffer;

  // Dividers (wide enough for 50MHz/115200 ≈ 434)
  reg [11:0] tx_divisor;
  reg [11:0] rx_divisor;

  // Busy/ready
  assign tx_busy  = (tx_state != STATE_IDLE);
  assign tx_ready = ~tx_busy;

  // RX ready flag
  reg rx_ready_flag;
  assign rx_ready = rx_ready_flag;

  // ---------------- RX input synchronizer ----------------
  reg rx_sync1, rx_sync2;
  always @(posedge raw_clk or posedge rst) begin
    if (rst) begin
      rx_sync1 <= 1'b1;
      rx_sync2 <= 1'b1;
    end else begin
      rx_sync1 <= rx_pin;
      rx_sync2 <= rx_sync1;
    end
  end

  // ===================== Transmit =======================
  always @(posedge raw_clk or posedge rst) begin
    if (rst) begin
      tx_state   <= STATE_IDLE;
      tx_pin     <= 1'b1;     // idle high
      tx_count   <= 4'd0;
      tx_divisor <= 12'd0;
      tx_buffer  <= 10'd0;
    end else begin
      case (tx_state)
        STATE_IDLE: begin
          tx_pin <= 1'b1;
          if (tx_strobe) begin
            // Frame: start(0), data[7:0] LSB-first, stop(1)
            tx_buffer[0]   <= 1'b0;
            tx_buffer[8:1] <= tx_data;
            tx_buffer[9]   <= 1'b1;
            tx_count       <= 4'd0;
            tx_divisor     <= 12'd0;
            tx_state       <= STATE_TX_NEXT_BIT;
          end
        end

        STATE_TX_NEXT_BIT: begin
          // bit time counter
          if (tx_divisor == (BIT_CYCLES-1)) begin
            tx_divisor <= 12'd0;
            if (tx_count == 4'd10) begin
              tx_state <= STATE_IDLE;   // all 10 bits sent
              tx_pin   <= 1'b1;
            end
          end else begin
            tx_divisor <= tx_divisor + 12'd1;
          end

          // drive next bit at the start of each bit cell
          if (tx_divisor == 12'd0 && tx_count < 4'd10) begin
            tx_pin   <= tx_buffer[tx_count];
            tx_count <= tx_count + 4'd1;
          end
        end

        default: tx_state <= STATE_IDLE;
      endcase
    end
  end

  // ===================== Receive ========================
  always @(posedge raw_clk or posedge rst) begin
    if (rst) begin
      rx_state      <= STATE_IDLE;
      rx_count      <= 4'd0;
      rx_divisor    <= 12'd0;
      rx_buffer     <= 10'd0;
      rx_data       <= 8'd0;
      rx_ready_flag <= 1'b0;
    end else begin
      // CPU consumed the byte
      if (rx_ready_clear) rx_ready_flag <= 1'b0;

      case (rx_state)
        STATE_IDLE: begin
          // Start bit detect (line goes low)
          if (rx_sync2 == 1'b0) begin
            rx_divisor <= 12'd0;
            rx_count   <= 4'd0;
            rx_state   <= STATE_RX_BIT_FRONT;  // wait half bit
          end
        end

        // Wait half bit to sample mid-bit of start
        STATE_RX_BIT_FRONT: begin
          if (rx_divisor == (HALF_CYCLES-1)) begin
            rx_divisor <= 12'd0;
            rx_state   <= STATE_RX_BIT_BACK;
          end else begin
            rx_divisor <= rx_divisor + 12'd1;
          end
        end

        // Sample mid-bit every full bit thereafter
        STATE_RX_BIT_BACK: begin
          if (rx_divisor == (HALF_CYCLES-1)) begin
            rx_divisor <= 12'd0;

            if (rx_count == 4'd10) begin
              // Done: check stop bit
              if (rx_buffer[9] == 1'b1) begin
                rx_data       <= rx_buffer[8:1];
                rx_ready_flag <= 1'b1;
              end
              rx_state <= STATE_IDLE;
            end else begin
              rx_state <= STATE_RX_BIT_FRONT;
            end
          end else begin
            rx_divisor <= rx_divisor + 12'd1;
          end

          // Take the sample at mid-bit boundary
          if (rx_divisor == 12'd0 && rx_count < 4'd10) begin
            rx_buffer[rx_count] <= rx_sync2;   // 0=start, 1..8=data, 9=stop
            rx_count            <= rx_count + 4'd1;
          end
        end

        default: rx_state <= STATE_IDLE;
      endcase
    end
  end

endmodule
