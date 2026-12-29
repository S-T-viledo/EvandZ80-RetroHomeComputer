#ifndef C80_REAL
#define C80_REAL 1
/* C80 binary32 fixed decimal display, four places rounded for presentation.
   Buffer needs 14 bytes. Returns length, or -1 for nonfinite/out-of-range.
   Supported magnitude <=32767; trailing fractional zeroes are removed. */
int c80_ftoa(double value, char *destination) {
    char *representation = (char*)&value;
    if (representation[2] >= 128) {
        if (representation[3] == 127) { return -1; }
        if (representation[3] == 255) { return -1; }
    }
    int negative = 0;
    if (value < 0.0) { negative = 1; value = -value; }
    if (value > 32767.0) { return -1; }
    if (value < 0.00005) { negative = 0; }
    value = value + 0.00005;
    int whole = (int)value;
    int fraction = (int)((value - (double)whole) * 10000.0);
    int position = 0;
    if (negative) { destination[0] = 45; position = 1; }
    int length = itoa(whole, destination + position);
    position = position + length;
    if (fraction != 0) {
        destination[position] = 46;
        position = position + 1;
        unsigned int place = 1000;
        while (place != 0) {
            int digit = 0;
            while (fraction >= place) { fraction = fraction - place; digit = digit + 1; }
            destination[position] = digit + 48;
            position = position + 1;
            if (place == 1000) { place = 100; }
            else {
                if (place == 100) { place = 10; }
                else {
                    if (place == 10) { place = 1; }
                    else { place = 0; }
                }
            }
        }
        while (destination[position - 1] == 48) { position = position - 1; }
    }
    destination[position] = 0;
    return position;
}
#endif
