# Kế hoạch Triển khai & Thiết kế Mẫu: Direct-Mapped Cache Controller

## 1. Kiến trúc & Thông số Chốt

```
  [CPU (Testbench)] ──► [Cache Controller (FSM)] ◄──► [Cache Memory (8 × 14-bit)]
                                   │
                                   ▼
                        [Main Memory (256 × 8-bit)]
```

| Thông số | Giá trị chốt |
|---|---|
| **Address / Data** | `8-bit` (`0x00`–`0xFF`) / `8-bit` (1 word) |
| **Số Cache line** | `8` dòng (`0`–`7`) |
| **Block size** | `1 word` (`Offset = 0 bit`) |
| **Cắt bit địa chỉ** | `Tag = addr[7:3]` (`5 bit`), `Index = addr[2:0]` (`3 bit`) |
| **Cấu trúc 1 dòng Cache** | `1 bit Valid` + `5 bit Tag` + `8 bit Data` = `14 bit` (tổng `112 bit`) |
| **Main Memory** | `256 × 8-bit` |
| **Chính sách Write** | **Write-through + No-write-allocate** (không dùng Dirty bit) |
| **FSM** | **Moore, 6 trạng thái**: `IDLE`, `LOOKUP`, `HIT_RD`, `HIT_WR`, `MISS_RD`, `MISS_WR` |
| **Clock / Reset** | `clk` sườn lên (`posedge`), `reset` tích cực mức cao (`1` = reset) |

---

## 2. Phân công Thành viên

- **Thành viên 1 (`feature/top-module`):** `src/top.v`, Port Interface, Git/PR, tích hợp hệ thống.
- **Thành viên 2 (`feature/cache-memory`):** `src/cache_memory.v` (8 dòng Cache, logic Hit/Miss).
- **Thành viên 3 (`feature/controller`):** `src/cache_controller.v` (Moore FSM 6 trạng thái).
- **Thành viên 4 (`feature/memory-tb`):** `src/main_memory.v`, `tb/cache_tb.v` (RAM 256×8 + 8 test case).
- **Thành viên 5 (`feature/docs-verification`):** `simulation/*.png`, `docs/*`, `presentation/slides.pptx`, `README.md`.

---

## 3. Quy ước Port Interface (Chốt chung cho toàn nhóm)

> **Note:** Quy ước tên chân, độ rộng bit và chiều `input`/`output` dưới đây là chuẩn cố định để 4 module cắm khớp vào `top.v`.

| Giao tiếp | Tên tín hiệu | Độ rộng | Chiều | Ý nghĩa |
|---|---|---|---|---|
| **Chung** | `clk`, `reset` | 1 bit | In | Xung nhịp (`posedge`) và Reset đồng bộ/bất đồng bộ mức cao (`1`) |
| **CPU ↔ Controller** | `cpu_req` | 1 bit | CPU → Ctrl | `1` = CPU gửi yêu cầu đọc/ghi |
| | `cpu_we` | 1 bit | CPU → Ctrl | `0` = Read, `1` = Write |
| | `cpu_addr` | 8 bit | CPU → Ctrl | Địa chỉ truy cập (`0x00`–`0xFF`) |
| | `cpu_wdata` | 8 bit | CPU → Ctrl | Dữ liệu ghi từ CPU |
| | `cpu_rdata` | 8 bit | Ctrl → CPU | Dữ liệu đọc trả về CPU |
| | `cpu_ready` | 1 bit | Ctrl → CPU | `1` = Rảnh / Đã xong; `0` = Đang xử lý |
| **Controller ↔ Cache** | `cache_index` | 3 bit | Ctrl → Cache | `addr_reg[2:0]` chọn 1 trong 8 dòng |
| | `cache_tag_in` | 5 bit | Ctrl → Cache | `addr_reg[7:3]` để so khớp hoặc nạp mới |
| | `cache_wdata` | 8 bit | Ctrl → Cache | Dữ liệu ghi vào Cache (`cpu_wdata` hoặc `mem_rdata`) |
| | `cache_we` | 1 bit | Ctrl → Cache | `1` = Ghi `data_array` |
| | `cache_alloc` | 1 bit | Ctrl → Cache | `1` = Cập nhật cả `tag_array` và `valid_array = 1` (dùng khi `MISS_RD`) |
| | `cache_hit` | 1 bit | Cache → Ctrl | `1` nếu `valid[index] && tag[index] == tag_in` |
| | `cache_rdata` | 8 bit | Cache → Ctrl | Dữ liệu đọc ra từ `data_array[index]` |
| **Controller ↔ RAM** | `mem_req` | 1 bit | Ctrl → RAM | `1` = Yêu cầu đọc/ghi Main Memory |
| | `mem_we` | 1 bit | Ctrl → RAM | `0` = Read, `1` = Write |
| | `mem_addr` | 8 bit | Ctrl → RAM | Địa chỉ gửi xuống RAM |
| | `mem_wdata` | 8 bit | Ctrl → RAM | Dữ liệu ghi xuống RAM |
| | `mem_rdata` | 8 bit | RAM → Ctrl | Dữ liệu đọc từ RAM |
| | `mem_ready` | 1 bit | RAM → Ctrl | `1` = RAM hoàn tất đọc/ghi (Handshake) |

