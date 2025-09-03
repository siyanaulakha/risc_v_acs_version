module uart_tx_tb;

reg clk = 0;
always #5 clk = ~clk;  // 100 MHz

reg reset = 1;

initial begin
    $timeformat(-9, 2, " ns", 20); // Format timestamps
    #10 reset = 0; 
    $display(">> Reset deasserted at time %t", $time);

    #7000000; // 7 ms
    $finish;
end

reg Ext_MemWrite = 0;
reg [31:0] Ext_WriteData = 0;
reg [31:0] Ext_DataAdr = 0;
reg rx = 1;

wire [31:0] WriteData, DataAdr, ReadData;
wire MemWrite;
wire [31:0] PC, Result;
wire tx;

RISC_V_IM uut (
    .clk(clk),
    .reset(reset),
    .Ext_MemWrite(Ext_MemWrite),
    .Ext_WriteData(Ext_WriteData),
    .Ext_DataAdr(Ext_DataAdr),
    .MemWrite(MemWrite),
    .WriteData(WriteData),
    .DataAdr(DataAdr),
    .ReadData(ReadData),
    .PC(PC),
    .Result(Result),
    .tx(tx),
    .rx(rx)
);

always @(posedge clk) begin
    if (uut.MemWrite && uut.DataAdr == 32'h10000000) begin
        $display("UART TX: %c (0x%02x) | PC = 0x%08x | time = %t",
                 WriteData[7:0], WriteData[7:0], uut.PC, $time);
    end
end

endmodule
