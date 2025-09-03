
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 22.06.2025 03:36:32
// Design Name: 
// Module Name: instr_mem
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

// instr_mem.v — synchronous ROM, BRAM-friendly
// instr_mem.v  (single, final copy)
// instr_mem.v  —  Tiny case-based ROM for demo programs
module instr_mem #(
    parameter ADDR_WIDTH = 32
)(
    input  wire [ADDR_WIDTH-1:0] instr_addr,   // byte address from PC
    output reg  [31:0]           instr         // 32-bit instruction
);

    // Word index (PC is byte address; each instr is 4 bytes)
    wire [ADDR_WIDTH-1:2] waddr = instr_addr[ADDR_WIDTH-1:2];

    // Optional: define a NOP and a HALT (infinite loop)
    localparam [31:0] NOP  = 32'h00000013; // addi x0,x0,0
    localparam [31:0] HALT = 32'h0000006F; // jal x0,0

    always @* begin
        case (waddr)
            // ---- HELLO + newline to UART @ 0x1000_0060 ----
            // (these are the words you were using in sim)
            0:  instr = 32'h100000B7;
            1:  instr = 32'h06008093;
            2:  instr = 32'h06800313;
            3:  instr = 32'h0060A023;
            4:  instr = 32'h00000013;
            5:  instr = 32'h06500313;
            6:  instr = 32'h0060A023;
            7:  instr = 32'h00000013;
            8:  instr = 32'h06C00313;
            9:  instr = 32'h0060A023;
            10: instr = 32'h00000013;
            11: instr = 32'h06C00313;
            12: instr = 32'h0060A023;
            13: instr = 32'h00000013;
            14: instr = 32'h06F00313;
            15: instr = 32'h0060A023;
            16: instr = 32'h00000013;

            // fall-through area (optional): park the core
            17: instr = HALT;

            default: instr = NOP; // safe default
        endcase
    end

endmodule
