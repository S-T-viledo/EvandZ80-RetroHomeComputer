#include "/SRC/C80/LIB/CORE.H"
#include "/SRC/C80/LIB/REAL.H"

/* Binary32 decimal calculator. Optional sign and e/E exponent.
   Magnitudes <=32767, up to six fractional digits and exponent magnitude 6.
   Results displayed with up to four fractional places. q exits. */
struct Input { int ch; int failed; };

int next_char(struct Input *input) {
    int ch = c80_getchar();
    input->ch = ch;
    return ch;
}

double number(struct Input *input) {
    int negative = 0;
    double value = 0.0;
    while (input->ch == 32) { int ignored = next_char(input); }
    if (input->ch == 45) { negative = 1; int ignored = next_char(input); }
    else { if (input->ch == 43) { int ignored = next_char(input); } }
    int digits = 0;
    while (input->ch >= 48) {
        if (input->ch > 57) { break; }
        int digit = input->ch - 48;
        if (digits >= 12) { input->failed = 1; }
        if (input->failed == 0) { value = value * 10.0 + (double)digit; }
        if (value > 32767.0) { input->failed = 1; }
        digits = digits + 1;
        int ignored = next_char(input);
    }
    if (input->ch == 46) {
        int ignored = next_char(input);
        int places = 0;
        double scale = 1.0;
        while (input->ch >= 48) {
            if (input->ch > 57) { break; }
            int digit = input->ch - 48;
            scale = scale / 10.0;
            if (places >= 6) { input->failed = 1; }
            if (input->failed == 0) { value = value + (double)digit * scale; }
            places = places + 1;
            digits = digits + 1;
            ignored = next_char(input);
        }
    }
    if (digits == 0) { input->failed = 1; }
    int exponent_marker = 0;
    if (input->ch == 101) { exponent_marker = 1; }
    if (input->ch == 69) { exponent_marker = 1; }
    if (exponent_marker) {
        int ignored = next_char(input);
        int exponent_negative = 0;
        if (input->ch == 45) { exponent_negative = 1; ignored = next_char(input); }
        else { if (input->ch == 43) { ignored = next_char(input); } }
        int exponent = 0;
        int exponent_digits = 0;
        while (input->ch >= 48) {
            if (input->ch > 57) { break; }
            if (exponent_digits >= 2) { input->failed = 1; }
            if (input->failed == 0) { exponent = exponent * 10 + input->ch - 48; }
            if (exponent > 6) { input->failed = 1; }
            exponent_digits = exponent_digits + 1;
            ignored = next_char(input);
        }
        if (exponent_digits == 0) { input->failed = 1; }
        if (input->failed == 0) {
            while (exponent != 0) {
                if (exponent_negative) { value = value / 10.0; }
                else { value = value * 10.0; }
                exponent = exponent - 1;
            }
        }
    }
    if (value > 32767.0) { input->failed = 1; }
    if (negative != 0) { return -value; }
    return value;
}

int main(void) {
    struct Input input;
    while (1) {
        int ignored = c80_putchar(62);
        ignored = c80_putchar(32);
        input.failed = 0;
        ignored = next_char(&input);
        if (input.ch == 113) { return 0; }
        if (input.ch == 13) { continue; }
        if (input.ch == 10) { continue; }
        double left = number(&input);
        while (input.ch == 32) { ignored = next_char(&input); }
        int operation = input.ch;
        ignored = next_char(&input);
        double right = number(&input);
        while (input.ch == 32) { ignored = next_char(&input); }
        if (input.ch != 13) { if (input.ch != 10) { input.failed = 1; } }
        double result = 0.0;
        if (operation == 43) { result = left + right; }
        else {
            if (operation == 45) { result = left - right; }
            else {
                if (operation == 42) { result = left * right; }
                else {
                    if (operation == 47) {
                        if (right == 0.0) { input.failed = 1; }
                        else { result = left / right; }
                    }
                    else { input.failed = 1; }
                }
            }
        }
        char text[14];
        if (input.failed == 0) {
            int length = c80_ftoa(result, text);
            if (length == -1) { input.failed = 1; }
        }
        if (input.failed == 0) {
            ignored = c80_putchar(61);
            ignored = c80_putchar(32);
            ignored = c80_write(text);
            ignored = c80_newline();
        }
        else {
            ignored = c80_putchar(69);
            ignored = c80_putchar(82);
            ignored = c80_putchar(82);
            ignored = c80_newline();
            while (input.ch != 13) {
                if (input.ch == 10) { break; }
                ignored = next_char(&input);
            }
        }
    }
    return 0;
}
