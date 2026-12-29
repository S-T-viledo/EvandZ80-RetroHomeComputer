#ifndef LIB80_MOUSE_H
#define LIB80_MOUSE_H
extern int mouse_active,mouse_dx,mouse_dy,mouse_down,mouse_press;
extern int mouse_open(void);
extern int mouse_poll(void);
extern void mouse_close(void);
#endif
