/* lib80 binary32 helpers (C80 dialect: explicit assignments, no ++). */

extern int putchar(int);
extern int print_int(int);

double fabs(double value)
{
    if (value < 0.0) {
        return 0.0 - value;
    }
    return value;
}

double fsqrt(double value)
{
    double guess;
    int i;
    if (value <= 0.0) {
        return 0.0;
    }
    guess = value;
    i = 0;
    while (i < 12) {
        guess = (guess + value / guess) / 2.0;
        i = i + 1;
    }
    return guess;
}

/* Print value with a fixed number of fractional digits (0..6). */
int print_float(double value, int decimals)
{
    int negative;
    int whole;
    int digit;
    int i;
    int result;
    double fraction;
    negative = 0;
    if (value < 0.0) {
        negative = 1;
        value = 0.0 - value;
    }
    if (decimals < 0) { decimals = 0; }
    if (decimals > 6) { decimals = 6; }
    whole = (int)value;
    if (negative) {
        result = putchar(45);
    }
    result = print_int(whole);
    result = putchar(46);
    fraction = value - (double)whole;
    i = 0;
    while (i < decimals) {
        fraction = fraction * 10.0;
        digit = (int)fraction;
        if (digit < 0) { digit = 0; }
        if (digit > 9) { digit = 9; }
        result = putchar(48 + digit);
        fraction = fraction - (double)digit;
        i = i + 1;
    }
    return 0;
}
