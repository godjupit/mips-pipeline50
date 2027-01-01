`timescale 1us/1us

module DataMemory (
    input wire clock,
    input wire reset,
    input wire [31:0] address,
    input wire mem_read,
    input wire mem_write,
    input wire [31:0] mem_write_data,
    input wire [1:0] mem_size,
    input wire mem_unsigned,
    output reg [31:0] read_data,
    input wire [31:0] programCounter // MEM 阶段执行 sw 的指令 PC
);
    localparam WORD_COUNT = 2048;  // 2048 个 32 位字，共 8 KiB
    reg [31:0] data [0:WORD_COUNT-1];
    integer i;

    // 每个字占 4 字节，字节地址的 [12:2] 位给出 8 KiB 内的字下标。
    wire [10:0] word_index = address[12:2];

    localparam [1:0] MEM_BYTE = 2'd0, MEM_HALF = 2'd1;
    
    wire [31:0] word_data = data[word_index];
    wire [4:0] byte_index = {address[1:0], 3'b000};
    wire [4:0] half_index = {address[1], 4'b0000};
    wire [7:0] byte_data = word_data[byte_index +: 8];
    wire [15:0] half_data = word_data[half_index +: 16];
    reg [31:0] write_data;

    always @(*) begin
        write_data = word_data;
        case (mem_size)
            MEM_BYTE: begin
                read_data = {{24{byte_data[7] && !mem_unsigned}}, byte_data};
                write_data[byte_index +: 8] = mem_write_data[7:0];
            end
            MEM_HALF: begin
                read_data = {{16{half_data[15] && !mem_unsigned}}, half_data};
                write_data[half_index +: 16] = mem_write_data[15:0];
            end
            default: begin
                read_data = word_data;
                write_data = mem_write_data;
            end
        endcase
        if (!mem_read) read_data = 32'd0;
    end

    initial begin
        for (i = 0; i < WORD_COUNT; i = i + 1) begin
            data[i] = 0;
        end
    end

    always @(posedge clock) begin
        if (reset) begin
            for (i = 0; i < WORD_COUNT; i = i + 1) begin
                data[i] <= 0;
            end
        end else begin
            if (mem_write) begin
                $display("@0x%08h: *0x%08h = 0x%08h", programCounter, {address[31:2], 2'b00}, write_data);
                data[word_index] <= write_data;
            end
        end
    end
endmodule
