# Thiết kế IP bộ nhớ CAM trên FPGA

**Bùi Hồng Hạnh · DT070214 · Lớp L02**

Môn học: Thiết kế hệ thống nhúng - Khoa Điện tử - Vi mạch, Học viện Kỹ thuật Mật mã  
Giảng viên hướng dẫn: ThS. Nguyễn Thanh Ngọc

[Mã nguồn IP](ip_repo/cam_ip_1_0/) · [Chương trình Vitis](Workspace/cam_ip/src/) · [Ảnh minh chứng](images/) · [Video demo](#video-demo)

## Video demo

| Video | Nội dung |
|---|---|
| [Video 1 – Kiểm thử chức năng trên FPGA](https://drive.google.com/file/d/1Rgq_O9Q0iKC4GtK0hLSEnP9bSwxX0PYy/view?usp=drivesdk) | Điều khiển CAM qua UART: ghi, tìm kiếm, xóa, reset và kiểm thử chức năng. |
| [Video 2 – Debug trên FPGA](https://drive.google.com/file/d/1lL3oFNGp6Idexbcpa3BUVKGQNUxkhCOj/view?usp=drivesdk) | Quan sát thanh ghi và biến tại breakpoint, truy cập thanh ghi bằng XSCT, tạo sai lệch KEY và kiểm tra khả năng phát hiện lỗi. |

**Kết quả:** CAM Core 10/10 ca đạt; AXI VIP 12/12 ca đạt; chương trình C trên kit 12/12 ca đạt. Trong thí nghiệm Debug tạo lỗi có chủ đích, TC01 không đạt (11/12 ca đạt); chạy lại không can thiệp đạt 12/12.

## 1. Giới thiệu

Đề tài thiết kế bộ nhớ CAM (Content-Addressable Memory) trên FPGA Digilent Arty A7-35T. Khác với RAM thông thường, CAM nhận khóa cần tìm và so sánh đồng thời với các mục nhớ hợp lệ, thay vì truy xuất từng mục theo địa chỉ.

Lõi CAM được viết bằng VHDL, đóng gói thành IP có giao tiếp AXI4-Lite và tích hợp vào hệ thống nhúng sử dụng vi xử lý mềm MicroBlaze. Chương trình C trên Vitis cung cấp giao diện điều khiển qua UART.

|Thông số|Giá trị|
|-|-|
|FPGA|Artix-7 — `xc7a35ticsg324-1L`|
|Số mục nhớ|16|
|Độ rộng khóa|32 bit|
|Dung lượng khóa|512 bit|
|Độ rộng chỉ số|4 bit (0–15)|
|Tần số clock|100 MHz|
|Độ trễ tìm kiếm tại CAM Core|1 chu kỳ (10 ns)|
|Giao tiếp|AXI4-Lite, dữ liệu 32 bit|
|Thao tác|Ghi, tìm kiếm, xóa, reset|
|Loại CAM|CAM nhị phân, so khớp chính xác (không dùng mặt nạ)|
|Điều khiển từ phần mềm|Polling STATUS, chưa sử dụng ngắt|
|Ưu tiên khi nhiều kết quả khớp|Chỉ số nhỏ nhất|
|Công cụ|Vivado 2022.2, Vitis 2022.2|

Độ trễ 10 ns được tính từ cạnh clock tiếp nhận lệnh tìm kiếm tại lõi đến cạnh clock chốt kết quả, không bao gồm thời gian giao dịch AXI4-Lite, polling của MicroBlaze hoặc truyền UART.

## 2. Kiến trúc hệ thống

### 2.1. CAM Core

CAM Core gồm mảng lưu trữ 16 khóa, thanh ghi Valid Vector, thanh ghi khóa tìm kiếm, 16 bộ so sánh song song và logic ưu tiên kết quả.

```text
Khóa tìm kiếm 32 bit
          │
          ▼
  Chốt khóa tìm kiếm
          │
          ▼
  16 bộ so sánh song song ◄── Mảng 16 khóa × 32 bit
          │
          ▼
  Lọc theo Valid Vector
          │
          ▼
  Logic xác định kết quả
          │
          ├── HIT / MISS / MULTI-HIT
          ├── MATCH INDEX (4 bit)
          └── MATCH VECTOR (16 bit)
```

* Ghi: lưu khóa tại mục được chọn và đặt bit hợp lệ tương ứng.
* Tìm kiếm: so sánh đồng thời với 16 mục nhớ, lọc theo Valid Vector và chốt kết quả ở cạnh clock tiếp theo.
* Xóa: bỏ tính hợp lệ của mục nhớ, không cần xóa giá trị khóa đang lưu.
* Reset: đưa nội dung và trạng thái CAM về trạng thái khởi tạo.

Nếu có nhiều khóa trùng nhau, IP trả về chỉ số nhỏ nhất và giữ đầy đủ các bit khớp trong Match Vector. Khi không tìm thấy khóa, cờ MISS được bật; chỉ số khớp không có ý nghĩa.

### 2.2. Tích hợp MicroBlaze

![Block Design hệ thống MicroBlaze](images/system_bd.png)

*Hệ thống MicroBlaze tích hợp CAM IP, AXI UART Lite và bộ nhớ cục bộ.*

MicroBlaze sử dụng bộ nhớ BRAM cục bộ 64 KiB cho lệnh và dữ liệu. AXI Interconnect kết nối cổng master của bộ xử lý với CAM IP và AXI UART Lite. Clocking Wizard cung cấp clock 100 MHz; MDM hỗ trợ nạp và debug qua JTAG. Việc tìm kiếm khóa được thực hiện trong phần cứng CAM, không phải bằng vòng lặp của CPU.

Minh chứng bổ sung: [đóng gói IP](images/package_ip.png) · [cấu hình BSP trên Vitis](images/vitis_bsp.png).

## 3. Giao tiếp AXI4-Lite

### 3.1. Bản đồ địa chỉ

|Khối|Địa chỉ cơ sở|Phạm vi|
|-|-|-|
|CAM IP trong mô phỏng AXI VIP|`0xC0000000`|64 KiB|
|CAM IP trong hệ thống MicroBlaze|`0x44A00000`|64 KiB|
|AXI UART Lite|`0x40600000`|64 KiB|
|Bộ nhớ cục bộ MicroBlaze|`0x00000000`|64 KiB|

Vùng 64 KiB là phạm vi địa chỉ được ánh xạ cho ngoại vi CAM trong Address Editor, không phải dung lượng lưu trữ của CAM. Giao tiếp AXI4-Lite của CAM IP trong thiết kế này có bus địa chỉ nội bộ 4 bit (C_S_AXI_ADDR_WIDTH = 4), cung cấp bốn thanh ghi 32 bit tại các offset chuẩn `0x00`, `0x04`, `0x08` và `0x0C`. Phần mềm chỉ sử dụng các offset này tính từ địa chỉ cơ sở của CAM IP.

Xem Address Editor: [mô phỏng AXI VIP](images/axi_vip_address.png) · [hệ thống MicroBlaze](images/system_address.png).

### 3.2. Các thanh ghi

|Thanh ghi|Offset|Quyền|Chức năng|
|-|-|-|-|
|`CTRL`|`0x00`|WO|Mã lệnh và chỉ số mục nhớ; đọc trả về 0|
|`KEY`|`0x04`|RW|Khóa ghi hoặc khóa tìm kiếm 32 bit|
|`STATUS`|`0x08`|RO|Trạng thái và chỉ số khớp|
|`VECTOR`|`0x0C`|RO|Valid Vector \[31:16], Match Vector \[15:0]|

**CTRL:** bit \[3:0] chứa mã lệnh one-hot; bit \[7:4] chứa chỉ số mục nhớ khi ghi hoặc xóa.

|Lệnh|Mã|
|-|-|
|WRITE|`0x01`|
|SEARCH|`0x02`|
|DELETE|`0x04`|
|RESET|`0x08`|

**STATUS:**

|Bit|Tên|Ý nghĩa|
|-|-|-|
|0|BUSY|IP đang xử lý|
|1|DONE|Hoàn thành lệnh|
|2|HIT|Có khóa khớp|
|3|MISS|Không có khóa khớp|
|4|MULTI-HIT|Nhiều mục nhớ trùng khớp|
|8:5|MATCH INDEX|Chỉ số nhỏ nhất khớp khóa|
|31:9|Reserved|Trả về 0|

Xung DONE tại CAM Core được lớp AXI giữ lại dưới dạng cờ sticky để chương trình không bỏ lỡ trạng thái hoàn thành. Cờ này được xóa khi tiếp nhận lệnh hợp lệ tiếp theo hoặc reset; chương trình đọc STATUS để chờ BUSY = 0 và DONE = 1. Riêng RESET được xác nhận bằng STATUS và VECTOR bằng 0. Khi thực hiện RESET phần mềm, CAM và trạng thái được xóa, thanh ghi KEY được giữ nguyên và không phát DONE như các lệnh ghi, tìm kiếm, xóa.

### 3.3. Ví dụ tìm kiếm

Ghi khóa `0x00000064` vào mục 5 bằng cách ghi KEY rồi ghi CTRL = `0x00000051`. Sau khi ghi hoàn tất, phát SEARCH với CTRL = `0x00000002`.

Nếu chỉ mục 5 khớp khóa, kết quả thu được:

|Kết quả|Giá trị|
|-|-|
|STATUS|`0x000000A6`|
|HIT / DONE|1 / 1|
|BUSY / MISS / MULTI-HIT|0 / 0 / 0|
|MATCH INDEX|5|
|MATCH VECTOR|`0x0020`|
|VALID VECTOR (nếu chỉ mục 5 hợp lệ)|`0x0020`|
|VECTOR (nếu chỉ mục 5 hợp lệ)|`0x00200020`|

## 4. Kết quả kiểm chứng

| Cấp kiểm thử | Kết quả ghi nhận |
|---|---|
| Mô phỏng CAM Core | **10/10 ca đạt**, tìm kiếm tại lõi mất 1 chu kỳ (10 ns) |
| Mô phỏng CAM IP qua AXI VIP | **12/12 ca đạt** |
| Tổng hợp và triển khai | Tạo bitstream thành công, không có failed routes |
| Kiểm thử chức năng qua UART | Ghi, tìm kiếm, xóa, reset và xem mục hợp lệ trên kit |
| Kiểm thử tự động qua UART | **12/12 ca đạt** |
| Debug trực tiếp qua XSCT | Đọc/ghi thanh ghi, đối chiếu STATUS và VECTOR |
| Debug tại breakpoint | Kiểm tra KEY, STATUS, VECTOR và biến `ok`, `passed` |
| Tạo lỗi có chủ đích | TC01 FAIL, **11/12** ca đạt; chạy lại bình thường **12/12** ca đạt |

### 4.1. Mô phỏng CAM Core

![Dạng sóng CAM Core](images/cam_core_sim.png)

![Kết quả kiểm thử CAM Core](images/cam_core_console.png)

Testbench VHDL xác nhận `ALL CAM CORE TESTS PASSED` tại 276 ns. Trên dạng sóng chi tiết, tại cạnh clock 35 ns ghi khóa 100 vào mục 5, làm Valid Vector bằng `0x0020`. Lệnh SEARCH được tiếp nhận tại cạnh 45 ns (BUSY = 1); đến cạnh 55 ns, BUSY = 0, DONE = HIT = 1 và MATCH INDEX = 5. Như vậy, độ trễ từ lúc tiếp nhận SEARCH tại lõi đến khi chốt kết quả là 10 ns.

| Ca | Kịch bản | Kết quả mong đợi | KQ |
|---|---|---|---|
| TC01 | Reset | Xóa trạng thái và các vector | PASS |
| TC02 | Ghi khóa 100 tại mục 5 | Valid Vector = 0x0020 | PASS |
| TC03 | Tìm thấy một mục | HIT = 1, index = 5 | PASS |
| TC04 | Không tìm thấy | MISS = 1, Match Vector = 0 | PASS |
| TC05 | Khóa trùng tại mục 2 và 5 | MULTI-HIT = 1, index = 2, Match Vector = 0x0024 | PASS |
| TC06 | Xóa mục 2 | Chỉ còn mục 5 khớp | PASS |
| TC07 | Khóa 0, mục 0 | HIT = 1, index = 0 | PASS |
| TC08 | Mục 15 | Match Vector = 0x8000 | PASS |
| TC09 | Ghi đè | Khóa cũ MISS, khóa mới HIT | PASS |
| TC10 | Reset phần mềm | Không còn mục hợp lệ | PASS |

Xem thêm: [dạng sóng chi tiết độ trễ](images/cam_core_latency.png).

### 4.2. Mô phỏng AXI VIP

![Block Design mô phỏng AXI VIP](images/axi_vip_bd.png)

![Kết quả 12 ca kiểm thử AXI VIP](images/axi_vip_console.png)

AXI VIP hoạt động ở chế độ master, phát các giao dịch đọc/ghi thanh ghi của CAM IP. Tcl Console xác nhận `12/12 AXI TESTS PASSED` tại 10 085 ns.

| Dạng sóng | Nội dung kiểm tra |
|---|---|
| [Toàn bộ giao dịch](images/axi_vip_result.png) | Năm kênh AW, W, B, AR, R |
| [Ghi KEY](images/axi_write_key.png) | AWADDR = 0x4, WDATA = 0x00000064, WSTRB = 0xF; phản hồi BRESP = 0 |
| [Ghi lệnh CTRL](images/axi_write_cmd.png) | Lệnh ghi mục 5 với CTRL = 0x51 |
| [Đọc kết quả HIT](images/axi_search_hit.png) | STATUS = 0x000000A6, VECTOR = 0x00200020 |
| [Đọc kết quả MISS](images/axi_search_miss.png) | STATUS = 0x0000000A khi RVALID xác nhận dữ liệu kết quả |

Dữ liệu hoặc địa chỉ được truyền trên từng kênh khi VALID và READY cùng bằng 1 tại cạnh lên của clock. RRESP/BRESP bằng 0 là phản hồi AXI OKAY, không thay thế cờ DONE của CAM.

### 4.3. Kiểm thử trên kit qua UART

![Giao diện menu điều khiển CAM](images/uart_menu.png)

Chương trình trên MicroBlaze truy cập các thanh ghi thông qua `Xil_Out32` và `Xil_In32`, sử dụng polling có giới hạn để chờ kết quả. UART Lite chạy ở cấu hình 9600 baud, 8N1. Menu gồm:

| Lựa chọn | Thao tác |
|---|---|
| 1 | Ghi khóa vào mục 0–15 |
| 2 | Tìm kiếm khóa nhập ở dạng hex |
| 3 | Xóa mục nhớ |
| 4 | Hiển thị Valid Vector và danh sách mục hợp lệ |
| 5 | Reset CAM |
| 6 | Chạy 12 ca kiểm thử tự động (xóa dữ liệu CAM) |

Sau khi reset, các kịch bản thủ công được thực hiện theo trình tự:

| Kịch bản | Thao tác | STATUS | VECTOR | Ảnh |
|---|---|---|---|---|
| Single Hit | Ghi khóa 0x64 vào mục 5; tìm 0x64 | 0x000000A6 | 0x00200020 | [Xem](images/uart_single_hit.png) |
| Miss | Tìm 0xFF | 0x0000000A | 0x00200000 | [Xem](images/uart_miss.png) |
| Multi-Hit | Ghi thêm 0x64 vào mục 2; tìm 0x64 | 0x00000056 | 0x00240024 | [Xem](images/uart_multi_hit.png) |
| Delete | Xóa mục 2; tìm lại 0x64 | 0x000000A6 | 0x00200020 | [Xem](images/uart_delete.png) |
| Reset | Reset rồi tìm 0xABCDEF01 | 0x0000000A | 0x00000000 | [Xem](images/uart_reset.png) |

Trong trường hợp Multi-Hit, HIT = 1, MULTI-HIT = 1, MATCH INDEX = 2 và Match Vector = Valid Vector = 0x0024.

![Tìm kiếm nhiều mục trùng khớp](images/uart_multi_hit.png)

#### Kiểm thử tự động: 12 ca

Chọn mục 6 để chạy `run_tests()`. Bộ kiểm thử trên kit tương ứng với bộ kiểm thử AXI VIP; TC01 ở ứng dụng sử dụng reset phần mềm thay cho reset phần cứng. Các giá trị dưới đây là kết quả ở những bước đối chiếu chính; một số ca kiểm thử có nhiều bước.

| Ca | Kịch bản | STATUS (hex) | VECTOR (hex) | AXI VIP / Kit |
|---|---|---|---|---|
| TC01 | Reset, ghi và đọc lại KEY | 00000000 | 00000000 | PASS / PASS |
| TC02 | Ghi mục 5 | 00000002 | 00200000 | PASS / PASS |
| TC03 | Single Hit, giữ DONE | 000000A6 | 00200020 | PASS / PASS |
| TC04 | Miss | 0000000A | 00200000 | PASS / PASS |
| TC05 | Multi-Hit, ưu tiên index nhỏ nhất | 00000056 | 00240024 | PASS / PASS |
| TC06 | Tìm lại sau khi xóa mục 2 | 000000A6 | 00200020 | PASS / PASS |
| TC07 | Khóa 0, mục 0 | 00000006 | 00210001 | PASS / PASS |
| TC08 | Mục 15 | 000001E6 | 80218000 | PASS / PASS |
| TC09 | Ghi đè, tìm khóa mới | 000000A6 | 80210020 | PASS / PASS |
| TC10 | Thanh ghi chỉ đọc, lệnh không hợp lệ | 000000A6 | 80210020 | PASS / PASS |
| TC11 | Cả 16 mục cùng khớp | 00000016 | FFFFFFFF | PASS / PASS |
| TC12 | Tìm kiếm sau reset phần mềm | 0000000A | 00000000 | PASS / PASS |

![Kết quả 12/12 ca kiểm thử trên Arty A7-35T](images/uart_tests.png)

Kết quả Serial Terminal: **KET QUA: 12/12 ca kiem thu dat**.

[Video 1 – Kiểm thử chức năng trên FPGA](https://drive.google.com/file/d/1Rgq_O9Q0iKC4GtK0hLSEnP9bSwxX0PYy/view?usp=drivesdk).

### 4.4. Đọc và ghi thanh ghi qua XSCT

![Kiểm tra thanh ghi CAM trên FPGA bằng XSCT](images/cam_xsct_debug.png)

Sau khi dừng MicroBlaze ở trạng thái chờ nhập UART, chọn target MicroBlaze đang được debug trong XSCT Console. Ghi KEY rồi ghi CTRL để điều khiển CAM trực tiếp qua JTAG. Các thao tác sau reset CAM, ghi hai khóa vào mục 9 và 5, sau đó tìm từng khóa:

```tcl
mwr 0x44A00000 0x00000008
mwr 0x44A00004 0x12345678
mwr 0x44A00000 0x00000091
mwr 0x44A00004 0xABCDEF01
mwr 0x44A00000 0x00000051
mwr 0x44A00004 0x12345678
mwr 0x44A00000 0x00000002
mrd 0x44A00000 4
mwr 0x44A00004 0xABCDEF01
mwr 0x44A00000 0x00000002
mrd 0x44A00000 4
```

| Thanh ghi | Tìm 0x12345678 | Tìm 0xABCDEF01 |
|---|---|---|
| CTRL | 0x00000000 | 0x00000000 |
| KEY | 0x12345678 | 0xABCDEF01 |
| STATUS | 0x00000126 | 0x000000A6 |
| VECTOR | 0x02200200 | 0x02200020 |

Ở hai phép tìm kiếm, Match Index lần lượt là 9 và 5, Valid Vector luôn bằng 0x0220. Logic CAM vẫn xử lý yêu cầu khi CPU dừng; việc so sánh không thực hiện bởi vòng lặp phần mềm.

### 4.5. Debug bằng breakpoint và Memory

Áp dụng phương pháp quan sát thanh ghi và tạo lỗi có chủ đích của Lab 3B (Debug trên MicroBlaze) cho CAM IP.

1. Chạy ứng dụng bằng Debug As trong Vitis, mở Variables, Memory, Breakpoints, Vitis Serial Terminal và XSCT Console.
2. Thêm Memory Monitor tại địa chỉ `0x44A00000`, chọn cách hiển thị Hex Integer.
3. Đặt breakpoint trong `run_tests()` tại các câu lệnh tương ứng dưới đây.
4. Resume để chương trình hiện menu, nhập lựa chọn 6 và Resume qua từng breakpoint.

| Điểm dừng | Dòng trong bản ghi hình | Vị trí |
|---|---:|---|
| BP1 | 149 | Trước khi kiểm tra KEY, sau reset và ghi 0x12345678 |
| BP2 | 156 | Sau khi ghi khóa 100 vào mục 5 |
| BP3 | 161 | Sau khi tìm khóa 100 và kiểm tra DONE, trước khi ghi nhận TC03 |

Số dòng có thể thay đổi nếu sửa mã nguồn; xác định breakpoint theo câu lệnh và chức năng.

| Giá trị | BP1 | BP2 | BP3 |
|---|---|---|---|
| KEY | 0x12345678 | 0x00000064 | 0x00000064 |
| STATUS | 0x00000000 | 0x00000002 | 0x000000A6 |
| VECTOR | 0x00000000 | 0x00200000 | 0x00200020 |
| ok | 1 | 1 | 1 |
| passed | 0 | 1 | 2 |

[BP1: ghi KEY](images/debug_bp1.png) · [BP2: ghi mục 5](images/debug_bp2.png) · [BP3: tìm thấy khóa](images/debug_bp3.png).

![Quan sát trạng thái và biến tại BP3](images/debug_bp3.png)

Chỉ bốn từ tại các offset 0x00–0x0C là các thanh ghi CAM được sử dụng; các giá trị lặp tại các hàng địa chỉ tiếp theo trong Memory không phải các mục khóa của CAM.

### 4.6. Tạo lỗi có chủ đích và chạy kiểm thử lại

Chạy lại bộ kiểm thử, dừng ở BP1 sau khi ghi KEY nhưng **trước** khi gọi hàm kiểm tra KEY. Tại XSCT Console, thay đổi KEY:

```tcl
mwr 0x44A00004 0x87654321
mrd 0x44A00000 4
```

![Tiêm sai lệch KEY trong lúc dừng tại BP1](images/debug_inject_error.png)

Tắt các breakpoint để chương trình chạy liên tục, sau đó Resume. Phần mềm mong đợi KEY = 0x12345678 nhưng đọc được 0x87654321, vì vậy TC01 báo FAIL. Các ca còn lại tiếp tục chạy.

![Phát hiện sai lệch tại TC01](images/debug_error_detected.png)

![Kết quả 11/12 ca đạt khi tạo lỗi có chủ đích](images/debug_error_result.png)

Sau khi chương trình hoàn tất, chọn mục 6 một lần nữa, không can thiệp thanh ghi.

![Kết quả chạy lại: 12/12 ca đạt](images/debug_recovery.png)

Việc trở về 12/12 là do chương trình thực hiện lại chuỗi reset và ghi giá trị kiểm thử, **không phải CAM tự sửa lỗi**. Thí nghiệm chứng minh chương trình phát hiện sai lệch dữ liệu tại thanh ghi KEY trong tình huống đã khảo sát.

[Video 2 – Debug trên FPGA](https://drive.google.com/file/d/1lL3oFNGp6Idexbcpa3BUVKGQNUxkhCOj/view?usp=drivesdk).

## 5. Tài nguyên và định thời

### 5.1. Tài nguyên FPGA sau Implementation

|Phạm vi|Slice LUT|Slice Register|BRAM 36 Kbit|DSP|
|-|-:|-:|-:|-:|
|CAM Core|284|585|0|0|
|CAM IP (gồm cả Core)|294|665|0|0|
|Toàn hệ thống|1 672|1 976|16|0|
|Khả dụng trên FPGA|20 800|41 600|50|90|

CAM IP sử dụng khoảng 1,41% LUT và 1,60% Slice Register của FPGA. Lõi không sử dụng BRAM hoặc DSP; 16 BRAM của toàn hệ thống phục vụ bộ nhớ MicroBlaze. CAM Core đã được tính trong CAM IP, do đó không cộng các hàng tài nguyên với nhau.

### 5.2. Định thời và công suất

![Timing Summary sau Implementation](images/timing_summary.png)

|Chỉ tiêu|Kết quả|
|-|-:|
|WNS (setup)|2,143 ns|
|WHS (hold)|0,062 ns|
|TNS / THS|0 ns / 0 ns|
|Failed routes|0|
|Công suất trên chip (ước lượng)|0,188 W|

Báo cáo Implementation đã lưu ghi nhận các ràng buộc định thời được khai báo đáp ứng ở cấu hình 100 MHz; đây là kết quả của toàn hệ thống tại lần triển khai được báo cáo, không phải phép đo Fmax riêng của CAM. Báo cáo DRC ghi nhận 0 lỗi và 1 cảnh báo; báo cáo methodology có 5 cảnh báo cần xem xét, cùng các cổng I/O chưa khai báo input/output delay. Số liệu công suất là kết quả ước lượng của Vivado, không phải số đo trực tiếp trên board.

[Minh chứng tạo bitstream](images/implementation.png).

Báo cáo chi tiết: [Utilization](utilization_impl.rpt) · [Hierarchical Utilization](utilization_hierarchical.rpt) · [Timing](timing_impl.rpt) · [Clocks](clocks.rpt) · [Power](power_impl.rpt) · [DRC](drc_impl.rpt) · [Methodology](methodology_impl.rpt).

## 6. Cấu trúc repository

```text
cam_ip/
├── ip_repo/cam_ip_1_0/
│   ├── hdl/
│   │   ├── cam_core.vhd
│   │   ├── cam_ip_v1_0.vhd
│   │   └── cam_ip_v1_0_S_AXI.vhd
│   ├── src/tb_cam_core.vhd
│   ├── bd/
│   ├── drivers/
│   ├── example_designs/
│   ├── xgui/
│   └── component.xml
├── cam_ip_sim/
│   ├── cam_ip_sim.xpr
│   └── cam_ip_sim.srcs/
│       ├── sim_1/new/cam_ip_tb.sv
│       └── sources_1/bd/design_1/
├── cam_system/
│   ├── cam_system.xpr
│   └── cam_system.srcs/sources_1/bd/system/
├── Workspace/cam_ip/src/
│   ├── main.c
│   ├── platform.c
│   ├── platform.h
│   ├── platform_config.h
│   └── lscript.ld
├── scripts/create_project.tcl
├── images/                       # Ảnh minh chứng mô phỏng, UART và Debug
├── *.rpt
├── .gitignore
└── README.md
```

|Mã nguồn chính|Chức năng|
|-|-|
|[cam_core.vhd](ip_repo/cam_ip_1_0/hdl/cam_core.vhd)|Logic lưu trữ và tìm kiếm song song|
|[cam_ip_v1_0.vhd](ip_repo/cam_ip_1_0/hdl/cam_ip_v1_0.vhd)|Khối đỉnh IP|
|[cam_ip_v1_0_S_AXI.vhd](ip_repo/cam_ip_1_0/hdl/cam_ip_v1_0_S_AXI.vhd)|AXI Slave, thanh ghi và điều khiển CAM|
|[tb_cam_core.vhd](ip_repo/cam_ip_1_0/src/tb_cam_core.vhd)|Testbench 10 ca của CAM Core|
|[cam_ip_tb.sv](cam_ip_sim/cam_ip_sim.srcs/sim_1/new/cam_ip_tb.sv)|Testbench 12 ca qua AXI VIP|
|[main.c](Workspace/cam_ip/src/main.c)|Chương trình điều khiển và kiểm thử trên MicroBlaze|

## 7. Hướng dẫn mô phỏng và triển khai

### 7.1. Yêu cầu

* Vivado 2022.2 có hỗ trợ Artix-7 và AXI Verification IP.
* Vitis 2022.2 và bộ phát triển Arty A7-35T nếu triển khai trên phần cứng.
* Digilent Board Files: `digilentinc.com:arty-a7-35:part0:1.0`.

Tải mã nguồn:

```bash
git clone https://github.com/bhhanh25705/cam_ip.git
cd cam_ip
```

### 7.2. Tạo lại project bằng Tcl

Mở terminal đã thiết lập môi trường Vivado tại thư mục gốc repository và chạy lệnh tương ứng:

```bash
vivado -mode batch -source scripts/create_project.tcl -tclargs core
vivado -mode batch -source scripts/create_project.tcl -tclargs vip
vivado -mode batch -source scripts/create_project.tcl -tclargs hw
```

|Đối số|Project được tạo trong `build/`|Top|
|-|-|-|
|`core`|`cam_core_sim`|`tb_cam_core` (simulation)|
|`vip`|`cam_ip_sim`|`cam_ip_tb` (simulation)|
|`hw`|`cam_system`|`system_wrapper` (design)|

Script không ghi đè project đã tồn tại. Các bước tạo project đã được kiểm tra về cú pháp và đường dẫn bằng môi trường mô phỏng lệnh Tcl; quy trình tái tạo từ script chưa được chạy kiểm chứng đầy đủ trên Vivado thực tế. Nếu gặp lỗi, sử dụng project `.xpr` và các bước thủ công bên dưới.

### 7.3. Chạy mô phỏng

**CAM Core:** tạo project RTL, thêm `cam_core.vhd` vào Design Sources, thêm `tb_cam_core.vhd` vào Simulation Sources và chọn `tb_cam_core` làm simulation top.

**AXI VIP:** mở `cam_ip_sim.xpr` hoặc project tương ứng trong `build/`. Nếu cần, đặt lại IP Repository thành `ip_repo/cam_ip_1_0`, sau đó Validate Design, Generate Output Products và Create HDL Wrapper cho `design_1`. Đặt Simulator Language là Mixed, giữ tên `design_1`, `design_1_wrapper` và `axi_vip_0` để khớp testbench.

Chọn **Run Simulation → Run Behavioral Simulation → Run All** và kiểm tra Tcl Console:

```text
ALL CAM CORE TESTS PASSED
KET QUA: TAT CA DUNG - 12/12 AXI TESTS PASSED
```

Hai dòng kết quả thuộc hai project mô phỏng riêng.

### 7.4. Chạy trên Arty A7-35T

1. Mở `cam_system.xpr` hoặc project phần cứng được tạo bởi Tcl. Thiết lập IP Repository nếu Vivado chưa nhận CAM IP; kiểm tra Board Part và địa chỉ CAM IP là `0x44A00000`.
2. Validate Design, Generate Output Products và tạo HDL Wrapper `system_wrapper` nếu chưa có.
3. Chạy Synthesis, Implementation, Generate Bitstream. Export Hardware với tùy chọn Include bitstream để tạo XSA.
4. Trên Vitis, tạo Platform Project từ XSA, sử dụng `microblaze_0` với hệ điều hành `standalone`. Kiểm tra stdin/stdout trong BSP được cấu hình cho UART Lite.
5. Tạo Application Project, nhập các file trong `Workspace/cam_ip/src/`, kiểm tra linker script phù hợp với bộ nhớ cục bộ 64 KiB rồi build ứng dụng.
6. Kết nối board qua USB, nạp bitstream, chạy ứng dụng ELF. Mở Serial Terminal, chọn đúng cổng COM và cấu hình **9600 baud, 8N1** theo IP UART Lite.
7. Sử dụng menu để ghi, tìm kiếm, xóa, xem các mục hợp lệ, reset hoặc chạy bộ kiểm thử. Lựa chọn 6 (Run tests) thay đổi dữ liệu đang lưu trong CAM. Để thử lại sau Debug, chọn mục 6 khi CPU đang chạy và tắt các breakpoint không còn cần dùng.

Nếu mở project `.xpr` trên máy khác, có thể phải cập nhật đường dẫn IP Repository và tái tạo các output products trước khi chạy. Các file `.bit`, `.xsa`, `.elf` và thư mục build không được lưu trong repository vì được sinh lại từ thiết kế.

## 8. Hạn chế và hướng phát triển

Thiết kế hiện tại có 16 mục cố định, so khớp chính xác, chưa có mặt nạ TCAM và chưa dùng cơ chế ngắt. Bộ kiểm thử đã kiểm chứng các chức năng nêu trên nhưng chưa kiểm thử riêng đầy đủ mọi tổ hợp WSTRB, trường hợp W đến trước AW và lệnh đến trong khi BUSY = 1.

* Tham số hóa số mục nhớ và độ rộng khóa; nghiên cứu kiến trúc lưu trữ hiệu quả hơn.
* Bổ sung mặt nạ tìm kiếm và cơ chế thông báo bằng ngắt nếu cần.
* Mở rộng kiểm thử AXI ở các tình huống biên, hoàn thiện ràng buộc I/O và xử lý cảnh báo methodology.
