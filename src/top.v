`timescale 1ns/1ps

module top (
    input  wire       clk,       // Clock: xung nhịp đồng hồ
    input  wire       reset,     // Reset hệ thống (mức 1 = reset)
    input  wire       cpu_req,   // CPU Request: 1 = có yêu cầu đọc/ghi
    input  wire       cpu_we,    // CPU Write Enable: 0 = Read, 1 = Write
    input  wire [7:0] cpu_addr,  // Địa chỉ 8-bit từ CPU
    input  wire [7:0] cpu_wdata, // Dữ liệu 8-bit CPU muốn ghi
    output wire [7:0] cpu_rdata, // Dữ liệu 8-bit trả về CPU
    output wire       cpu_ready  // 1 = Rảnh / Đã hoàn thành yêu cầu
);
    // Dây nối nội bộ giữa Controller <-> Cache Memory
    wire [2:0] cache_index;
    wire [4:0] cache_tag_in;
    wire [7:0] cache_wdata, cache_rdata;
    wire       cache_we, cache_alloc, cache_hit;

    // Dây nối nội bộ giữa Controller <-> Main Memory
    wire       mem_req, mem_we, mem_ready;
    wire [7:0] mem_addr, mem_wdata, mem_rdata;

    // Lắp module Cache Controller (bộ não FSM)
    cache_controller u_ctrl (
        .clk(clk), .reset(reset),
        .cpu_req(cpu_req), .cpu_we(cpu_we), .cpu_addr(cpu_addr),
        .cpu_wdata(cpu_wdata), .cpu_rdata(cpu_rdata), .cpu_ready(cpu_ready),
        .cache_index(cache_index), .cache_tag_in(cache_tag_in),
        .cache_wdata(cache_wdata), .cache_we(cache_we),
        .cache_alloc(cache_alloc), .cache_hit(cache_hit), .cache_rdata(cache_rdata),
        .mem_req(mem_req), .mem_we(mem_we), .mem_addr(mem_addr),
        .mem_wdata(mem_wdata), .mem_rdata(mem_rdata), .mem_ready(mem_ready)
    );

    // Lắp module Cache Memory (8 dòng x 14-bit)
    cache_memory u_cache (
        .clk(clk), .reset(reset),
        .index(cache_index), .tag_in(cache_tag_in),
        .wdata(cache_wdata), .we(cache_we), .alloc(cache_alloc),
        .hit(cache_hit), .rdata(cache_rdata)
    );

    // Lắp module Main Memory (256 x 8-bit)
    main_memory u_mem (
        .clk(clk), .reset(reset),
        .mem_req(mem_req), .mem_we(mem_we), .mem_addr(mem_addr),
        .mem_wdata(mem_wdata), .mem_rdata(mem_rdata), .mem_ready(mem_ready)
    );
endmodule
