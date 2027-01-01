`timescale 1us/1us

module ProgramCounter (
    input wire clock,
    input wire reset,
    input wire [31:0] next_pc,
    output reg [31:0] pc
);
    always @(posedge clock) begin
        if (reset) begin
            pc <= 32'h00003000;
        end else begin
            pc <= next_pc;
        end
    end
endmodule
