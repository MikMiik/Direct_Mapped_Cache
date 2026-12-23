`timescale 1ns/1ps

module cache_controller (
    input  wire       clk,          // Clock: xung nhịp đồng hồ
    input  wire       reset,        // Reset hệ thống (mức 1 = reset)
    // Giao tiếp với CPU (Testbench)
    input  wire       cpu_req,      // CPU Request: 1 = CPU gửi yêu cầu đọc/ghi
    input  wire       cpu_we,       // CPU Write Enable: 0 = Read, 1 = Write
    input  wire [7:0] cpu_addr,     // Địa chỉ 8-bit từ CPU
    input  wire [7:0] cpu_wdata,    // Dữ liệu 8-bit CPU muốn ghi
    output reg  [7:0] cpu_rdata,    // Dữ liệu 8-bit trả về CPU khi đọc xong
    output reg        cpu_ready,    // 1 = Controller rảnh / đã hoàn thành lệnh
    // Giao tiếp với Cache Memory
    output wire [2:0] cache_index,  // 3 bit thấp của địa chỉ chọn dòng Cache
    output wire [4:0] cache_tag_in, // 5 bit cao của địa chỉ gửi vào Cache
    output wire [7:0] cache_wdata,  // Dữ liệu ghi vào Cache
    output reg        cache_we,     // 1 = Cho phép ghi data_array của Cache
    output reg        cache_alloc,  // 1 = Cấp phát dòng mới (ghi Tag + Valid=1)
    input  wire       cache_hit,    // Kết quả Hit (1) / Miss (0) từ Cache
    input  wire [7:0] cache_rdata,  // Dữ liệu đọc từ Cache
    // Giao tiếp với Main Memory (RAM)
    output reg        mem_req,      // Memory Request: 1 = Gọi RAM đọc/ghi
    output reg        mem_we,       // Memory Write Enable: 0 = Read, 1 = Write
    output wire [7:0] mem_addr,     // Địa chỉ gửi xuống RAM
    output wire [7:0] mem_wdata,    // Dữ liệu ghi xuống RAM
    input  wire [7:0] mem_rdata,    // Dữ liệu đọc từ RAM trả về
    input  wire       mem_ready     // 1 = RAM báo đã đọc/ghi xong
);
    // Mã hóa 6 trạng thái Moore FSM
    localparam [2:0]
        IDLE    = 3'd0,
        LOOKUP  = 3'd1,
        HIT_RD  = 3'd2,
        HIT_WR  = 3'd3,
        MISS_RD = 3'd4,
        MISS_WR = 3'd5;

    reg [2:0] state, next_state;    // Trạng thái hiện tại và trạng thái kế tiếp
    reg [7:0] addr_reg, wdata_reg;  // Thanh ghi chốt địa chỉ & dữ liệu từ CPU
    reg       we_reg;               // Thanh ghi chốt lệnh Read (0) / Write (1)

    // Tách địa chỉ và chọn nguồn dữ liệu ghi vào Cache
    assign cache_index  = addr_reg[2:0];
    assign cache_tag_in = addr_reg[7:3];
    assign mem_addr     = addr_reg;
    assign mem_wdata    = wdata_reg;
    assign cache_wdata  = (state == MISS_RD) ? mem_rdata : wdata_reg;

    // Khối 1 (Tuần tự): Cập nhật trạng thái FSM và chốt tín hiệu tại sườn lên clk
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            state     <= IDLE;
            addr_reg  <= 8'd0;
            wdata_reg <= 8'd0;
            we_reg    <= 1'b0;
            cpu_rdata <= 8'd0;
        end else begin
            state <= next_state;
            if (state == IDLE && cpu_req) begin
                addr_reg  <= cpu_addr;
                wdata_reg <= cpu_wdata;
                we_reg    <= cpu_we;
            end
            if (state == LOOKUP && cache_hit && !we_reg)
                cpu_rdata <= cache_rdata;
            else if (state == MISS_RD && mem_ready)
                cpu_rdata <= mem_rdata;
        end
    end

    // Khối 2 (Tổ hợp): Tính trạng thái kế tiếp (có default tránh Inferred Latch)
    always @(*) begin
        case (state)
            IDLE:   next_state = cpu_req ? LOOKUP : IDLE;
            LOOKUP: begin
                if (cache_hit)
                    next_state = we_reg ? HIT_WR : HIT_RD;
                else
                    next_state = we_reg ? MISS_WR : MISS_RD;
            end
            HIT_RD:  next_state = IDLE;
            HIT_WR:  next_state = mem_ready ? IDLE : HIT_WR;
            MISS_RD: next_state = mem_ready ? IDLE : MISS_RD;
            MISS_WR: next_state = mem_ready ? IDLE : MISS_WR;
            default: next_state = IDLE;
        endcase
    end

    // Khối 3 (Tổ hợp Moore): Bật/tắt các công tắc điều khiển theo trạng thái hiện tại
    always @(*) begin
        cpu_ready   = 1'b0;
        cache_we    = 1'b0;
        cache_alloc = 1'b0;
        mem_req     = 1'b0;
        mem_we      = 1'b0;

        case (state)
            IDLE:   cpu_ready = 1'b1;
            HIT_RD: cpu_ready = 1'b1;
            HIT_WR: begin
                cache_we = 1'b1;
                mem_req  = 1'b1;
                mem_we   = 1'b1;
            end
            MISS_RD: begin
                mem_req     = 1'b1;
                cache_we    = mem_ready;
                cache_alloc = mem_ready;
            end
            MISS_WR: begin
                mem_req = 1'b1;
                mem_we  = 1'b1;
            end
            default: ;
        endcase
    end
endmodule
