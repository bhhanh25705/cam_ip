#include "platform.h"
#include "xparameters.h"
#include "xil_types.h"
#include "xil_io.h"
#include "xil_printf.h"
#include "xuartlite_l.h"

#define CAM_BASE  XPAR_CAM_IP_0_S_AXI_BASEADDR
#define UART_BASE XPAR_AXI_UARTLITE_0_BASEADDR

#define CTRL   0x00U
#define KEY    0x04U
#define STATUS 0x08U
#define VECTOR 0x0CU

#define CMD_WRITE  0x01U
#define CMD_SEARCH 0x02U
#define CMD_DELETE 0x04U
#define CMD_RESET  0x08U

#define ST_BUSY  0x01U
#define ST_DONE  0x02U
#define ST_HIT   0x04U
#define POLL_LIMIT 100000U

static u32 reg_read(u32 offset)
{
    return Xil_In32(CAM_BASE + offset);
}

static void reg_write(u32 offset, u32 value)
{
    Xil_Out32(CAM_BASE + offset, value);
}

// Cho den khi CAM ranh
static int wait_idle(void)
{
    u32 i;
    for (i = 0; i < POLL_LIMIT; i++)
        if (!(reg_read(STATUS) & ST_BUSY)) return 1;
    xil_printf("LOI: CAM ban qua lau\r\n");
    return 0;
}

// Cho DONE = 1, BUSY = 0
static int wait_done(void)
{
    u32 i;
    for (i = 0; i < POLL_LIMIT; i++)
        if ((reg_read(STATUS) & (ST_BUSY | ST_DONE)) == ST_DONE) return 1;
    xil_printf("LOI: CAM chua hoan thanh\r\n");
    return 0;
}

// Ham dung chung de gui lenh cho CAM
static int cam_cmd(u32 cmd, u32 index, u32 key)
{
    u32 i;
    if (index > 15U || !wait_idle()) return 0;
    if (cmd == CMD_WRITE || cmd == CMD_SEARCH) reg_write(KEY, key);
    // CTRL[7:4] chua chi so muc nho
    reg_write(CTRL, (index << 4) | cmd);

    // Reset xoa STATUS va VECTOR, khong bat DONE
    if (cmd != CMD_RESET) return wait_done();
    for (i = 0; i < POLL_LIMIT; i++)
        if (!reg_read(STATUS) && !reg_read(VECTOR)) return 1;
    xil_printf("LOI: Reset khong thanh cong\r\n");
    return 0;
}

static int cam_write(u32 index, u32 key) { return cam_cmd(CMD_WRITE, index, key); }
static int cam_search(u32 key) { return cam_cmd(CMD_SEARCH, 0, key); }
static int cam_delete(u32 index) { return cam_cmd(CMD_DELETE, index, 0); }
static int cam_reset(void) { return cam_cmd(CMD_RESET, 0, 0); }

// Hien thi cac muc hop le
static void show_valid(void)
{
    // 16 bit cao cua VECTOR la cac muc hop le
    u32 v = reg_read(VECTOR) >> 16;
    u32 i;
    xil_printf("VALID VECTOR = 0x%04x\r\nCac muc hop le:", v);
    if (!v) xil_printf(" Khong co");
    for (i = 0; i < 16U; ++i)
        if (v & (1U << i)) xil_printf(" %d", i);
    xil_printf("\r\n");
}

// Hien thi ket qua tim kiem
static void show_search(void)
{
    u32 s = reg_read(STATUS);
    u32 v = reg_read(VECTOR);
    xil_printf("STATUS       = 0x%08x\r\n", s);
    xil_printf("HIT          = %d\r\n", (s >> 2) & 1U);
    xil_printf("MISS         = %d\r\n", (s >> 3) & 1U);
    xil_printf("MULTI-HIT    = %d\r\n", (s >> 4) & 1U);
    if (s & ST_HIT)
        xil_printf("MATCH INDEX  = %d\r\n", (s >> 5) & 15U);
    else
        xil_printf("MATCH INDEX  = Khong co\r\n");
    // 16 bit thap cua VECTOR la cac muc khop
    xil_printf("MATCH VECTOR = 0x%04x\r\n", v & 0xFFFFU);
    xil_printf("VALID VECTOR = 0x%04x\r\n", v >> 16);
}

