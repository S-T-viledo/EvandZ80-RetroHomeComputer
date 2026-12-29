#ifndef GPU_PSG_H
#define GPU_PSG_H
/* Shape 0 is legacy square, 1..15 pulse width in sixteenths, 16 saw. */
#define PSG_SQUARE 0
#define PSG_SAW 16
extern int psg_shape(int channel,int attenuation,int shape);
extern int psg_period(int channel,int period);
extern void psg_silence(void);
#endif
