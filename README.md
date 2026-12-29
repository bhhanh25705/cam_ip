# Thiết kế IP bộ nhớ CAM trên FPGA

**Bùi Hồng Hạnh · DT070214 · Lớp L02**

Môn học: Thiết kế hệ thống nhúng - Khoa Điện tử - Vi mạch, Học viện Kỹ thuật Mật mã  
Giảng viên hướng dẫn: ThS. Nguyễn Thanh Ngọc

[Mã nguồn IP](ip_repo/cam_ip_1_0/) · [Chương trình Vitis](Workspace/cam_ip/src/) · [Ảnh minh chứng](images/)

## 1\. Giới thiệu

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
|Ưu tiên khi nhiều kết quả khớp|Chỉ số nhỏ nhất|
|Công cụ|Vivado 2022.2, Vitis 2022.2|

Độ trễ 10 ns được tính từ cạnh clock tiếp nhận lệnh tìm kiếm tại lõi đến cạnh clock chốt kết quả, không bao gồm thời gian giao dịch AXI4-Lite, polling của MicroBlaze hoặc truyền UART.

## 2\. Kiến trúc hệ thống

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

Minh chứng bổ sung: [đóng gói IP](images/ip_packaging.png) · [cấu hình BSP trên Vitis](images/vitis_bsp.png).

## 3\. Giao tiếp AXI4-Lite

### 3.1. Bản đồ địa chỉ

|Khối|Địa chỉ cơ sở|Phạm vi|
|-|-|-|
|CAM IP trong mô phỏng AXI VIP|`0xC0000000`|64 KiB|
|CAM IP trong hệ thống MicroBlaze|`0x44A00000`|64 KiB|
|AXI UART Lite|`0x40600000`|64 KiB|
|Bộ nhớ cục bộ MicroBlaze|`0x00000000`|64 KiB|

Vùng 64 KiB là phạm vi địa chỉ được ánh xạ cho ngoại vi CAM trong Address Editor, không phải dung lượng lưu trữ của CAM. Giao tiếp AXI4-Lite của CAM IP trong thiết kế này có bus địa chỉ nội bộ 4 bit (C_S_AXI_ADDR_WIDTH = 4), cung cấp bốn thanh ghi 32 bit tại các offset chuẩn `0x00`, `0x04`, `0x08` và `0x0C`. Phần mềm chỉ sử dụng các offset này tính từ địa chỉ cơ sở của CAM IP.

Xem Address Editor: [mô phỏng AXI VIP](images/axi_vip_address.png) · [hệ thống MicroBlaze](images/address_editor.png).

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

Xung DONE tại CAM Core được lớp AXI giữ lại dưới dạng cờ sticky để chương trình không bỏ lỡ trạng thái hoàn thành. Khi thực hiện RESET phần mềm, CAM và trạng thái được xóa, thanh ghi KEY được giữ nguyên và không phát DONE như các lệnh ghi, tìm kiếm, xóa.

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

## 4\. Kết quả kiểm chứng

|Cấp kiểm thử|Kết quả|
|-|-|
|Mô phỏng CAM Core|**10/10 ca đạt**|
|Mô phỏng CAM IP qua AXI VIP|**12/12 ca đạt**|
|Tổng hợp và triển khai|Tạo bitstream thành công, không có failed routes|
|Debug trực tiếp trên FPGA|Đọc/ghi thanh ghi và kiểm tra kết quả tìm kiếm qua XSCT|
|Ứng dụng Vitis|Đã xây dựng menu và 12 ca kiểm thử; chưa có minh chứng tổng kết UART trên board|

### 4.1. Mô phỏng CAM Core

![Dạng sóng và kết quả kiểm thử CAM Core](images/cam_core_pass.png)

Testbench xác nhận `ALL CAM CORE TESTS PASSED` ở thời điểm 276 ns. Trên dạng sóng, yêu cầu SEARCH đầu tiên được tiếp nhận tại cạnh clock 45 ns, DONE và HIT được chốt tại cạnh 55 ns; trường hợp tìm kiếm không khớp cũng có độ trễ 10 ns.

Xem thêm: [dạng sóng tổng thể](images/cam_core_waveform.png).

### 4.2. Mô phỏng AXI VIP

![Block Design mô phỏng AXI VIP](images/axi_vip_bd.png)

![Kết quả 12 ca kiểm thử AXI VIP](images/axi_vip_pass.png)

