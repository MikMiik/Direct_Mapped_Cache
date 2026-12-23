`timescale 1ns/1ps

module cache_memory (
    input  wire       clk,      // Clock: xung nhịp đồng hồ
    input  wire       reset,    // Tín hiệu xóa trạng thái hợp lệ về 0 (mức 1 = reset)
    input  wire [2:0] index,    // 3 bit chọn 1 trong 8 dòng Cache (0..7)
    input  wire [4:0] tag_in,   // 5 bit Tag từ địa chỉ CPU để so khớp hoặc nạp mới
    input  wire [7:0] wdata,    // Write Data: dữ liệu 8-bit cần ghi vào Cache
    input  wire       we,       // Write Enable: 1 = cho phép ghi data_array
    input  wire       alloc,    // Allocate: 1 = ghi thêm tag_array và bật valid_array = 1
    output wire       hit,      // 1 = Cache Hit, 0 = Cache Miss
    output wire [7:0] rdata     // Read Data: dữ liệu 8-bit đọc ra từ dòng index
);
    // 8 dòng Cache: mỗi dòng gồm 8-bit Data + 5-bit Tag + 1-bit Valid = 14 bit
    reg [7:0] data_array  [0:7];
    reg [4:0] tag_array   [0:7];
    reg       valid_array [0:7];
    integer i;

    // Mạch tổ hợp: kiểm tra Hit và xuất dữ liệu đọc tức thời theo index (không chờ clk)
    assign hit   = valid_array[index] && (tag_array[index] == tag_in);
    assign rdata = data_array[index];

    // Mạch tuần tự: Reset hoặc Ghi dữ liệu tại cạnh lên xung nhịp (posedge clk = positive edge clk chỉ thực hiện cập nhật dữ liệu đúng tại khoảnh khắc tín hiệu clk vừa chuyển từ mức thấp (0) lên mức cao (1)
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            for (i = 0; i < 8; i = i + 1)
                valid_array[i] <= 1'b0;
        end else if (we) begin
            data_array[index] <= wdata;
            if (alloc) begin
                tag_array[index]   <= tag_in;
                valid_array[index] <= 1'b1;
            end
        end
    end
endmodule
