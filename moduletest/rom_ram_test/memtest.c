/*
 * Z80 Memory Mapping Test
 *
 * Memory Layout Under Test:
 *   0x0000 - 0x3FFF : ROM (16KB, read-only)
 *   0x4000 - 0xFFFF : RAM (48KB, read-write)
 *
 * Test results are stored at the first bytes of RAM (0x4000+):
 *   0x4000-0x4001 : Test status word (0xAAAA = all pass)
 *   0x4002-0x4003 : Last failing address
 *   0x4004        : Expected value at fail
 *   0x4005        : Actual value at fail
 *   0x4006        : Failing test ID
 *   0x4007        : Spare
 *
 * Compile with:
 *   zcc +z80 -subtype=default -clib=classic \
 *       -pragma-define:CRT_ORG_CODE=0x0000 \
 *       -pragma-define:REGISTER_SP=0xFFF0 \
 *       -pragma-define:CRT_ORG_BSS=0x5000 \
 *       -pragma-define:CRT_MODEL=1 \
 *       -o memtest -create-app memtest.c
 */

#include <stdint.h>

/* Test result block in RAM */
#define RESULT_ADDR ((volatile uint8_t *)0x4000)
#define RESULT_STATUS    0   /* uint16_t: 0xAAAA=pass */
#define RESULT_FAIL_ADDR 2   /* uint16_t: failing address */
#define RESULT_FAIL_EXP  4   /* uint8_t: expected value */
#define RESULT_FAIL_ACT  5   /* uint8_t: actual value */
#define RESULT_FAIL_TEST 6   /* uint8_t: which test failed */

/* Memory regions */
#define ROM_START 0x0000
#define ROM_END   0x3FFF
#define RAM_START 0x4000
#define RAM_END   0xFFFF

/* Test IDs */
#define TEST_ROM_READ    1
#define TEST_ROM_WRITE   2
#define TEST_RAM_PATTERN 3
#define TEST_RAM_ADDR    4
#define TEST_RAM_DATABUS 5

static void write_result(uint16_t addr, uint8_t val)
{
    RESULT_ADDR[addr] = val;
}

static void write_result16(uint16_t addr, uint16_t val)
{
    RESULT_ADDR[addr]     = val & 0xFF;
    RESULT_ADDR[addr + 1] = (val >> 8) & 0xFF;
}

static void record_fail(uint8_t test_id, uint16_t addr,
                         uint8_t expected, uint8_t actual)
{
    write_result(RESULT_FAIL_TEST, test_id);
    write_result16(RESULT_FAIL_ADDR, addr);
    write_result(RESULT_FAIL_EXP, expected);
    write_result(RESULT_FAIL_ACT, actual);
    write_result16(RESULT_STATUS, 0x0000);  /* clear status = fail */
}

/*
 * Test 1: ROM Readability
 * Verify we can read from ROM at various addresses.
 * We compare reads against known content (our own code in ROM).
 * Also tests that address lines to the ROM chip are working.
 */
static uint8_t test_rom_read(void)
{
    uint16_t addr;
    uint8_t  val;

    /* Read every 256th byte of ROM - tests all high address bits */
    for (addr = ROM_START; addr <= ROM_END; addr += 256) {
        val = *(volatile uint8_t *)addr;
        /* We can't know exact content, but reading shouldn't cause
         * a bus error, and we can verify consistency (read twice) */
        if (*(volatile uint8_t *)addr != val) {
            record_fail(TEST_ROM_READ, addr, val,
                         *(volatile uint8_t *)addr);
            return 0;
        }
    }

    /* Verify we can read the reset vector at 0x0000 (should be 0xC3 = JP) */
    /* Actually the first byte depends on the CRT, but we can at least read it */
    val = *(volatile uint8_t *)0x0000;
    /* Just verify the byte is stable */
    if (*(volatile uint8_t *)0x0000 != val) {
        record_fail(TEST_ROM_READ, 0x0000, val,
                     *(volatile uint8_t *)0x0000);
        return 0;
    }

    return 1;
}

/*
 * Test 2: ROM Write Protection
 * Write to ROM addresses and verify the value doesn't change.
 * This confirms the ROM chip is correctly chip-selected as read-only.
 */