AXI VIP hoạt động ở chế độ master, phát các giao dịch đọc/ghi thanh ghi của CAM IP. Bộ kiểm thử xác nhận cả 12 trường hợp tại 10 085 ns, bao gồm khóa trùng lặp, ghi đè, khóa bằng 0, mục nhớ 15, cả 16 mục khớp, truy cập thanh ghi chỉ đọc và reset phần mềm.

### 4.3. Kiểm thử trên FPGA qua XSCT

![Kiểm tra thanh ghi CAM trên FPGA bằng XSCT](images/xsct_debug.png)

Trong lần kiểm tra trực tiếp, sau khi ghi khóa `0xABCDEF01` và phát SEARCH, IP trả về:

|Thanh ghi|Giá trị trước tìm kiếm|Giá trị sau tìm kiếm|
|-|-|-|
|CTRL|`0x00000000`|`0x00000000`|
|KEY|`0x12345678`|`0xABCDEF01`|
|STATUS|`0x00000126`|`0x000000A6`|
|VECTOR|`0x02200200`|`0x02200020`|

Kết quả sau SEARCH xác nhận mục 5 khớp khóa, trong khi mục 5 và 9 đang hợp lệ. Kiểm thử XSCT xác nhận chức năng phần cứng trong các giao dịch quan sát được; kết quả này không phải tổng kết 12 ca chạy qua UART.

## 5\. Tài nguyên và định thời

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

Các ràng buộc định thời được khai báo đã được đáp ứng ở cấu hình 100 MHz. Báo cáo DRC ghi nhận 0 lỗi và 1 cảnh báo; báo cáo methodology có 5 cảnh báo cần xem xét, cùng các cổng I/O chưa khai báo input/output delay. Số liệu công suất là kết quả ước lượng của Vivado, không phải số đo trực tiếp trên board.

[Minh chứng tạo bitstream](images/implementation.png).

Báo cáo chi tiết: [Utilization](utilization_impl.rpt) · [Hierarchical Utilization](utilization_hierarchical.rpt) · [Timing](timing_impl.rpt) · [Clocks](clocks.rpt) · [Power](power_impl.rpt) · [DRC](drc_impl.rpt) · [Methodology](methodology_impl.rpt).

## 6\. Cấu trúc repository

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
├── images/
├── *.rpt
├── .gitignore
└── README.md
```

|Mã nguồn chính|Chức năng|
|-|-|
|[cam\_core.vhd](ip_repo/cam_ip_1_0/hdl/cam_core.vhd)|Logic lưu trữ và tìm kiếm song song|
|[cam\_ip\_v1\_0.vhd](ip_repo/cam_ip_1_0/hdl/cam_ip_v1_0.vhd)|Khối đỉnh IP|
|[cam\_ip\_v1\_0\_S\_AXI.vhd](ip_repo/cam_ip_1_0/hdl/cam_ip_v1_0_S_AXI.vhd)|AXI Slave, thanh ghi và điều khiển CAM|
|[tb\_cam\_core.vhd](ip_repo/cam_ip_1_0/src/tb_cam_core.vhd)|Testbench 10 ca của CAM Core|
|[cam\_ip\_tb.sv](cam_ip_sim/cam_ip_sim.srcs/sim_1/new/cam_ip_tb.sv)|Testbench 12 ca qua AXI VIP|
|[main.c](Workspace/cam_ip/src/main.c)|Chương trình điều khiển và kiểm thử trên MicroBlaze|

## 7\. Hướng dẫn mô phỏng và triển khai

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
7. Sử dụng menu để ghi, tìm kiếm, xóa, xem các mục hợp lệ, reset hoặc chạy bộ kiểm thử. Lựa chọn Run tests thay đổi dữ liệu đang lưu trong CAM.

Nếu mở project `.xpr` trên máy khác, có thể phải cập nhật đường dẫn IP Repository và tái tạo các output products trước khi chạy. Các file `.bit`, `.xsa`, `.elf` và thư mục build không được lưu trong repository vì được sinh lại từ thiết kế.

## 8\. Hướng phát triển

* Tăng số mục nhớ và tham số hóa độ rộng khóa.
* Nghiên cứu CAM có mask và các ứng dụng tra cứu bảng.
* Hoàn thiện kiểm thử UART trên board, bổ sung ràng buộc I/O và xử lý cảnh báo methodology.