static int check_reg(u32 offset, u32 expected)
{
    u32 actual = reg_read(offset);
    if (actual == expected) return 1;
    xil_printf("LOI: offset=%x mong doi=%08x thuc te=%08x\r\n",
               offset, expected, actual);
    return 0;
}

// Kiem tra trang thai va vector
static int check_state(u32 status, u32 vector)
{
    int ok = check_reg(STATUS, status);
    return ok & check_reg(VECTOR, vector);
}

static int check_search(u32 key, u32 status, u32 vector)
{
    if (!cam_search(key)) return 0;
    xil_printf("Tim khoa=%08x STATUS=%08x VECTOR=%08x\r\n",
               key, reg_read(STATUS), reg_read(VECTOR));
    return check_state(status, vector);
}

static void result(const char *name, int ok, int *passed)
{
    xil_printf("%s: %s\r\n", ok ? "PASS" : "FAIL", name);
    if (ok) ++*passed;
}

// Kiem tra 12 truong hop tren kit
static void run_tests(void)
{
    int ok, passed = 0;
    u32 i;
    xil_printf("\r\nKIEM THU CAM TREN KIT\r\n");

    // TC01: Reset va kiem tra ghi doc KEY
    ok = cam_reset();
    reg_write(KEY, 0x12345678U);
    ok &= check_reg(KEY, 0x12345678U);
    ok &= check_reg(CTRL, 0U);
    ok &= check_state(0, 0);
    result("TC01 Reset va ghi doc KEY", ok, &passed);

    // TC02 - TC04: Ghi, tim thay va khong tim thay
    ok = cam_write(5, 100U);
    ok &= check_state(2U, 0x00200000U);
    ok &= check_reg(CTRL, 0U);
    result("TC02 Ghi khoa", ok, &passed);
    ok = check_search(100U, 0xA6U, 0x00200020U);
    ok &= check_reg(STATUS, 0xA6U);
    result("TC03 Tim thay mot muc va giu DONE", ok, &passed);
    result("TC04 Khong tim thay", check_search(255U, 0x0AU, 0x00200000U), &passed);

    // TC05 - TC06: Khoa trung, uu tien chi so nho va xoa muc
    ok = cam_write(2, 100U);
    ok &= check_search(100U, 0x56U, 0x00240024U);
    result("TC05 Trung khoa va uu tien chi so nho", ok, &passed);
    ok = cam_delete(2);
    ok &= check_state(2U, 0x00200000U);
    ok &= check_search(100U, 0xA6U, 0x00200020U);
    result("TC06 Xoa muc", ok, &passed);

    // TC07 - TC08: Kiem tra hai muc bien 0 va 15
    ok = cam_write(0, 0U);
    ok &= check_search(0U, 0x06U, 0x00210001U);
    result("TC07 Khoa 0, muc 0", ok, &passed);
    ok = cam_write(15, 0x12345678U);
    ok &= check_search(0x12345678U, 0x1E6U, 0x80218000U);
    result("TC08 Muc 15", ok, &passed);

    // TC09: Ghi de khoa
    ok = cam_write(5, 0xABCDEF01U);
    ok &= check_search(100U, 0x0AU, 0x80210000U);
    ok &= check_search(0xABCDEF01U, 0xA6U, 0x80210020U);
    result("TC09 Ghi de khoa", ok, &passed);

    // TC10: Thanh ghi chi doc va lenh khong hop le
    reg_write(STATUS, 0xFFFFFFFFU);
    reg_write(VECTOR, 0xFFFFFFFFU);
    reg_write(CTRL, 0x53U);
    ok = check_reg(CTRL, 0U);
    ok &= check_reg(KEY, 0xABCDEF01U);
    ok &= check_state(0xA6U, 0x80210020U);
    result("TC10 Thanh ghi chi doc va lenh khong hop le", ok, &passed);

    // TC11: Ca 16 muc cung khop
    ok = 1;
    for (i = 0; i < 16U; i++) ok &= cam_write(i, 0xA5A5A5A5U);
    ok &= check_search(0xA5A5A5A5U, 0x16U, 0xFFFFFFFFU);
    result("TC11 Ca 16 muc cung khop", ok, &passed);

    // TC12: Reset, xoa trang thai va giu KEY
    ok = cam_reset();
    ok &= check_state(0U, 0U);
    ok &= check_reg(KEY, 0xA5A5A5A5U);
    ok &= check_search(0xA5A5A5A5U, 0x0AU, 0U);
    result("TC12 Reset phan mem", ok, &passed);
    xil_printf("KET QUA: %d/12 ca kiem thu dat\r\n", passed);
}