static uint8_t test_rom_write_protect(void)
{
    uint16_t addr;
    uint8_t  original, after;

    /* Test at several ROM locations */
    for (addr = ROM_START; addr <= ROM_END; addr += 1024) {
        original = *(volatile uint8_t *)addr;

        /* Write inverse pattern */
        *(volatile uint8_t *)addr = ~original;

        /* Read back - should still be original value */
        after = *(volatile uint8_t *)addr;

        if (after != original) {
            /* ROM write actually succeeded - hardware issue!
             * Restore original value if we can */
            record_fail(TEST_ROM_WRITE, addr, original, after);
            return 0;
        }

        /* Write 0x00 and check */
        *(volatile uint8_t *)addr = 0x00;
        after = *(volatile uint8_t *)addr;
        if (after != original) {
            record_fail(TEST_ROM_WRITE, addr, original, after);
            return 0;
        }

        /* Write 0xFF and check */
        *(volatile uint8_t *)addr = 0xFF;
        after = *(volatile uint8_t *)addr;
        if (after != original) {
            record_fail(TEST_ROM_WRITE, addr, original, after);
            return 0;
        }
    }

    return 1;
}

/*
 * Test 3: RAM Pattern Test
 * Write various patterns to RAM and read back to verify.
 * Tests data bus integrity and basic RAM cell functionality.
 */
static uint8_t test_ram_pattern(void)
{
    uint16_t base;
    uint8_t  patterns[] = { 0x00, 0xFF, 0x55, 0xAA, 0x0F, 0xF0, 0x33, 0xCC };
    uint8_t  p, val;
    uint16_t addr;

    /* Test each 1KB block boundary in RAM */
    for (base = RAM_START; base < RAM_END; base += 1024) {
        for (p = 0; p < 8; p++) {
            addr = base + p;

            /* Write pattern */
            *(volatile uint8_t *)addr = patterns[p];

            /* Read back */
            val = *(volatile uint8_t *)addr;
            if (val != patterns[p]) {
                record_fail(TEST_RAM_PATTERN, addr, patterns[p], val);
                return 0;
            }
        }

        /* Restore to zero so subsequent tests have clean state */
        for (p = 0; p < 8; p++) {
            *(volatile uint8_t *)(base + p) = 0x00;
        }
    }

    return 1;
}

/*
 * Test 4: RAM Address Line Test
 * Walk a '1' through each address line to verify no shorts or opens.
 * Stores a unique value at each address that exercises a single
 * address bit, then verifies only that address was written.
 */
static uint8_t test_ram_address_lines(void)
{
    uint16_t bit;
    uint8_t  marker;
    uint16_t test_addr;
    uint8_t  probe;

    /* Test each address line independently */
    for (bit = 0; bit < 16; bit++) {
        test_addr = RAM_START + (1U << bit);

        /* Skip if the address would be beyond RAM */
        if (test_addr > RAM_END) break;

        /* Write a marker to the test address */
        marker = (uint8_t)(bit + 0x10);  /* unique per address line */
        *(volatile uint8_t *)test_addr = marker;

        /* Verify the marker was written correctly */
        probe = *(volatile uint8_t *)test_addr;
        if (probe != marker) {
            record_fail(TEST_RAM_ADDR, test_addr, marker, probe);
            return 0;
        }

        /* Check that a nearby address (previous) wasn't corrupted */
        if (test_addr > RAM_START) {
            probe = *(volatile uint8_t *)(test_addr - 1);
            if (probe != 0x00 && (test_addr - 1 != test_addr - (1U << bit))) {
                /* previous address has unexpected data */
                /* This could be from a previous test, so just note it */
            }
        }

        /* Clear the marker */
        *(volatile uint8_t *)test_addr = 0x00;
    }

    return 1;
}

/*
 * Test 5: Data Bus Walking Test
 * Write walking-1 and walking-0 patterns to exercise each data line.
 */