### Bảng chân trị đầu ra Moore FSM (6 trạng thái)

| Trạng thái | `cpu_ready` | `cache_we` | `cache_alloc` | `mem_req` | `mem_we` | Điều kiện chuyển tiếp |
|---|---|---|---|---|---|---|
| `IDLE` (`3'd0`) | `1` | `0` | `0` | `0` | `0` | `cpu_req == 1` → `LOOKUP` |
| `LOOKUP` (`3'd1`) | `0` | `0` | `0` | `0` | `0` | Rẽ 4 nhánh theo `cache_hit` & `we_reg` |
| `HIT_RD` (`3'd2`) | `1` | `0` | `0` | `0` | `0` | Luôn về `IDLE` |
| `HIT_WR` (`3'd3`) | `0` | `1` | `0` | `1` | `1` | `mem_ready == 1` → `IDLE` |
| `MISS_RD` (`3'd4`) | `0` | `mem_ready` | `mem_ready` | `1` | `0` | `mem_ready == 1` → `IDLE` |
| `MISS_WR` (`3'd5`) | `0` | `0` | `0` | `1` | `1` | `mem_ready == 1` → `IDLE` |

---

## 4. Quy trình Thực hiện & Code Mẫu (Chưa tạo file thật)

### Bước 1: Khởi tạo Git & Chốt Interface (Tuần 1 — Ngày 1)
1. TV1 tạo nhánh `develop` từ `main`; các thành viên tách nhánh `feature/*`.
2. Cả nhóm duyệt bảng Port Interface ở Mục 3.

### Bước 2–3: Code Độc lập Các Module (Tuần 1 — Ngày 2–6)

#### File mẫu 1: `src/cache_memory.v` (TV2)
```verilog
module cache_memory (
    input  wire       clk,
    input  wire       reset,
    input  wire [2:0] index,
    input  wire [4:0] tag_in,
    input  wire [7:0] wdata,
    input  wire       we,       // 1: ghi data_array
    input  wire       alloc,    // 1: ghi thêm tag_array và valid_array = 1
    output wire       hit,
    output wire [7:0] rdata
);
    reg [7:0] data_array  [0:7];
    reg [4:0] tag_array   [0:7];
    reg       valid_array [0:7];
    integer i;

    // Kiểm tra Hit tổ hợp
    assign hit   = valid_array[index] && (tag_array[index] == tag_in);
    assign rdata = data_array[index];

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
```

#### File mẫu 2: `src/cache_controller.v` (TV3)
```verilog
module cache_controller (
    input  wire       clk,
    input  wire       reset,
    // CPU interface
    input  wire       cpu_req,
    input  wire       cpu_we,
    input  wire [7:0] cpu_addr,
    input  wire [7:0] cpu_wdata,
    output reg  [7:0] cpu_rdata,
    output reg        cpu_ready,
    // Cache interface
    output wire [2:0] cache_index,
    output wire [4:0] cache_tag_in,
    output wire [7:0] cache_wdata,
    output reg        cache_we,
    output reg        cache_alloc,
    input  wire       cache_hit,
    input  wire [7:0] cache_rdata,
    // Main Memory interface
    output reg        mem_req,
    output reg        mem_we,
    output wire [7:0] mem_addr,
    output wire [7:0] mem_wdata,
    input  wire [7:0] mem_rdata,
    input  wire       mem_ready
);
    localparam [2:0]
        IDLE    = 3'd0,
        LOOKUP  = 3'd1,
        HIT_RD  = 3'd2,
        HIT_WR  = 3'd3,
        MISS_RD = 3'd4,
        MISS_WR = 3'd5;

    reg [2:0] state, next_state;
    reg [7:0] addr_reg, wdata_reg;
    reg       we_reg;

    assign cache_index  = addr_reg[2:0];
    assign cache_tag_in = addr_reg[7:3];
    assign mem_addr     = addr_reg;
    assign mem_wdata    = wdata_reg;
    assign cache_wdata  = (state == MISS_RD) ? mem_rdata : wdata_reg;

    // Khối 1: Thanh ghi trạng thái & chốt yêu cầu CPU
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

    // Khối 2: Logic chuyển trạng thái (có default tránh Inferred Latch)
    always @(*) begin
        case (state)
            IDLE:    next_state = cpu_req ? LOOKUP : IDLE;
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

    // Khối 3: Logic đầu ra Moore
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
```

