`timescale 1ns/1ps

module cache_tb;
    reg        clk;
    reg        reset;
    reg        cpu_req;
    reg        cpu_we;
    reg  [7:0] cpu_addr;
    reg  [7:0] cpu_wdata;
    wire [7:0] cpu_rdata;
    wire       cpu_ready;

    integer i;
    integer pass_cnt;
    integer fail_cnt;

    // Gắn toàn bộ hệ thống top.v lên bàn thí nghiệm (DUT = Device Under Test)
    top dut (
        .clk       (clk),
        .reset     (reset),
        .cpu_req   (cpu_req),
        .cpu_we    (cpu_we),
        .cpu_addr  (cpu_addr),
        .cpu_wdata (cpu_wdata),
        .cpu_rdata (cpu_rdata),
        .cpu_ready (cpu_ready)
    );

    // Tạo xung nhịp đồng hồ chu kỳ 10ns (5ns mức 0, 5ns mức 1)
    always #5 clk = ~clk;

    // Task kiểm tra đọc dữ liệu và so sánh Expected vs Actual
    task cpu_read(
        input [7:0]     addr,
        input [7:0]     expected,
        input [255:0]   test_name
    );
        begin
            @(negedge clk);
            cpu_req  = 1'b1;
            cpu_we   = 1'b0;
            cpu_addr = addr;

            @(negedge clk);
            cpu_req = 1'b0;

            // Chờ Controller báo xong
            wait (cpu_ready == 1'b1);
            #1;
            if (cpu_rdata === expected) begin
                $display("[PASS] %-28s | Addr=0x%02h | Exp=0x%02h | Act=0x%02h",
                         test_name, addr, expected, cpu_rdata);
                pass_cnt = pass_cnt + 1;
            end else begin
                $display("[FAIL] %-28s | Addr=0x%02h | Exp=0x%02h | Act=0x%02h",
                         test_name, addr, expected, cpu_rdata);
                fail_cnt = fail_cnt + 1;
            end
            // Đợi 1 nhịp clk để FSM chắc chắn về IDLE trước lệnh tiếp theo
            @(posedge clk);
        end
    endtask

    // Task ghi dữ liệu
    task cpu_write(
        input [7:0] addr,
        input [7:0] data
    );
        begin
            @(negedge clk);
            cpu_req   = 1'b1;
            cpu_we    = 1'b1;
            cpu_addr  = addr;
            cpu_wdata = data;

            @(negedge clk);
            cpu_req = 1'b0;

            wait (cpu_ready == 1'b1);
            @(posedge clk);
        end
    endtask

    initial begin
        // Xuất file sóng .vcd để mở bằng GTKWave
        $dumpfile("simulation/cache.vcd");
        $dumpvars(0, cache_tb);

        // Khởi tạo tín hiệu ban đầu
        clk       = 1'b0;
        reset     = 1'b1;
        cpu_req   = 1'b0;
        cpu_we    = 1'b0;
        cpu_addr  = 8'd0;
        cpu_wdata = 8'd0;
        pass_cnt  = 0;
        fail_cnt  = 0;

        // 1. Test Reset: toàn bộ valid_array phải về 0
        #12;
        reset = 1'b0;
        wait (cpu_ready == 1'b1);
        begin : reset_check
            reg reset_ok;
            reset_ok = 1'b1;
            for (i = 0; i < 8; i = i + 1) begin
                if (dut.u_cache.valid_array[i] !== 1'b0)
                    reset_ok = 1'b0;
            end
            if (reset_ok) begin
                $display("[PASS] %-28s | All 8 valid bits = 0", "TC1: Reset");
                pass_cnt = pass_cnt + 1;
            end else begin
                $display("[FAIL] %-28s | Valid bits not cleared", "TC1: Reset");
                fail_cnt = fail_cnt + 1;
            end
        end

        // 2. Read Miss (Cold Miss): đọc 0x05 lần đầu -> gọi RAM, nạp Cache
        cpu_read(8'h05, 8'h05, "TC2: Read Miss 0x05");

        // 3. Read Hit: đọc lại 0x05 -> lấy từ Cache (mem_req = 0)
        cpu_read(8'h05, 8'h05, "TC3: Read Hit  0x05");

        // 4. Write Hit: ghi 0xAA vào 0x05 -> cập nhật cả Cache và RAM (Write-through)
        cpu_write(8'h05, 8'hAA);
        cpu_read(8'h05, 8'hAA, "TC4: Write Hit 0x05->0xAA");

        // 5. Write Miss: ghi 0x55 vào 0x10 (chưa có trong Cache -> chỉ ghi RAM, không nạp Cache)
        cpu_write(8'h10, 8'h55);
        if (dut.u_cache.valid_array[3'b000] === 1'b0) begin
            $display("[PASS] %-28s | Cache line 0 still invalid (no-write-allocate)", "TC5: Write Miss 0x10");
            pass_cnt = pass_cnt + 1;
        end else begin
            $display("[FAIL] %-28s | Cache line 0 unexpectedly allocated", "TC5: Write Miss 0x10");
            fail_cnt = fail_cnt + 1;
        end
        cpu_read(8'h10, 8'h55, "TC5b: Read after WriteMiss");

        // 6. Conflict Miss: 0x25 trùng Index 101 với 0x05 -> đuổi 0x05, nạp 0x25; đọc lại 0x05 vẫn đúng từ RAM
        cpu_read(8'h25, 8'h25, "TC6a: Conflict Miss 0x25");
        cpu_read(8'h05, 8'hAA, "TC6b: Re-read 0x05 (RAM)");

        // 7. Truy cập tuần tự liên tiếp
        cpu_write(8'h01, 8'h11);
        cpu_write(8'h02, 8'h22);
        cpu_read(8'h01, 8'h11, "TC7a: Seq Read 0x01");
        cpu_read(8'h02, 8'h22, "TC7b: Seq Read 0x02");

        // 8. Biên địa chỉ: 0x00 (Index 0) và 0xFF (Index 7)
        cpu_read(8'h00, 8'h00, "TC8a: Boundary 0x00");
        cpu_read(8'hFF, 8'hFF, "TC8b: Boundary 0xFF");

        $display("================================================================");
        $display("TONG KET MO PHONG: PASS = %0d | FAIL = %0d", pass_cnt, fail_cnt);
        $display("================================================================");
        #20 $finish;
    end
endmodule