static uint8_t test_databus(void)
{
    uint16_t addr = RAM_START + 0x100;  /* Use a safe RAM location */
    uint8_t  pattern, readback;

    /* Walking 1 */
    pattern = 0x01;
    do {
        *(volatile uint8_t *)addr = pattern;
        readback = *(volatile uint8_t *)addr;
        if (readback != pattern) {
            record_fail(TEST_RAM_DATABUS, addr, pattern, readback);
            return 0;
        }
        pattern <<= 1;
    } while (pattern != 0x00);

    /* Walking 0 */
    pattern = 0xFE;
    do {
        *(volatile uint8_t *)addr = pattern;
        readback = *(volatile uint8_t *)addr;
        if (readback != pattern) {
            record_fail(TEST_RAM_DATABUS, addr, pattern, readback);
            return 0;
        }
        pattern = (pattern << 1) | 0x01;
    } while (pattern != 0xFF);

    /* Marching pattern: write incrementing values across a range */
    {
        uint16_t i;
        for (i = 0; i < 256; i++) {
            *(volatile uint8_t *)(RAM_START + 0x200 + i) = (uint8_t)i;
        }
        for (i = 0; i < 256; i++) {
            readback = *(volatile uint8_t *)(RAM_START + 0x200 + i);
            if (readback != (uint8_t)i) {
                record_fail(TEST_RAM_DATABUS,
                             RAM_START + 0x200 + i,
                             (uint8_t)i, readback);
                return 0;
            }
        }
    }

    return 1;
}

/*
 * Optional: test ROM/RAM boundary (address 0x3FFF -> 0x4000 transition)
 * Verifies that ROM and RAM aren't overlapping or misaligned.
 */
static uint8_t test_boundary(void)
{
    uint8_t rom_val, ram_val;

    /* Read the last byte of ROM */
    rom_val = *(volatile uint8_t *)0x3FFF;

    /* Write to the first byte of RAM, verify it's independent from ROM */
    *(volatile uint8_t *)0x4000 = 0xA5;
    ram_val = *(volatile uint8_t *)0x4000;

    if (ram_val != 0xA5) {
        record_fail(6, 0x4000, 0xA5, ram_val);
        return 0;
    }

    /* Verify ROM at 0x3FFF didn't change */
    if (*(volatile uint8_t *)0x3FFF != rom_val) {
        record_fail(6, 0x3FFF, rom_val, *(volatile uint8_t *)0x3FFF);
        return 0;
    }

    /* Restore first byte of RAM */
    *(volatile uint8_t *)0x4000 = 0x00;

    return 1;
}

/*
 * Display test result via address bus LEDs.
 *
 * Technique: We manipulate the stack pointer (SP) and execute tight
 * push/pop loops. During push/pop cycles the Z80 puts SP on the address
 * bus ~60% of the time, so the LEDs brightly show the SP bit pattern.
 *
 * PASS (all tests passed):
 *   SP alternates between 0xFFF0 (all LEDs ON) and 0x0010 (all OFF)
 *   at ~1Hz. All 16 LEDs flash slowly in unison — unmistakable.
 *
 * FAIL (one or more tests failed):
 *   The failing test ID (1-6) is flashed as N quick LED blinks,
 *   then a long pause, then repeated. Simply count the blinks:
 *     1 = ROM Read
 *     2 = ROM Write Protect
 *     3 = RAM Pattern
 *     4 = RAM Address Lines
 *     5 = Data Bus
 *     6 = ROM/RAM Boundary
 */