// Nhap so tu UART (he 10 hoac he 16)
static int read_number(const char *prompt, unsigned base, u32 max, u32 *out)
{
    char buf[32];
    unsigned n = 0;
    int overflow = 0;
    const char *p;
    u32 v = 0, d;
    xil_printf("%s", prompt);
    for (;;) {
        unsigned char c = XUartLite_RecvByte(UART_BASE);
        if (c == '\r' || c == '\n') {
            if (!n && !overflow) continue;
            xil_printf("\r\n");
            break;
        }
        if (c == 8U || c == 127U) {
            if (n && !overflow) { --n; xil_printf("\b \b"); }
        } else if (c >= 32U && c <= 126U) {
            if (n + 1U >= sizeof(buf)) overflow = 1;
            else if (!overflow) { buf[n++] = (char)c; xil_printf("%c", c); }
        }
    }
    if (overflow) return 0;
    buf[n] = '\0';
    p = buf;
    if (base == 16U && p[0] == '0' && (p[1] == 'x' || p[1] == 'X')) p += 2;
    if (!*p) return 0;
    while (*p) {
        if (*p >= '0' && *p <= '9') d = (u32)(*p - '0');
        else if (*p >= 'a' && *p <= 'f') d = (u32)(*p - 'a' + 10);
        else if (*p >= 'A' && *p <= 'F') d = (u32)(*p - 'A' + 10);
        else return 0;
        if (d >= base || d > max || v > (max - d) / base) return 0;
        v = v * base + d;
        p++;
    }
    *out = v;
    return 1;
}

// Menu dieu khien qua UART
int main(void)
{
    u32 choice, index, key;

    init_platform();
    xil_printf("\r\nBO NHO CAM - 16 muc, khoa 32 bit\r\n");
    xil_printf("Dia chi CAM = 0x%08x\r\n", (u32)CAM_BASE);
    for (;;) {
        xil_printf("\r\nCAM IP\r\n");
        xil_printf("1. Ghi khoa\r\n2. Tim kiem khoa\r\n3. Xoa muc nho\r\n");
        xil_printf("4. Hien thi cac muc hop le\r\n5. Reset CAM\r\n");
        xil_printf("6. Chay 12 ca kiem thu (xoa du lieu CAM)\r\n");
        if (!read_number("Lua chon: ", 10U, 6U, &choice) || !choice) {
            xil_printf("Lua chon khong hop le\r\n");
            continue;
        }

        switch (choice) {
        case 1:
            if (!read_number("Chi so (0-15): ", 10U, 15U, &index) ||
                !read_number("Khoa (hex, vi du 00000064): ", 16U, 0xFFFFFFFFU, &key)) {
                xil_printf("Chi so hoac khoa khong hop le\r\n"); break;
            }
            if (cam_write(index, key)) {
                xil_printf("Ghi thanh cong: muc=%d khoa=%08x\r\n", index, key);
                show_valid();
            }
            break;
        case 2:
            if (!read_number("Khoa can tim (hex): ", 16U, 0xFFFFFFFFU, &key)) {
                xil_printf("Khoa khong hop le\r\n"); break;
            }
            if (cam_search(key)) show_search();
            break;
        case 3:
            if (!read_number("Chi so (0-15): ", 10U, 15U, &index)) {
                xil_printf("Chi so khong hop le\r\n"); break;
            }
            if (cam_delete(index)) { xil_printf("Xoa thanh cong\r\n"); show_valid(); }
            break;
        case 4: show_valid(); break;
        case 5: if (cam_reset()) xil_printf("Reset thanh cong\r\n"); break;
        case 6: run_tests(); break;
        default: break;
        }
    }
}
