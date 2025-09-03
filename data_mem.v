`timescale 1ns / 1ps
module data_mem #(
    parameter DATA_WIDTH = 32,
    parameter ADDR_WIDTH = 32,
    parameter MEM_SIZE   = 64,
    parameter FIFO_DEPTH = 8
)(
    input                           clk,
    input                           wr_en,
    input                           reset,
    input      [2:0]                funct3,
    input      [ADDR_WIDTH-1:0]     wr_addr,
    input      [DATA_WIDTH-1:0]     wr_data,
    output reg [DATA_WIDTH-1:0]     rd_data_mem,

    // UART
    output reg                      uart_tx_valid,
    output reg [7:0]                uart_tx_data,
    input                           uart_tx_ready,

    input      [7:0]                uart_rx_data,
    input                           uart_rx_valid,

    // pulse when RX-mapped address is read
    output reg                      is_uart_rx_read
);

    // -------- helpers (Verilog-2001 clog2) --------
    function integer CLOG2;
        input integer value;
        integer v;
        begin
            v = value - 1; CLOG2 = 0;
            while (v > 0) begin v = v >> 1; CLOG2 = CLOG2 + 1; end
        end
    endfunction

    localparam FIFO_AW = CLOG2(FIFO_DEPTH);
    localparam FIFO_CW = CLOG2(FIFO_DEPTH+1);

    // ------------- memory array -------------------
    reg [DATA_WIDTH-1:0] data_ram [0:MEM_SIZE-1];
    wire [5:0] word_addr = wr_addr[7:2];

    // ------------- MMIO decode --------------------
    wire is_uart_tx = (wr_addr == 32'h1000_0060);
    wire is_uart_rx = (wr_addr == 32'h1000_0064);

    // ------------- UART TX pipeline ---------------
    reg [7:0] uart_tx_data_next;
    reg       uart_tx_valid_next;

    // ------------- TX FIFO ------------------------
    reg [7:0]                 tx_fifo [0:FIFO_DEPTH-1];
    reg [FIFO_AW-1:0]         tx_head, tx_tail;
    reg [FIFO_CW-1:0]         tx_count;

    wire tx_fifo_empty = (tx_count == 0);
    wire tx_fifo_full  = (tx_count == FIFO_DEPTH);

    // ------------- one-shot pop control -----------
    reg  allow_pop;
    wire do_pop = uart_tx_ready && allow_pop && !tx_fifo_empty;

    // =========================
    // Write / TX control path
    // =========================
    always @(posedge clk) begin
        if (reset) begin
            uart_tx_valid      <= 1'b0;
            uart_tx_data       <= 8'h00;
            uart_tx_valid_next <= 1'b0;
            uart_tx_data_next  <= 8'h00;

            is_uart_rx_read    <= 1'b0;

            tx_head  <= {FIFO_AW{1'b0}};
            tx_tail  <= {FIFO_AW{1'b0}};
            tx_count <= {FIFO_CW{1'b0}};

            allow_pop <= 1'b1;

        end else begin
            // drive registered outputs
            uart_tx_valid      <= uart_tx_valid_next;
            uart_tx_data       <= uart_tx_data_next;
            uart_tx_valid_next <= 1'b0;

            // ---------- PUSH: CPU write -> FIFO ----------
            if (wr_en && is_uart_tx) begin
                if (!tx_fifo_full) begin
                    tx_fifo[tx_tail] <= wr_data[7:0];
                    if (tx_tail == FIFO_DEPTH-1) tx_tail <= {FIFO_AW{1'b0}};
                    else                          tx_tail <= tx_tail + 1'b1;
                    tx_count <= tx_count + 1'b1;
                end
            end

            // ---------- POP (one-shot while ready high) ----------
            if (do_pop) begin
                uart_tx_data_next  <= tx_fifo[tx_head];
                uart_tx_valid_next <= 1'b1;
                if (tx_head == FIFO_DEPTH-1) tx_head <= {FIFO_AW{1'b0}};
                else                          tx_head <= tx_head + 1'b1;
                tx_count <= tx_count - 1'b1;
            end

            // arm/disarm one-shot
            if (!uart_tx_ready)       allow_pop <= 1'b1; // re-arm when busy
            else if (do_pop)          allow_pop <= 1'b0; // disarm after one pop

            // ---------- Regular memory writes -----------
            if (wr_en && !is_uart_tx) begin
                case (funct3)
                    3'b000: begin // SB
                        case (wr_addr[1:0])
                            2'b00: data_ram[word_addr][ 7: 0] <= wr_data[7:0];
                            2'b01: data_ram[word_addr][15: 8] <= wr_data[7:0];
                            2'b10: data_ram[word_addr][23:16] <= wr_data[7:0];
                            2'b11: data_ram[word_addr][31:24] <= wr_data[7:0];
                        endcase
                    end
                    3'b001: begin // SH
                        case (wr_addr[1:0])
                            2'b00: data_ram[word_addr][15: 0] <= wr_data[15:0];
                            2'b10: data_ram[word_addr][31:16] <= wr_data[15:0];
                            default: ;
                        endcase
                    end
                    3'b010: data_ram[word_addr] <= wr_data; // SW
                    default: ;
                endcase
            end

            // pulse when RX-mapped address is read (only on reads)
            is_uart_rx_read <= is_uart_rx && !wr_en;
        end
    end

    // =========================
    // Asynchronous read path
    // =========================
    always @(*) begin
        if (is_uart_rx) begin
            rd_data_mem = uart_rx_valid ? {24'b0, uart_rx_data} : 32'hFFFF_FFFF;
        end else begin
            case (funct3)
                3'b000: begin // LB
                    case (wr_addr[1:0])
                        2'b00: rd_data_mem = {{24{data_ram[word_addr][7]}},  data_ram[word_addr][ 7: 0]};
                        2'b01: rd_data_mem = {{24{data_ram[word_addr][15]}}, data_ram[word_addr][15: 8]};
                        2'b10: rd_data_mem = {{24{data_ram[word_addr][23]}}, data_ram[word_addr][23:16]};
                        2'b11: rd_data_mem = {{24{data_ram[word_addr][31]}}, data_ram[word_addr][31:24]};
                    endcase
                end
                3'b001: begin // LH
                    case (wr_addr[1:0])
                        2'b00: rd_data_mem = {{16{data_ram[word_addr][15]}}, data_ram[word_addr][15: 0]};
                        2'b10: rd_data_mem = {{16{data_ram[word_addr][31]}}, data_ram[word_addr][31:16]};
                        default: rd_data_mem = 32'h0;
                    endcase
                end
                3'b010: rd_data_mem = data_ram[word_addr]; // LW
                3'b100: begin // LBU
                    case (wr_addr[1:0])
                        2'b00: rd_data_mem = {24'b0, data_ram[word_addr][ 7: 0]};
                        2'b01: rd_data_mem = {24'b0, data_ram[word_addr][15: 8]};
                        2'b10: rd_data_mem = {24'b0, data_ram[word_addr][23:16]};
                        2'b11: rd_data_mem = {24'b0, data_ram[word_addr][31:24]};
                    endcase
                end
                3'b101: begin // LHU
                    case (wr_addr[1:0])
                        2'b00: rd_data_mem = {16'b0, data_ram[word_addr][15: 0]};
                        2'b10: rd_data_mem = {16'b0, data_ram[word_addr][31:16]};
                        default: rd_data_mem = 32'h0;
                    endcase
                end
                default: rd_data_mem = 32'h0;
            endcase
        end
    end
endmodule
