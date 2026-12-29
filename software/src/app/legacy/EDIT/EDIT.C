/* EDIT stage 2: VGA editor, read-only filesystem, atomic RAM file opening. */
#include "z8.h"
#include <string.h>

#define CAPACITY 32768U
#define WIDTH 78
#define HEIGHT 26
#define ERR_FS_EXISTS 0x29
#define ERR_FS_IO 0x22
#define ERR_FS_NOT_FOUND 0x20
#define ERR_FS_NAME_INVALID 0x23

char document[CAPACITY];
unsigned int gap_lo, gap_hi;
unsigned int top_line, left_col, cursor_line, cursor_col, preferred_col;
unsigned char modified, confirming, full;
char line_buffer[80];
unsigned char gpu_state[4];
unsigned char keys[128], key_read, key_write, pump_count;
char screen[2400];               /* Normal glyphs; caret never changes this. */
unsigned int row_starts[HEIGHT], row_ends[HEIGHT], view_pos, caret_pos;
unsigned char redraw_all, dirty_row, layout_from, caret_visible, active_style;
unsigned char title_modified, title_visible;
char read_buffer[128];
unsigned int stage_offset, old_length, saved_gap;
unsigned char open_snapshot;
char recovery_path[64];
char open_path[64], document_path[64], temp_path[64], backup_path[64];
char write_buffer[128], app_args[64];
unsigned char path_mode, dialog_mode, path_pos, path_length, caret_base, fs_error;
unsigned char previous_cr, bom_state;
unsigned int staged_count, staged_col;
const char *message;

static const struct z8_style paper = {255, 1, 0};
static const struct z8_style chrome = {0, 182, 0};
static const struct z8_style caret = {1, 255, 0};
static const struct z8_style path_caret = {182, 0, 0};

