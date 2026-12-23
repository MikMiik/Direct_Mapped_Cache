# Xây dựng phần mềm mô phỏng hành vi của bộ nhớ đệm (Direct-Mapped Cache Controller)

> **Học phần:** MI4344 – Kiến trúc máy tính  
> **Trường:** Đại học Bách khoa Hà Nội — Khoa Toán - Tin  
> **Giảng viên hướng dẫn:** Nguyễn Đình Hân  
> **Nhóm thực hiện:** Nhóm 13

---

## 1. Giới thiệu đề tài

Dự án thiết kế, mô hình hóa ở mức RTL và mô phỏng hoạt động của **Bộ điều khiển bộ nhớ đệm ánh xạ trực tiếp (Direct-Mapped Cache Controller)** hỗ trợ đọc/ghi bằng ngôn ngữ mô tả phần cứng **Verilog (IEEE 1364)**, kèm theo bộ kiểm thử tự động (self-checking testbench), phân tích dạng sóng (**GTKWave**) và giao diện web mô phỏng trực quan (`ui/`).

### Thành viên Nhóm 13
| MSSV | Họ và tên |
|---|---|
| 202418994 | Nguyễn Mạnh Tiến |
| 202418946 | Phạm Văn Minh |
| 202418986 | Cao Đức Thắng |
| 202419002 | Trần Quốc Trọng |
| 202418950 | Lê Thiêm Nam |

---

## 2. Thông số & Kiến trúc hệ thống

```text
  [CPU (Testbench)] ──► [Cache Controller (FSM)] ◄──► [Cache Memory (8 × 14-bit)]
                                   │
                                   ▼
                        [Main Memory (256 × 8-bit)]
```

| Thông số | Giá trị thiết kế |
|---|---|
| **Address / Data** | `8-bit` (`0x00`–`0xFF`) / `8-bit` (1 word) |
| **Số dòng Cache** | `8` dòng (`0`–`7`), `Index = addr[2:0]` (`3 bit`) |
| **Kích thước Block** | `1 word` (`Offset = 0 bit`) |
| **Tag** | `Tag = addr[7:3]` (`5 bit`) |
| **Cấu trúc 1 dòng Cache** | `1 bit Valid` + `5 bit Tag` + `8 bit Data` = `14 bit` (tổng `112 bit`) |
| **Main Memory** | `256 × 8-bit`, khởi tạo `mem[i] = i`, handshake `mem_req`/`mem_ready` (trễ 1 chu kỳ) |
| **Chính sách ghi** | **Write-through + No-write-allocate** (không dùng Dirty bit) |
| **FSM Controller** | 6 trạng thái: `IDLE`, `LOOKUP`, `HIT_RD`, `HIT_WR`, `MISS_RD`, `MISS_WR` |
| **Clock / Reset** | `clk` sườn lên (`posedge`), `reset` bất đồng bộ mức cao (`1`) |

---

## 3. Cấu trúc thư mục

```text
Direct_Mapped_Cache/
├── src/
│   ├── top.v               # Module đỉnh kết nối Controller, Cache Memory và Main Memory
│   ├── cache_memory.v      # Bộ nhớ đệm 8 dòng (Valid, Tag, Data) & mạch kiểm tra Hit/Miss
│   ├── cache_controller.v  # Bộ điều khiển FSM 6 trạng thái điều phối Đọc/Ghi
│   └── main_memory.v       # Mô hình bộ nhớ chính 256 × 8-bit (Handshake 1 chu kỳ)
├── tb/
│   └── cache_tb.v          # Testbench tích hợp tự kiểm tra (8 nhóm test case, 14 checks)
├── ui/
│   ├── index.html          # Giao diện web mô phỏng trực quan hành vi bộ nhớ đệm
│   ├── style.css
│   └── app.js
├── docs/                   # Kế hoạch và đặc tả yêu cầu chức năng
├── .gitignore
├── git.md                  # Quy ước làm việc Git của nhóm
└── README.md
```

---

## 4. Hướng dẫn cài đặt, truy cập và khai thác

