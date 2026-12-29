#ifndef LIB80_FLOAT_H
#define LIB80_FLOAT_H 1

/* lib80 binary32 helpers. C80 performs float arithmetic natively; this header
 * adds a few conveniences. Include it only in files that really use floats.
 * The C80 code generator automatically pulls in the FLOAT runtime object. */

extern double fabs(double);
extern double fsqrt(double);
extern int print_float(double, int);

#endif