static void pump(void)
{
    unsigned int key;
    unsigned char next;
    next = (key_write + 1) & 127;
    if (next == key_read) return;
    key = z8_pollkey();
    if (key) { keys[key_write] = key; key_write = next; }
}
static void service_input(void)
{
    /* The kernel decodes raw PS/2 bits only while input is serviced.
     * Drain often even during a long-line scan, without changing the text. */
    if (++pump_count == 32) { pump_count = 0; pump(); }
}
static unsigned int getkey(void)
{
    unsigned char key;
    if (key_read == key_write) return z8_getkey();
    key = keys[key_read]; key_read = (key_read + 1) & 127;
    return key;
}
static unsigned int length(void) { return CAPACITY - (gap_hi - gap_lo); }
static char at(unsigned int pos)
{
    service_input();
    return document[pos < gap_lo ? pos : pos + gap_hi - gap_lo];
}
static void move_to(unsigned int pos)
{
    char ch;
    while (gap_lo > pos) {
        ch = document[--gap_lo];
        document[--gap_hi] = ch;
        if (ch == '\n') {
            --cursor_line;
            cursor_col = 0;
            while (gap_lo > cursor_col && document[gap_lo - cursor_col - 1] != '\n') {
                ++cursor_col; service_input();
            }
        } else --cursor_col;
        service_input();
    }
    while (gap_lo < pos) {
        ch = document[gap_hi++]; document[gap_lo++] = ch;
        if (ch == '\n') { ++cursor_line; cursor_col = 0; }
        else ++cursor_col;
        service_input();
    }
}
static unsigned int start_of(unsigned int pos)
{
    while (pos && at(pos - 1) != '\n') --pos;
    return pos;
}
static unsigned int end_of(unsigned int pos)
{
    unsigned int n;
    n = length();
    while (pos < n && at(pos) != '\n') ++pos;
    return pos;
}
static void mark_edit(unsigned int line, unsigned char multiline, int delta)
{
    unsigned char y, i;
    modified = 1;
    if (line < top_line || line >= top_line + HEIGHT) { redraw_all = 1; return; }
    y = line - top_line;
    if (multiline) {
        if (y < layout_from) layout_from = y;
        return;
    }
    if (y < dirty_row) dirty_row = y;
    row_ends[y] += delta;
    for (i = y + 1; i < HEIGHT; ++i) {
        if (row_starts[i] != 0xFFFF) {
            row_starts[i] += delta; row_ends[i] += delta;
        }
    }
}
static void vertical(unsigned char down)
{
    unsigned int pos, end;
    pos = start_of(gap_lo);
    if (down) {
        pos = end_of(pos);
        if (pos == length()) return;
        ++pos;
    } else {
        if (!pos) return;
        pos = start_of(pos - 1);
    }
    end = end_of(pos);
    if (end - pos > preferred_col) end = pos + preferred_col;
    move_to(end);
}
static void insert(char ch)
{
    if (gap_lo == gap_hi) { full = 1; return; }
    mark_edit(cursor_line, ch == '\n', 1);
    document[gap_lo++] = ch;
    if (ch == '\n') { ++cursor_line; cursor_col = 0; }
    else ++cursor_col;
}
static void fill(char ch)
{
    memset(line_buffer, ch, 80);
}
static void label(unsigned char col, const char *text)
{
    while (*text && col < 80) line_buffer[col++] = *text++;
}
static void number(unsigned char col, unsigned int value)
{
    unsigned char i;
    unsigned int place;
    static const unsigned int places[5] = {10000, 1000, 100, 10, 1};
    for (i = 0; i < 5; ++i) {
        place = places[i]; line_buffer[col + i] = '0';
        while (value >= place) { value -= place; ++line_buffer[col + i]; }
    }
}
static void checked(unsigned int result)
{
    if (result) z8_exit();
}
static void style(unsigned char id)
{
    if (active_style == id) return;
    checked(z8_gpu_style(id == 0 ? &paper : id == 1 ? &chrome : id == 2 ? &caret : &path_caret));
    active_style = id;
}
static void row(unsigned char y, unsigned char id)
{
    unsigned char first, end;
    unsigned int changes;
    struct z8_row pair;
    char *saved;
    saved = screen + (unsigned int)y * 80;
    pair.saved = saved; pair.data = line_buffer;
    changes = z8_diff80(&pair);
    first = changes & 255; end = changes >> 8;
    if (first < end) {
        style(id);
        checked(z8_write_at(first, y, line_buffer + first, end - first));
        memcpy(saved + first, line_buffer + first, end - first);
    }
    pump();
}
static void hide_caret(void)
{
    if (!caret_visible) return;
    style(caret_base);
    checked(z8_write_at(caret_pos % 80, caret_pos / 80, screen + caret_pos, 1));
    caret_visible = 0;
}
static void rebuild(unsigned char from)
{
    unsigned char y;
    unsigned int pos, n, end;
    n = length(); pos = from ? row_starts[from] : view_pos;
    for (y = from; y < HEIGHT; ++y) {
        row_starts[y] = pos;
        if (pos == 0xFFFF) row_ends[y] = pos;
        else {
            end = end_of(pos); row_ends[y] = end;
            pos = end < n ? end + 1 : 0xFFFF;
        }
    }
}
static void text_row(unsigned char y)
{
    unsigned int pos, end;
    unsigned char col;
    fill(' '); line_buffer[0] = line_buffer[79] = 179;
    pos = row_starts[y]; end = row_ends[y];
    if (pos != 0xFFFF && end - pos > left_col) {
        pos += left_col;
        for (col = 1; col <= WIDTH && pos < end; ++col) line_buffer[col] = at(pos++);
    }
    row(y + 2, 0);
}
static void draw(void)
{
    unsigned int pos, new_top;
    unsigned char y;
    hide_caret();
    if (cursor_line < top_line) {
        top_line = cursor_line; view_pos = gap_lo - cursor_col; redraw_all = 1;
    }
    if (cursor_line >= top_line + HEIGHT) {
        new_top = cursor_line - HEIGHT + 1;
        pos = gap_lo - cursor_col;
        for (y = 1; y < HEIGHT; ++y) pos = start_of(pos - 1);
        top_line = new_top; view_pos = pos; redraw_all = 1;
    }
    if (cursor_col < left_col) { left_col = cursor_col; redraw_all = 1; }
    if (cursor_col >= left_col + WIDTH) {
        left_col = cursor_col - WIDTH + 1; redraw_all = 1;
    }

    if (!title_visible || title_modified != modified) {
        fill(' ');
        label(2, "EDIT 0.5");
        label(13, document_path[0] ? document_path : "Untitled");
        memset(line_buffer + 60, ' ', 20);
        if (modified) label(61, "*");
        label(64, "32KB / FAT16");
        row(0, 1); title_visible = 1; title_modified = modified;
    }
    if (redraw_all) {
        fill(196); line_buffer[0] = 218; line_buffer[79] = 191; row(1, 1);
        fill(196); line_buffer[0] = 192; line_buffer[79] = 217; row(28, 1);
    }
    fill(' ');
    if (message) {
        label(1, message);
        if (fs_error) {
            static const char hex[] = "0123456789ABCDEF";
            label(70, "Err:"); line_buffer[74] = hex[fs_error >> 4];
            line_buffer[75] = hex[fs_error & 15];
        }
    }
    else if (confirming) label(1, confirming == 1 ?
        "Discard this RAM document?  Y: exit   N/Esc: keep editing" :
        "Replace modified document?  Y: replace   N/Esc: cancel");
    else if (path_mode) {
        label(1, dialog_mode == 1 ? "Open:" : "Save As:");
        label(7, open_path); label(72, "Enter");
    }
    else if (full) label(1, "Buffer full (32768 bytes). Delete text to make space.");
    else {
        label(1, "Ln:"); number(4, cursor_line + 1);
        label(11, "Col:"); number(15, cursor_col + 1);
        pump();
        label(22, "Bytes:"); number(28, length());
        label(35, "/32768 F3:Open F4:New Esc:Exit");
    }
    row(29, 1);

    if (redraw_all) { rebuild(0); layout_from = 0; }
    else if (layout_from < HEIGHT) rebuild(layout_from);
    if (layout_from < HEIGHT) {
        for (y = layout_from; y < HEIGHT; ++y) text_row(y);
    } else if (dirty_row < HEIGHT) text_row(dirty_row);
    redraw_all = 0; layout_from = dirty_row = HEIGHT;
    if (path_mode && !message && !confirming) {
        caret_pos = 29 * 80 + 7 + path_pos; caret_base = 1;
        style(3);
    } else {
        caret_pos = (cursor_line - top_line + 2) * 80 + 1 + cursor_col - left_col;
        caret_base = 0; style(2);
    }
    /* Invert colors while writing the exact cached glyph; never a blank
     * placeholder. The cache remains in normal style for caret removal. */
    checked(z8_write_at(caret_pos % 80, caret_pos / 80, screen + caret_pos, 1));
    caret_visible = 1;
}
static void erase(unsigned char before)
{
    char ch;
    if (before) {
        if (!gap_lo) return;
        move_to(gap_lo - 1);
    } else if (gap_hi == CAPACITY) return;
    ch = document[gap_hi];
    mark_edit(cursor_line, ch == '\n', -1);
    ++gap_hi;
}
static void reset_document(unsigned int count)
{
    gap_lo = 0; gap_hi = CAPACITY - count;
    cursor_line = cursor_col = preferred_col = 0;
    top_line = left_col = view_pos = 0;
    dirty_row = layout_from = HEIGHT; redraw_all = 1;
    modified = full = confirming = path_mode = title_visible = 0;
}
static unsigned int write_new(const char *path);
static unsigned char snapshot(void)
{
    unsigned char slot; unsigned int result;
    /* Snapshot the old logical text before its RAM is reused. The read and
     * write handles are distinct; write_new uses a separate chunk buffer. */
    for (slot = 0; slot < 100; ++slot) {
        strcpy(recovery_path, "~OPEN00.TMP");
        recovery_path[5] = '0' + slot / 10; recovery_path[6] = '0' + slot % 10;
        result = write_new(recovery_path);
        if (result == ERR_FS_EXISTS) continue;
        if (result) { fs_error = result; return 3; }
        open_snapshot = 1;
        memmove(document, document + stage_offset, staged_count);
        stage_offset = 0;
        return 0;
    }
    fs_error = ERR_FS_EXISTS; return 3;
}
static unsigned char emit(char ch)
{
    if (staged_count == CAPACITY) return 1;
    if (!open_snapshot && staged_count == CAPACITY - stage_offset)
        if (snapshot()) return 3;
    document[stage_offset + staged_count++] = ch;
    if (ch == '\n') staged_col = 0;
    else ++staged_col;
    return 0;
}
static unsigned char decode(unsigned char ch)
{
    unsigned char spaces;
    /* A UTF-8 BOM is permitted, but document content remains ASCII. */
    if (bom_state < 3) {
        if (bom_state == 0 && ch != 0xEF) bom_state = 3;
        else {
            if (ch != (bom_state == 0 ? 0xEF : bom_state == 1 ? 0xBB : 0xBF)) return 2;
            ++bom_state; return 0;
        }
    }
    if (ch == 10 && previous_cr) { previous_cr = 0; return 0; }
    previous_cr = ch == 13;
    if (ch == 13 || ch == 10) return emit('\n');
    if (ch == 9) {
        spaces = 4 - staged_col % 4;
        while (spaces--) if (emit(' ')) return 1;
        return 0;
    }
    if (ch < 32 || ch > 126) return 2;
    return emit(ch);
}
static void open_file(void)
{
    struct z8_read read;
    unsigned int result, close_result, i, count;
    unsigned char problem;
    hide_caret(); fill(' '); label(1, "Opening file..."); row(29, 1);
    fs_error = 0; message = 0; confirming = 0;
    result = z8_fs_open(open_path);
    if (result) { fs_error = result; message = "Cannot open file. Enter: retry  Esc: cancel"; return; }
    saved_gap = gap_lo; old_length = length(); open_snapshot = 0;
    memmove(document + gap_lo, document + gap_hi, CAPACITY - gap_hi);
    gap_lo = old_length; gap_hi = CAPACITY;
    stage_offset = old_length;
    staged_count = staged_col = 0; previous_cr = bom_state = problem = 0;
    read.data = read_buffer;
    for (;;) {
        read.count = sizeof(read_buffer);
        result = z8_fs_read(&read);
        pump();
        if (result || !read.count) break;
        for (i = 0; i < read.count; ++i) {
            problem = decode(read_buffer[i]); service_input();
            if (problem) break;
        }
        if (problem) break;
    }
    close_result = z8_fs_close();
    if (!result) result = close_result;
    if (result) { fs_error = result; message = "Read failed. Original document kept. Enter: retry"; }
    else if (problem == 1) message = "Text exceeds 32768 bytes. Original document kept.";
    else if (problem == 2 || bom_state == 1 || bom_state == 2)
        message = "Not ASCII text. Original document kept. Esc: cancel";
    else if (problem == 3) message = "Cannot create recovery snapshot. Original document kept.";
    else {
        memmove(document + CAPACITY - staged_count, document + stage_offset, staged_count);
        if (open_snapshot) z8_fs_delete(recovery_path);
        strcpy(document_path, open_path);
        reset_document(staged_count);
        return;
    }
    if (open_snapshot) {
        unsigned int restore = z8_fs_open(recovery_path); count = 0;
        while (!restore && count < old_length) {
            read.data = document + count; read.count = old_length - count > 128 ? 128 : old_length - count;
            restore = z8_fs_read(&read); if (!restore && !read.count) restore = ERR_FS_IO;
            count += read.count;
        }
        close_result = z8_fs_close(); if (!restore) restore = close_result;
        if (restore) {
            const char *text = "EDIT: recovery read failed. Original text saved in ";
            while (*text) z8_console_putc(*text++);
            text = recovery_path; while (*text) z8_console_putc(*text++);
            z8_console_putc(13); z8_console_putc(10); z8_exit_keep_console();
        }
        z8_fs_delete(recovery_path);
    }
    gap_lo = saved_gap; gap_hi = CAPACITY - old_length + saved_gap;
    memmove(document + gap_hi, document + saved_gap, old_length - saved_gap);
}
static unsigned int write_new(const char *path)
{
    struct z8_write write;
    unsigned int pos, total, want, result, i;
    result = z8_fs_create_write(path);
    if (result) return result;
    total = length(); pos = 0;
    while (pos < total) {
        want = total - pos;
        if (want > sizeof(write_buffer)) want = sizeof(write_buffer);
        for (i = 0; i < want; ++i) write_buffer[i] = at(pos + i);
        write.data = write_buffer; write.count = want;
        result = z8_fs_write(&write);
        if (result || write.count != want) {
            z8_fs_abort_write();
            return result ? result : ERR_FS_IO;
        }
        pos += want; pump();
    }
    result = z8_fs_close_write();
    if (result) z8_fs_abort_write();
    return result;
}
static unsigned char side_path(const char *source, char *output,
                               unsigned char slot, unsigned char backup)
{
    unsigned char i, prefix, n;
    n = strlen(source); prefix = 0;
    for (i = 0; i < n; ++i)
        if (source[i] == '/' || source[i] == '\\') prefix = i + 1;
    if (prefix + 11 >= 64) return 1;
    for (i = 0; i < prefix; ++i) output[i] = source[i];
    output[prefix + 0] = '~'; output[prefix + 1] = 'E';
    output[prefix + 2] = 'D'; output[prefix + 3] = 'I';
    output[prefix + 4] = 'T'; output[prefix + 5] = '0' + slot / 10;
    output[prefix + 6] = '0' + slot % 10; output[prefix + 7] = '.';
    output[prefix + 8] = backup ? 'B' : 'T';
    output[prefix + 9] = backup ? 'A' : 'M';
    output[prefix + 10] = backup ? 'K' : 'P'; output[prefix + 11] = 0;
    return 0;
}
static unsigned int replace_existing(const char *target)
{
    unsigned char slot;
    unsigned int result;
    for (slot = 0; slot < 100; ++slot) {
        if (side_path(target, temp_path, slot, 0) ||
            side_path(target, backup_path, slot, 1)) return ERR_FS_NAME_INVALID;
        result = write_new(temp_path);
        if (result == ERR_FS_EXISTS) continue;
        if (result) return result;
        {
            struct z8_rename rename;
            rename.old_path = target; rename.new_path = backup_path;
            result = z8_fs_rename(&rename);
        }
        if (result == ERR_FS_EXISTS) {
            z8_fs_delete(temp_path); continue;
        }
        if (result) { z8_fs_delete(temp_path); return result; }
        {
            struct z8_rename rename;
            rename.old_path = temp_path; rename.new_path = target;
            result = z8_fs_rename(&rename);
        }
        if (result) {
            {
                struct z8_rename rename;
                rename.old_path = backup_path; rename.new_path = target;
                z8_fs_rename(&rename);
            }
            z8_fs_delete(temp_path); return result;
        }
        result = z8_fs_delete(backup_path);
        if (result) return result;
        return 0;
    }
    return ERR_FS_EXISTS;
}
static unsigned int save_to(const char *target)
{
    unsigned int result;
    result = write_new(target);
    if (result == ERR_FS_EXISTS) result = replace_existing(target);
    return result;
}
static void save_file(const char *target, unsigned char save_as)
{
    unsigned int result;
    hide_caret(); fill(' '); label(1, "Saving..."); row(29, 1);
    result = save_to(target);
    if (result) {
        fs_error = result;
        message = "Save failed. Original document kept. Enter: retry  Esc: cancel";
        return;
    }
    strcpy(document_path, target); modified = 0; full = 0;
    if (save_as) path_mode = 0;
    message = "Saved.";
}
static void command_line_open(void)
{
    struct z8_copy copy;
    unsigned char i;
    copy.data = app_args; copy.count = sizeof(app_args);
    if (z8_app_get_args(&copy)) return;
    i = 0; while (app_args[i] == ' ') ++i;
    if (!app_args[i]) return;
    path_length = 0;
    while (app_args[i] && app_args[i] != ' ' && path_length < 63)
        open_path[path_length++] = app_args[i++];
    open_path[path_length] = 0; path_pos = path_length;
    open_file();
}
static void path_key(unsigned int key)
{
    unsigned char i;
    if (key == Z8_ESC) { path_mode = 0; return; }
    if (key == 13) {
        if (!path_length) { message = "Enter a path (relative to RUN directory; / starts at root)."; return; }
        if (modified) confirming = dialog_mode == 1 ? 2 : 4;
        else if (dialog_mode == 1) open_file();
        else save_file(open_path, 1);
        return;
    }
    if (key == Z8_HOME) path_pos = 0;
    else if (key == Z8_END) path_pos = path_length;
    else if (key == Z8_LEFT) { if (path_pos) --path_pos; }
    else if (key == Z8_RIGHT) { if (path_pos < path_length) ++path_pos; }
    else if (key == 8 || key == Z8_DELETE) {
        if (key == 8) { if (!path_pos) return; --path_pos; }
        else if (path_pos == path_length) return;
        for (i = path_pos; i < path_length; ++i) open_path[i] = open_path[i + 1];
        --path_length;
    } else if (key >= 32 && key <= 126) {
        if (path_length == 63) { message = "Path is limited to 63 characters."; return; }
        for (i = path_length + 1; i > path_pos; --i) open_path[i] = open_path[i - 1];
        open_path[path_pos++] = key; ++path_length;
    }
}
static void handle(unsigned int key)
{
    unsigned char i, action;
    message = 0; fs_error = 0;
    full = 0;
    if (confirming) {
        if (key == 'y' || key == 'Y') {
            action = confirming; confirming = 0;
            if (action == 1) z8_exit();
            else if (action == 2) open_file();
            else if (action == 4) save_file(open_path, 1);
            else { document_path[0] = 0; reset_document(0); }
        }
        if (key == 'n' || key == 'N' || key == Z8_ESC) confirming = 0;
        return;
    }
    if (path_mode) { path_key(key); return; }
    if (key == Z8_F3) {
        strcpy(open_path, document_path);
        path_pos = path_length = strlen(open_path); path_mode = 1;
        dialog_mode = 1;
        return;
    }
    if (key == Z8_SAVE || key == Z8_SAVE_AS) {
        if (key == Z8_SAVE && document_path[0] && !modified) {
            message = "Document is unchanged."; return;
        }
        if (key == Z8_SAVE && document_path[0]) { save_file(document_path, 0); return; }
        strcpy(open_path, key == Z8_SAVE_AS ? document_path : "");
        path_pos = path_length = strlen(open_path); path_mode = 1; dialog_mode = 2;
        return;
    }
    if (key == Z8_F4) {
        if (modified) confirming = 3;
        else { document_path[0] = 0; reset_document(0); }
        return;
    }
    if (key == Z8_ESC) {
        if (modified) confirming = 1;
        else {
            z8_exit();
        }
        return;
    }
    if (key == Z8_UP || key == Z8_DOWN) { vertical(key == Z8_DOWN); return; }
    if (key == Z8_PGUP || key == Z8_PGDN) {
        for (i = 0; i < HEIGHT; ++i) vertical(key == Z8_PGDN);
        return;
    }
    if (key == Z8_LEFT) { if (gap_lo) move_to(gap_lo - 1); }
    else if (key == Z8_RIGHT) { if (gap_lo < length()) move_to(gap_lo + 1); }
    else if (key == Z8_HOME) move_to(start_of(gap_lo));
    else if (key == Z8_END) move_to(end_of(gap_lo));
    else if (key == 8) erase(1);
    else if (key == Z8_DELETE) erase(0);
    else if (key == 13) insert('\n');
    else if (key == 9) {
        i = 4 - cursor_col % 4;
        if (gap_hi - gap_lo < i) full = 1;
        else while (i--) insert(' ');
    }
    else if (key >= 32 && key <= 126) insert(key);
    preferred_col = cursor_col;
}
void main(void)
{
    unsigned int key;
    gap_hi = CAPACITY;
    active_style = 255; dirty_row = layout_from = HEIGHT; redraw_all = 1;
    if (z8_gpu_state(gpu_state)) z8_exit();
    style(0);
    checked(z8_gpu_clear());
    draw();
    command_line_open();
    draw();
    for (;;) {
        key = getkey();
        handle(key);
        draw();
    }
}