### 4.1. Yêu cầu môi trường
- **Icarus Verilog** (`iverilog`, `vvp`) — biên dịch và chạy mô phỏng Verilog.
- **GTKWave** (`gtkwave`) — xem và phân tích dạng sóng `.vcd`.
- **Trình duyệt web** (Chrome / Edge / Firefox) — mở giao diện mô phỏng trực quan `ui/index.html`.

### 4.2. Tải mã nguồn về máy
```powershell
git clone https://github.com/MikMiik/Direct_Mapped_Cache.git
cd Direct_Mapped_Cache
```

### 4.3. Biên dịch & Chạy kiểm thử tự động (Testbench)
Tạo thư mục `simulation` (nếu chưa có), biên dịch toàn bộ module bằng `iverilog -Wall` và chạy mô phỏng bằng `vvp`:

```powershell
mkdir -Force simulation | Out-Null
iverilog -Wall -o simulation/cache_sim src/cache_memory.v src/cache_controller.v src/main_memory.v src/top.v tb/cache_tb.v
vvp simulation/cache_sim
```

**Kết quả kỳ vọng:** `0 warning`, `0 error`, và toàn bộ **`PASS = 14 | FAIL = 0`** bao phủ 8 nhóm kịch bản:
1. **TC1 – Reset:** Toàn bộ 8 bit `valid_array[0..7]` bằng `0`.
2. **TC2 – Read Miss (`0x05`):** Truy cập RAM (`mem_req = 1`), nạp dòng 5, trả về `0x05`.
3. **TC3 – Read Hit (`0x05`):** Lấy thẳng từ Cache, xác minh **`mem_req = 0`** suốt quá trình đọc.
4. **TC4 – Write Hit (`0x05 → 0xAA`):** Chứng minh **Write-through** (`Cache[5] = 0xAA` và `RAM[0x05] = 0xAA`).
5. **TC5 – Write Miss (`0x10 → 0x55`):** Chứng minh **No-write-allocate** (`valid_array[0] = 0`, chỉ cập nhật `RAM[0x10] = 0x55`).
6. **TC6 – Conflict Miss (`0x25` vs `0x05`):** Trùng `Index = 5`, khác `Tag`; `0x25` đẩy `0x05`, đọc lại `0x05` vẫn đúng `0xAA` từ RAM.
7. **TC7 – Truy cập tuần tự:** Ghi/đọc liên tiếp `0x01 → 0x11` và `0x02 → 0x22`.
8. **TC8 – Biên địa chỉ:** Đọc `0x00` (Index 0) và `0xFF` (Index 7).

### 4.4. Xem và phân tích dạng sóng (GTKWave)
Sau khi chạy `vvp simulation/cache_sim`, file `simulation/cache.vcd` sẽ được tự động sinh ra. Mở bằng lệnh:

```powershell
gtkwave simulation/cache.vcd
```

**Tín hiệu cần theo dõi** *(chuột phải các tín hiệu nhiều bit → Data Format → Hexadecimal)*:
- **CPU:** `clk`, `reset`, `cpu_req`, `cpu_we`, `cpu_addr`, `cpu_wdata`, `cpu_rdata`, `cpu_ready`
- **Controller (`u_ctrl`):** `state[2:0]` (`0=IDLE, 1=LOOKUP, 2=HIT_RD, 3=HIT_WR, 4=MISS_RD, 5=MISS_WR`), `cache_hit`, `cache_we`, `cache_alloc`, `cache_index`, `cache_tag_in`
- **Main Memory (`u_mem`):** `mem_req`, `mem_we`, `mem_rdata`, `mem_ready`

### 4.5. Khai thác giao diện web mô phỏng trực quan (`ui/`)
- **Cách 1 (trực tiếp):** Mở file `ui/index.html` bằng trình duyệt web (hoặc chạy `Start-Process ui/index.html` trên PowerShell).
- **Cách 2 (qua local server):**
  ```powershell
  python -m http.server 8000
  ```
  Sau đó truy cập: `http://localhost:8000/ui/`
