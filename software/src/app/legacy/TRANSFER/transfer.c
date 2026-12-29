/* TRANSFER.ZE: raw SIO file service; host uses tools/z80ctl.py. */
#include "z8.h"
#include <string.h>

#define SOF0 0x55
#define SOF1 0xAA
#define CMD_PING  1
#define CMD_GET   2
#define CMD_PUT   3
#define CMD_DELETE 4
#define CMD_RESET 5
#define RESP_FINAL 0xFF
#define CHUNK 128
#define KEY_ESC 27

unsigned char io_buffer[CHUNK], path[64];
unsigned int crc_state, frame_size, received;
unsigned char path_error;
struct z8_read read_request;
struct z8_write write_request;

static void tx(unsigned char value) { z8_serial_putc(value); }
static unsigned char rx(void)
{
    unsigned int value;
    for (;;) { value = z8_serial_poll(); if (value) return value; }
}
static unsigned char should_exit(void)
{
    unsigned int value = z8_serial_poll();
    return value && (unsigned char)value == KEY_ESC;
}
static unsigned int crc16(unsigned int crc, unsigned char value)
{
    unsigned char bit;
    crc ^= (unsigned int)value << 8;
    for (bit = 0; bit < 8; ++bit)
        crc = (crc & 0x8000) ? (crc << 1) ^ 0x1021 : crc << 1;
    return crc;
}
static void crc_byte(unsigned char value) { crc_state = crc16(crc_state, value); }
static unsigned int rx_frame_byte(void) { unsigned char value = rx(); crc_byte(value); return value; }
static void tx_header(unsigned char command, unsigned char status, unsigned int size)
{
    unsigned int crc = 0xFFFF;
    tx(SOF0); tx(SOF1); tx(command); tx(status);
    tx(size); tx(size >> 8);
    crc = crc16(crc, command); crc = crc16(crc, status);
    crc = crc16(crc, size); crc = crc16(crc, size >> 8);
    crc_state = crc;
}
static void tx_data(const unsigned char *data, unsigned int size)
{
    unsigned int i;
    for (i = 0; i < size; ++i) { tx(data[i]); crc_state = crc16(crc_state, data[i]); }
}
static void tx_end(void) { tx(crc_state); tx(crc_state >> 8); }
static void response(unsigned char command, unsigned char status,
                     const unsigned char *data, unsigned int size)
{
    tx_header(command | 0x80, status, size); tx_data(data, size); tx_end();
}
static unsigned int rx_crc(void)
{
    unsigned int expected = rx(); expected |= (unsigned int)rx() << 8;
    return expected == crc_state ? 0 : 0x63;
}
static unsigned int path_from_frame(unsigned int size)
{
    unsigned int i, count;
    path_error = 0;
    if (!size) { path_error = 0x23; return 0; }
    count = rx_frame_byte(); --size;
    if (count == 0 || count >= 64 || count > size) { path_error = 0x23; return 0; }
    for (i = 0; i < count; ++i) path[i] = rx_frame_byte();
    path[count] = 0;
    return size - count;
}
static void handle_ping(unsigned char command, unsigned int size)
{
    unsigned int i;
    for (i = 0; i < size; ++i) rx_frame_byte();
    if (rx_crc()) { response(command, 0x63, 0, 0); return; }
    response(command, 0, (const unsigned char *)"Z80-TRANSFER 1", 14);
}
static void handle_get(unsigned char command, unsigned int size)
{
    unsigned int result, count, remaining;
    result = path_from_frame(size);
    if (path_error) { response(command, path_error, 0, 0); return; }
    remaining = result;
    while (remaining--) rx_frame_byte();
    if (result || rx_crc()) { response(command, result ? result : 0x63, 0, 0); return; }
    result = z8_fs_open((const char *)path);
    if (result) { response(command, result, 0, 0); return; }
    for (;;) {
        read_request.data = (char *)io_buffer; read_request.count = CHUNK;
        result = z8_fs_read(&read_request);
        if (result || !read_request.count) break;
        count = read_request.count;
        response(command, 0, io_buffer, count);
    }
    z8_fs_close();
    response(command, result ? result : RESP_FINAL, 0, 0);
}
static void handle_delete(unsigned char command, unsigned int size)
{
    unsigned int result = path_from_frame(size), remaining;
    if (path_error) { response(command, path_error, 0, 0); return; }
    remaining = result; while (remaining--) rx_frame_byte();
    if (result || rx_crc()) { response(command, result ? result : 0x63, 0, 0); return; }
    result = z8_fs_delete((const char *)path);
    response(command, result, 0, 0);
}
static void handle_put(unsigned char command, unsigned int size)
{
    unsigned int result, data_size, left, count, i;
    unsigned char failed = 0;
    result = path_from_frame(size);
    if (path_error) {
        while (size--) rx_frame_byte(); rx_crc(); response(command, path_error, 0, 0); return;
    }
    data_size = result;
    result = z8_fs_create_write((const char *)path);
    if (result) failed = result;
    left = data_size;
    while (left) {
        count = left > CHUNK ? CHUNK : left;
        for (i = 0; i < count; ++i) io_buffer[i] = rx_frame_byte();
        if (!failed) {
            write_request.data = (const char *)io_buffer; write_request.count = count;
            result = z8_fs_write(&write_request);
            if (result || write_request.count != count) failed = result ? result : 0x22;
        }
        left -= count;
    }
    result = rx_crc();
    if (result && !failed) failed = result;
    if (failed) z8_fs_abort_write();
    else failed = z8_fs_close_write();
    response(command, failed, 0, 0);
}
static void receive(void)
{
    unsigned char command, status;
    unsigned int size;
    if (should_exit()) { z8_exit(); return; }
    do { status = rx(); } while (status != SOF0);
    if (rx() != SOF1) return;
    command = rx(); size = rx(); size |= (unsigned int)rx() << 8;
    crc_state = 0xFFFF; crc_byte(command); crc_byte(size); crc_byte(size >> 8);
    if (command == CMD_PING) handle_ping(command, size);
    else if (command == CMD_GET) handle_get(command, size);
    else if (command == CMD_PUT) handle_put(command, size);
    else if (command == CMD_DELETE) handle_delete(command, size);
    else if (command == CMD_RESET) {
        while (size--) rx_frame_byte();
        if (!rx_crc()) { response(command, 0, 0, 0); z8_soft_reset(); }
    } else {
        while (size--) rx_frame_byte(); rx_crc(); response(command, 0x23, 0, 0);
    }
}
void main(void)
{
    const char *ready = "TRANSFER READY\r\n";
    unsigned char i;
    for (i = 0; ready[i]; ++i) tx(ready[i]);
    for (;;) receive();
}