#### File mẫu 3: `src/main_memory.v` (TV4)
```verilog
module main_memory (
    input  wire       clk,
    input  wire       reset,
    input  wire       mem_req,
    input  wire       mem_we,
    input  wire [7:0] mem_addr,
    input  wire [7:0] mem_wdata,
    output reg  [7:0] mem_rdata,
    output reg        mem_ready
);
    reg [7:0] mem [0:255];
    integer i;

    initial begin
        for (i = 0; i < 256; i = i + 1)
            mem[i] = i[7:0]; // Khởi tạo mem[addr] = addr để dễ đối sánh
    end

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            mem_rdata <= 8'd0;
            mem_ready <= 1'b0;
        end else if (mem_req && !mem_ready) begin
            if (mem_we)
                mem[mem_addr] <= mem_wdata;
            else
                mem_rdata <= mem[mem_addr];
            mem_ready <= 1'b1; // Hoàn tất sau 1 chu kỳ clk
        end else begin
            mem_ready <= 1'b0;
        end
    end
endmodule
```

#### File mẫu 4: `src/top.v` (TV1)
```verilog
module top (
    input  wire       clk,
    input  wire       reset,
    input  wire       cpu_req,
    input  wire       cpu_we,
    input  wire [7:0] cpu_addr,
    input  wire [7:0] cpu_wdata,
    output wire [7:0] cpu_rdata,
    output wire       cpu_ready
);
    wire [2:0] cache_index;
    wire [4:0] cache_tag_in;
    wire [7:0] cache_wdata, cache_rdata;
    wire       cache_we, cache_alloc, cache_hit;

    wire       mem_req, mem_we, mem_ready;
    wire [7:0] mem_addr, mem_wdata, mem_rdata;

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

    cache_memory u_cache (
        .clk(clk), .reset(reset),
        .index(cache_index), .tag_in(cache_tag_in),
        .wdata(cache_wdata), .we(cache_we), .alloc(cache_alloc),
        .hit(cache_hit), .rdata(cache_rdata)
    );

    main_memory u_mem (
        .clk(clk), .reset(reset),
        .mem_req(mem_req), .mem_we(mem_we), .mem_addr(mem_addr),
        .mem_wdata(mem_wdata), .mem_rdata(mem_rdata), .mem_ready(mem_ready)
    );
endmodule
```

### Bước 4: Ghép mạch & Testbench (`tb/cache_tb.v`) (Tuần 1–2)

