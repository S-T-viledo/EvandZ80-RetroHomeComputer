#ifndef LIB80_PSG_H
#define LIB80_PSG_H 1
#define PSG_SQUARE 0
#define PSG_SAW 16
extern int psg_shape(int, int, int);
extern int psg_period(int, int);
extern int psg_noise(int, int);
extern int psg_silence(void);
#endif