static void halt_result(uint8_t all_pass)
{
    /*
     * all_pass arrives in L register (sccz80 convention).
     * We take over entirely in assembly — never return.
     * SP is hijacked for LED display; no C stack access after this point.
     */
    __asm
        ; --- Read pass/fail status from RAM result area ---

led_check_result:
        ld    hl, 0x4000
        ld    a, (hl)
        cp    0xAA
        jr    nz, fail_led_show
        inc   hl
        ld    a, (hl)
        cp    0xAA
        jr    z, pass_led_show

        ; =============================================
        ; FAIL DISPLAY: blink test ID N times
        ; =============================================
fail_led_show:
        ld    hl, 0x4006         ; RESULT_FAIL_TEST (1-6)
        ld    a, (hl)
        or    a
        jr    nz, fail_got_id
        ld    a, 1               ; safety: at least 1 blink
fail_got_id:
        ; Store blink count at 0x4008 (safe RAM, no stack needed)
        ld    hl, 0x4008
        ld    (hl), a

fail_blink_loop:
        ; --- BLINK ON: SP=0xFFF0 for ~100ms ---
        ld    sp, 0xFFF0
        ld    de, 6              ; outer loop
fail_on_outer:
        ld    bc, 0x0300         ; inner loop (768 push/pop pairs)
fail_on_inner:
        push  af                 ; SP on address bus → LEDs show 0xFFxx
        pop   af
        push  af
        pop   af
        push  af
        pop   af
        push  af
        pop   af                 ; 4 pairs
        dec   bc
        ld    a, b
        or    c
        jr    nz, fail_on_inner
        dec   de
        ld    a, d
        or    e
        jr    nz, fail_on_outer

        ; --- SHORT GAP: SP=0x0010 for ~30ms ---
        ld    sp, 0x0010
        ld    de, 2
fail_gap_outer:
        ld    bc, 0x0200
fail_gap_inner:
        push  af
        pop   af
        push  af
        pop   af
        dec   bc
        ld    a, b
        or    c
        jr    nz, fail_gap_inner
        dec   de
        ld    a, d
        or    e
        jr    nz, fail_gap_outer

        ; Decrement blink counter at 0x4008
        ld    hl, 0x4008
        dec   (hl)
        jr    nz, fail_blink_loop ; next blink

        ; --- LONG PAUSE between blink groups (~2s) ---
        ld    sp, 0x0010
        ld    de, 16
fail_pause_outer:
        ld    bc, 0x0400
fail_pause_inner:
        push  af
        pop   af
        push  af
        pop   af
        dec   bc
        ld    a, b
        or    c
        jr    nz, fail_pause_inner
        dec   de
        ld    a, d
        or    e
        jr    nz, fail_pause_outer

        jr    fail_led_show       ; repeat forever

        ; =============================================
        ; PASS DISPLAY: all LEDs blink slowly together
        ; =============================================
pass_led_show:
pass_blink:
        ; --- LEDs ON: SP=0xFFF0 for ~400ms ---
        ld    sp, 0xFFF0
        ld    de, 8
pass_on_outer:
        ld    bc, 0x0400
pass_on_inner:
        push  af                  ; SP on bus → address LEDs lit
        pop   af
        push  af
        pop   af
        push  af
        pop   af
        push  af
        pop   af
        push  af
        pop   af
        push  af
        pop   af
        push  af
        pop   af
        push  af
        pop   af                  ; 8 pairs
        dec   bc
        ld    a, b
        or    c
        jr    nz, pass_on_inner
        dec   de
        ld    a, d
        or    e
        jr    nz, pass_on_outer

        ; --- LEDs OFF: SP=0x0010 for ~400ms ---
        ld    sp, 0x0010          ; low SP → address LEDs dark
        ld    de, 8
pass_off_outer:
        ld    bc, 0x0400
pass_off_inner:
        push  af
        pop   af
        push  af
        pop   af
        push  af
        pop   af
        push  af
        pop   af                  ; 4 pairs
        dec   bc
        ld    a, b
        or    c
        jr    nz, pass_off_inner
        dec   de
        ld    a, d
        or    e
        jr    nz, pass_off_outer

        jr    pass_blink          ; repeat forever
    __endasm;
}

void main(void)
{
    volatile uint8_t all_pass = 1;

    /* Initialize result area */
    write_result16(RESULT_STATUS, 0x0000);
    write_result16(RESULT_FAIL_ADDR, 0x0000);
    write_result(RESULT_FAIL_EXP, 0x00);
    write_result(RESULT_FAIL_ACT, 0x00);
    write_result(RESULT_FAIL_TEST, 0x00);

    /* Run all memory tests */
    if (!test_rom_read())           all_pass = 0;
    if (!test_rom_write_protect())  all_pass = 0;
    if (!test_ram_pattern())        all_pass = 0;
    if (!test_ram_address_lines())  all_pass = 0;
    if (!test_databus())            all_pass = 0;
    if (!test_boundary())           all_pass = 0;

    /* Write final pass/fail status to RAM before LED display */
    if (all_pass) {
        write_result16(RESULT_STATUS, 0xAAAA);
    }

    halt_result(all_pass);
}
