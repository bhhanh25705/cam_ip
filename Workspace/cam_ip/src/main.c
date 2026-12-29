/* CAM_IP demo - Arty A7-35T, MicroBlaze, Vitis 2022.2
 * 16 entries, 32-bit keys, AXI4-Lite, 4 registers.
 * UART menu and 12 functional tests matching the AXI VIP test plan.
 */
#include "platform.h"
#include "xparameters.h"
#include "xil_types.h"
#include "xil_io.h"
#include "xil_printf.h"
#include "xuartlite_l.h"

#if defined(XPAR_CAM_IP_0_S_AXI_BASEADDR)
#define CAM_BASE XPAR_CAM_IP_0_S_AXI_BASEADDR
#elif defined(XPAR_CAM_IP_0_BASEADDR)
#define CAM_BASE XPAR_CAM_IP_0_BASEADDR
#else
/* Address verified in the cam_system Address Editor. */
#define CAM_BASE 0x44A00000U
#endif

#if defined(XPAR_AXI_UARTLITE_0_BASEADDR)
#define UART_BASE XPAR_AXI_UARTLITE_0_BASEADDR
#elif defined(XPAR_UARTLITE_0_BASEADDR)
#define UART_BASE XPAR_UARTLITE_0_BASEADDR
#else
#define UART_BASE 0x40600000U
#endif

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
#define ST_MISS  0x08U
#define ST_MULTI 0x10U
#define POLL_LIMIT 100000U

static u32 reg_read(u32 offset)
{
    return Xil_In32(CAM_BASE + offset);
}

static void reg_write(u32 offset, u32 value)
{
    Xil_Out32(CAM_BASE + offset, value);
}

static int wait_idle(void)
{
    u32 i;
    for (i = 0; i < POLL_LIMIT; ++i)
        if (!(reg_read(STATUS) & ST_BUSY)) return 1;
    xil_printf("ERROR: BUSY timeout\r\n");
    return 0;
}

static int wait_done(void)
{
    u32 i, s;
    for (i = 0; i < POLL_LIMIT; ++i) {
        s = reg_read(STATUS);
        if ((s & (ST_BUSY | ST_DONE)) == ST_DONE) return 1;
    }
    xil_printf("ERROR: DONE timeout\r\n");
    return 0;
}

static int cam_write(u32 index, u32 key)
{
    if (index > 15U || !wait_idle()) return 0;
    reg_write(KEY, key);
    reg_write(CTRL, (index << 4) | CMD_WRITE);
    return wait_done();
}

static int cam_search(u32 key)
{
    if (!wait_idle()) return 0;
    reg_write(KEY, key);
    reg_write(CTRL, CMD_SEARCH);
    return wait_done();
}

static int cam_delete(u32 index)
{
    if (index > 15U || !wait_idle()) return 0;
    reg_write(CTRL, (index << 4) | CMD_DELETE);
    return wait_done();
}

/* Software reset clears status/vector, retains KEY, and does not set DONE. */
static int cam_reset(void)
{
    u32 i;
    if (!wait_idle()) return 0;
    reg_write(CTRL, CMD_RESET);
    for (i = 0; i < POLL_LIMIT; ++i)
        if (reg_read(STATUS) == 0U && reg_read(VECTOR) == 0U) return 1;
    xil_printf("ERROR: RESET timeout\r\n");
    return 0;
}

static void show_valid(void)
{
    u32 v = reg_read(VECTOR) >> 16;
    u32 i;
    xil_printf("VALID VECTOR = 0x%04x\r\nValid indices:", v);
    if (!v) xil_printf(" none");
    for (i = 0; i < 16U; ++i)
        if (v & (1U << i)) xil_printf(" %d", i);
    xil_printf("\r\n");
}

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
        xil_printf("MATCH INDEX  = N/A\r\n");
    xil_printf("MATCH VECTOR = 0x%04x\r\n", v & 0xFFFFU);
    xil_printf("VALID VECTOR = 0x%04x\r\n", v >> 16);
}

static int check_reg(u32 offset, u32 expected)
{
    u32 actual = reg_read(offset);
    if (actual == expected) return 1;
    xil_printf("ERROR: offset=%x expected=%08x actual=%08x\r\n",
               offset, expected, actual);
    return 0;
}

static int check_search(u32 key, u32 status, u32 vector)
{
    int ok;
    if (!cam_search(key)) return 0;
    xil_printf("SEARCH: key=%08x status=%08x vector=%08x\r\n",
               key, reg_read(STATUS), reg_read(VECTOR));
    ok = check_reg(STATUS, status);
    ok &= check_reg(VECTOR, vector);
    return ok;
}

static void result(const char *name, int ok, int *passed)
{
    xil_printf("%s: %s\r\n", ok ? "PASS" : "FAIL", name);
    if (ok) ++*passed;
}

