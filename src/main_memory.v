`timescale 1ns/1ps

module main_memory (
    input  wire       clk,       // Clock: xung nhịp đồng hồ
    input  wire       reset,     // Reset hệ thống (tích cực mức cao: 1 = reset)
    input  wire       mem_req,   // Memory Request: 1 = Controller yêu cầu đọc/ghi RAM
    input  wire       mem_we,    // Memory Write Enable: 0 = Read, 1 = Write
    input  wire [7:0] mem_addr,  // Địa chỉ 8-bit cần truy cập (0x00..0xFF)
    input  wire [7:0] mem_wdata, // Dữ liệu 8-bit cần ghi vào RAM
    output reg  [7:0] mem_rdata, // Dữ liệu 8-bit đọc ra từ RAM
    output reg        mem_ready  // 1 = RAM báo đã đọc/ghi xong (Handshake)
);
    // Mảng nhớ chính 256 ô, mỗi ô 8-bit (1 word)
    reg [7:0] mem [0:255];
    integer i;

    // Khởi tạo sẵn dữ liệu ban đầu: mem[addr] = addr để dễ đối sánh Expected/Actual
    initial begin
        for (i = 0; i < 256; i = i + 1)
            mem[i] = i[7:0];
    end

    // Xử lý đọc/ghi đồng bộ theo cạnh lên clk, reset bất đồng bộ mức cao
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            mem_rdata <= 8'd0;
            mem_ready <= 1'b0;
        end else if (mem_req && !mem_ready) begin
            if (mem_we)
                mem[mem_addr] <= mem_wdata; // Ghi dữ liệu vào ô nhớ mem_addr
            else
                mem_rdata <= mem[mem_addr]; // Đọc dữ liệu từ ô nhớ mem_addr
            mem_ready <= 1'b1;              // Báo đã hoàn tất sau 1 chu kỳ clk
        end else begin
            mem_ready <= 1'b0;              // Hạ ready về 0 sau 1 nhịp handshake
        end
    end
endmodule
