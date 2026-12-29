#ifndef LIB80_MOUSE_H
#define LIB80_MOUSE_H 1
extern int mouse_open(void);
extern int mouse_poll(void);
extern int mouse_close(void);
extern int mouse_get_active(void);
#define mouse_active mouse_get_active()
extern int mouse_get_dx(void);
#define mouse_dx mouse_get_dx()
extern int mouse_get_dy(void);
#define mouse_dy mouse_get_dy()
extern int mouse_get_down(void);
#define mouse_down mouse_get_down()
extern int mouse_get_press(void);
#define mouse_press mouse_get_press()
#endif