/* Tests intentionally overwrite CAM contents. Run only from menu option 6. */
static void run_tests(void)
{
    int ok, passed = 0;
    u32 i;
    xil_printf("\r\n=== CAM HARDWARE TESTS ===\r\n");

    ok = cam_reset();
    reg_write(KEY, 0x12345678U);
    ok &= check_reg(KEY, 0x12345678U);
    ok &= check_reg(CTRL, 0U);
    ok &= check_reg(STATUS, 0U);
    ok &= check_reg(VECTOR, 0U);
    result("TC01 RESET AND KEY READBACK", ok, &passed);

    ok = cam_write(5, 100U);
    ok &= check_reg(STATUS, 2U);
    ok &= check_reg(VECTOR, 0x00200000U);
    result("TC02 WRITE", ok, &passed);

    ok = check_search(100U, 0xA6U, 0x00200020U);
    ok &= check_reg(STATUS, 0xA6U); /* DONE remains set on later reads. */
    result("TC03 SINGLE HIT AND STICKY DONE", ok, &passed);

    ok = check_search(255U, 0x0AU, 0x00200000U);
    result("TC04 MISS", ok, &passed);

    ok = cam_write(2, 100U);
    ok &= check_search(100U, 0x56U, 0x00240024U);
    result("TC05 MULTI-HIT AND PRIORITY", ok, &passed);

    ok = cam_delete(2);
    ok &= check_reg(STATUS, 2U);
    ok &= check_reg(VECTOR, 0x00200000U);
    ok &= check_search(100U, 0xA6U, 0x00200020U);
    result("TC06 DELETE", ok, &passed);

    ok = cam_write(0, 0U);
    ok &= check_search(0U, 0x06U, 0x00210001U);
    result("TC07 ZERO KEY AND INDEX ZERO", ok, &passed);

    ok = cam_write(15, 0x12345678U);
    ok &= check_search(0x12345678U, 0x1E6U, 0x80218000U);
    result("TC08 INDEX 15", ok, &passed);

    ok = cam_write(5, 0xABCDEF01U);
    ok &= check_search(100U, 0x0AU, 0x80210000U);
    ok &= check_search(0xABCDEF01U, 0xA6U, 0x80210020U);
    result("TC09 OVERWRITE", ok, &passed);

    reg_write(STATUS, 0xFFFFFFFFU);
    reg_write(VECTOR, 0xFFFFFFFFU);
    reg_write(CTRL, 0x53U); /* Invalid WRITE + SEARCH. */
    ok = check_reg(CTRL, 0U);
    ok &= check_reg(KEY, 0xABCDEF01U);
    ok &= check_reg(STATUS, 0xA6U);
    ok &= check_reg(VECTOR, 0x80210020U);
    result("TC10 READ-ONLY AND INVALID COMMAND", ok, &passed);

    ok = 1;
    for (i = 0; i < 16U; ++i) ok &= cam_write(i, 0xA5A5A5A5U);
    ok &= check_search(0xA5A5A5A5U, 0x16U, 0xFFFFFFFFU);
    result("TC11 ALL 16 ENTRIES MATCH", ok, &passed);

    ok = cam_reset();
    ok &= check_reg(STATUS, 0U);
    ok &= check_reg(VECTOR, 0U);
    ok &= check_reg(KEY, 0xA5A5A5A5U);
    ok &= check_search(0xA5A5A5A5U, 0x0AU, 0U);
    result("TC12 SOFTWARE RESET", ok, &passed);

    xil_printf("========================================\r\n");
    xil_printf("RESULT: %d/12 HARDWARE TESTS PASSED\r\n", passed);
    xil_printf("========================================\r\n");
}

/* Read a nonempty line; accept CR, LF, or CRLF. Local echo should be off. */
static int read_line(char *buf, unsigned cap)
{
    unsigned n = 0;
    int overflow = 0;
    for (;;) {
        unsigned char c = XUartLite_RecvByte(UART_BASE);
        if (c == '\r' || c == '\n') {
            if (!n && !overflow) continue;
            buf[n] = '\0';
            xil_printf("\r\n");
            return !overflow;
        }
        if (c == 8U || c == 127U) {
            if (n && !overflow) { --n; xil_printf("\b \b"); }
        } else if (c >= 32U && c <= 126U) {
            if (n + 1U < cap && !overflow) {
                buf[n++] = (char)c;
                xil_printf("%c", c);
            } else overflow = 1;
        }
    }
}

static int read_number(const char *prompt, unsigned base, u32 max, u32 *out)
{
    char buf[32];
    const char *p;
    u32 v = 0, d;
    xil_printf("%s", prompt);
    if (!read_line(buf, sizeof(buf))) return 0;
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
        ++p;
    }
    *out = v;
    return 1;
}

int main(void)
{
    u32 choice, index, key;
    init_platform();
    xil_printf("\r\nCAM_IP - 16 entries, 32-bit key\r\n");
    xil_printf("CAM BASE = 0x%08x\r\n", (u32)CAM_BASE);
    for (;;) {
        xil_printf("\r\n====== CAM IP DEMO ======\r\n");
        xil_printf("1. Write entry\r\n2. Search key\r\n3. Delete entry\r\n");
        xil_printf("4. Show valid entries\r\n5. Reset CAM\r\n");
        xil_printf("6. Run 12 hardware tests (clears CAM)\r\n");
        if (!read_number("Select: ", 10U, 6U, &choice) || !choice) {
            xil_printf("Invalid selection\r\n");
            continue;
        }
        switch (choice) {
        case 1:
            if (!read_number("Index (0-15): ", 10U, 15U, &index) ||
                !read_number("Key (hex, e.g. 00000064): ", 16U, 0xFFFFFFFFU, &key)) {
                xil_printf("Invalid index or key\r\n"); break;
            }
            if (cam_write(index, key)) {
                xil_printf("WRITE OK: index=%d key=%08x\r\n", index, key);
                show_valid();
            }
            break;
        case 2:
            if (!read_number("Search key (hex): ", 16U, 0xFFFFFFFFU, &key)) {
                xil_printf("Invalid key\r\n"); break;
            }
            if (cam_search(key)) show_search();
            break;
        case 3:
            if (!read_number("Index (0-15): ", 10U, 15U, &index)) {
                xil_printf("Invalid index\r\n"); break;
            }
            if (cam_delete(index)) { xil_printf("DELETE OK\r\n"); show_valid(); }
            break;
        case 4: show_valid(); break;
        case 5: if (cam_reset()) xil_printf("RESET OK\r\n"); break;
        case 6: run_tests(); break;
        default: break;
        }
    }
}