#### File mẫu 5: `tb/cache_tb.v` (TV4)
```verilog
`timescale 1ns/1ps
module cache_tb;
    reg        clk, reset, cpu_req, cpu_we;
    reg  [7:0] cpu_addr, cpu_wdata;
    wire [7:0] cpu_rdata;
    wire       cpu_ready;
    integer    i, pass_cnt, fail_cnt;

    top dut (
        .clk(clk), .reset(reset),
        .cpu_req(cpu_req), .cpu_we(cpu_we),
        .cpu_addr(cpu_addr), .cpu_wdata(cpu_wdata),
        .cpu_rdata(cpu_rdata), .cpu_ready(cpu_ready)
    );

    always #5 clk = ~clk; // Chu kỳ 10ns

    task cpu_read(input [7:0] addr, input [7:0] exp, input [127:0] name);
        begin
            @(negedge clk);
            cpu_req = 1; cpu_we = 0; cpu_addr = addr;
            @(negedge clk);
            cpu_req = 0;
            wait(cpu_ready == 1);
            if (cpu_rdata === exp) begin
                $display("[PASS] %0s | Addr=0x%02h Exp=0x%02h Act=0x%02h", name, addr, exp, cpu_rdata);
                pass_cnt = pass_cnt + 1;
            end else begin
                $display("[FAIL] %0s | Addr=0x%02h Exp=0x%02h Act=0x%02h", name, addr, exp, cpu_rdata);
                fail_cnt = fail_cnt + 1;
            end
        end
    endtask

    task cpu_write(input [7:0] addr, input [7:0] data);
        begin
            @(negedge clk);
            cpu_req = 1; cpu_we = 1; cpu_addr = addr; cpu_wdata = data;
            @(negedge clk);
            cpu_req = 0;
            wait(cpu_ready == 1);
        end
    endtask

    initial begin
        $dumpfile("simulation/cache.vcd");
        $dumpvars(0, cache_tb);
        clk = 0; reset = 1; cpu_req = 0; cpu_we = 0;
        cpu_addr = 0; cpu_wdata = 0; pass_cnt = 0; fail_cnt = 0;

        #12 reset = 0;
        wait(cpu_ready == 1);

        // 1. Reset check
        for (i = 0; i < 8; i = i + 1)
            if (dut.u_cache.valid_array[i] !== 1'b0) fail_cnt = fail_cnt + 1;

        // 2. Read Miss -> 3. Read Hit
        cpu_read(8'h05, 8'h05, "Read Miss 0x05");
        cpu_read(8'h05, 8'h05, "Read Hit  0x05");

        // 4. Write Hit -> Read lại kiểm tra
        cpu_write(8'h05, 8'hAA);
        cpu_read(8'h05, 8'hAA, "Write Hit 0x05");

        // 5. Write Miss (No-write-allocate: chỉ ghi RAM)
        cpu_write(8'h10, 8'h55);
        cpu_read(8'h10, 8'h55, "Write Miss->Rd");

        // 6. Conflict Miss (0x25 cùng Index 101 với 0x05)
        cpu_read(8'h25, 8'h25, "Conflict  0x25");
        cpu_read(8'h05, 8'hAA, "Re-read   0x05");

        // 7-8. Truy cập tuần tự & Biên 0x00, 0xFF
        cpu_read(8'h00, 8'h00, "Boundary  0x00");
        cpu_read(8'hFF, 8'hFF, "Boundary  0xFF");

        $display("DONE: PASS=%0d FAIL=%0d", pass_cnt, fail_cnt);
        #20 $finish;
    end
endmodule
```

### Bước 5: Biên dịch & Chạy Testbench (Tuần 2)
> **Note:** `iverilog` biên dịch toàn bộ `.v` thành file thực thi; `vvp` chạy file đó để in log `PASS/FAIL` và sinh file sóng `.vcd`.

```powershell
# 1. Biên dịch 4 file thiết kế + 1 file testbench thành file chạy simulation/cache_sim
iverilog -o simulation/cache_sim src/cache_memory.v src/cache_controller.v src/main_memory.v src/top.v tb/cache_tb.v

# 2. Chạy mô phỏng (in kết quả PASS/FAIL và tạo simulation/cache.vcd)
vvp simulation/cache_sim
```

---

### Bước 6: Mở GTKWave, Kiểm tra Waveform & Xuất Bằng chứng (Tuần 2–3)

#### 6.1 Lệnh mở GTKWave
```powershell
gtkwave simulation/cache.vcd
```

#### 6.2 Chọn các tín hiệu cần xem (kéo từ cây `cache_tb` → `dut` vào khung *Signals*)
*(Mẹo: Chuột phải vào các tín hiệu nhiều bit → **Data Format → Hexadecimal** để đọc địa chỉ/dữ liệu dạng `05`, `AA` cho dễ nhìn).*

| Nhóm | Tín hiệu cần kéo vào | Ý nghĩa (Thể hiện cho điều gì) |
|---|---|---|
| **CPU** | `clk`, `reset` | Nhịp đồng hồ (`10ns`) và thời điểm xóa Cache ban đầu (`reset = 1`). |
| | `cpu_req`, `cpu_we` | CPU có gửi lệnh không (`1` = có) và lệnh gì (`0` = Đọc, `1` = Ghi). |
| | `cpu_addr`, `cpu_wdata` | Địa chỉ CPU hỏi và dữ liệu CPU muốn ghi. |
| | `cpu_rdata`, `cpu_ready` | Dữ liệu trả về cho CPU và cờ báo rảnh/xong lệnh (`1` = xong). |
| **Controller (`u_ctrl`)** | `state[2:0]` | Trạng thái hiện tại của FSM: `0=IDLE`, `1=LOOKUP`, `2=HIT_RD`, `3=HIT_WR`, `4=MISS_RD`, `5=MISS_WR`. |
| | `cache_hit` | Kết quả so khớp của Cache (`1` = Hit, `0` = Miss). |
| | `cache_we`, `cache_alloc` | Lệnh cho phép ghi Cache (`we=1`) và cấp phát Tag+Valid mới (`alloc=1`). |
| | `cache_index`, `cache_tag_in` | 3 bit Index (chọn dòng) và 5 bit Tag tách ra từ `cpu_addr`. |
| **RAM (`u_ctrl` / `u_mem`)** | `mem_req`, `mem_we` | Controller có gọi RAM dậy không (`1` = gọi) và gọi để Đọc (`0`) hay Ghi (`1`). |
| | `mem_rdata`, `mem_ready` | Dữ liệu RAM trả về và cờ RAM báo xong (`1`). |

#### 6.3 Những điểm BẮT BUỘC phải soi & kiểm chứng cho 5 ảnh bằng chứng
Zoom sát vào từng khoảng thời gian của mỗi test case, đối chiếu các dấu hiệu sau rồi chụp lưu vào `simulation/`:

1. **`simulation/read_hit.png` (TC3 — Đọc `0x05` lần 2):**
   - `state` chuyển `0 (IDLE) → 1 (LOOKUP) → 2 (HIT_RD) → 0 (IDLE)`.
   - `cache_hit = 1`.
   - **Điểm ăn tiền nhất:** `mem_req = 0` suốt quá trình (tuyệt đối không gọi RAM), `cpu_rdata` trả về `05`.
2. **`simulation/read_miss.png` (TC2 — Đọc `0x05` lần đầu):**
   - `state` chuyển `0 (IDLE) → 1 (LOOKUP) → 4 (MISS_RD) → 0 (IDLE)`.
   - `cache_hit = 0`.
   - `mem_req` nhảy lên `1`, chờ `mem_ready = 1` thì `cache_we = 1` và `cache_alloc = 1` bật lên 1 nhịp để nạp vào dòng `5`.
3. **`simulation/write_hit.png` (TC4 — Ghi `0xAA` vào `0x05`):**
   - `state` chuyển `0 (IDLE) → 1 (LOOKUP) → 3 (HIT_WR) → 0 (IDLE)`.
   - `cache_hit = 1`, `cpu_we = 1`.
   - Thấy **cả hai** cùng bật: `cache_we = 1` (sửa Cache, `cache_alloc = 0`) VÀ `mem_req = 1, mem_we = 1` (sửa RAM — chứng minh **Write-through**).
4. **`simulation/write_miss.png` (TC5 — Ghi `0x55` vào `0x10`):**
   - `state` chuyển `0 (IDLE) → 1 (LOOKUP) → 5 (MISS_WR) → 0 (IDLE)`.
   - `cache_hit = 0`.
   - **Điểm cần quan tâm:** `mem_req = 1, mem_we = 1` (ghi xuống RAM) nhưng `cache_we = 0, cache_alloc = 0` (không đụng vào Cache — chứng minh **No-write-allocate**).
5. **`simulation/conflict_miss.png` (TC6a — Đọc `0x25`):**
   - `cache_index` vẫn là `5` (trùng dòng với `0x05`), nhưng `cache_tag_in` đổi từ `00` sang `04` → `cache_hit = 0`.
   - `state` vào `4 (MISS_RD)`, `mem_req = 1`, nạp đè `0x25` vào dòng `5`.

---

### Bước 7: Hoàn thiện Tài liệu & Tập Demo (Tuần 3)
- Cập nhật `docs/architecture.png`, `docs/fsm.png` khớp 100% tên tín hiệu trong code.
- Hoàn thiện `docs/report.pdf`, `README.md`, `presentation/slides.pptx` (chèn 5 ảnh `simulation/*.png` và bảng kết quả `PASS/FAIL`).
- Tập demo chạy trực tiếp `vvp` + mở `gtkwave` và giải thích luồng cho cả nhóm.
