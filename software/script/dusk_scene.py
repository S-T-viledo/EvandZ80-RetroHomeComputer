"""Compile Dusk's sunset into RGB332 rectangles on a four-pixel grid."""
def scenery():
    rects = []

    def box(x, y, w, h, color):
        assert x % 4 == w % 4 == 0 and 0 <= x < x+w <= 640 and 0 <= y < y+h <= 448
        rects.append((4, x, y, w, h, color, 0, 0))

    # Distant headlands. Each ridge has a different silhouette.
    def ridge(points, level, color, step):
        for (left, a), (right, b) in zip(points, points[1:]):
            for x in range(left, right, step):
                y = a + (x-left)*(b-a)//(right-left)
                box(x, y, min(step, right-x), level-y, color)

    ridge([(0,166),(80,134),(152,191),(204,168),(260,210),(292,197),
           (376,240),(448,245),(508,224),(536,228),(600,175),(640,208)],248,111,8)
    ridge([(0,187),(60,168),(136,209),(172,194),(284,241),(320,232),
           (376,247),(500,247),(560,217),(596,225),(640,197)],248,75,8)
    # Lake and broken reflections.
    for i, color in enumerate([79,47,43,39,7,6,6,6]):
        box(0,248+i*20,640,20,color)
    for i in range(17):
        box(384+4*((i*13)%9)+i//3*4,249+i*6,96-4*i,3,[254,250,246,238,203][i//4])
    for i in range(34):
        box(4*((i*37)%144),253+(i*17)%96,12+4*(i%6),2,111 if i%3 else 79)
    ridge([(0,260),(120,270),(172,254),(248,264),(300,282),
           (344,286)],292,39,12)
    # Striped light tower at the lake edge.
    box(192,196,24,66,255)
    box(192,216,24,14,228)
    box(192,246,24,14,228)
    box(208,196,8,66,146)
    box(200,233,4,7,1)
    box(188,191,32,6,1)
    box(192,175,24,16,1)
    box(196,178,16,10,252)
    box(188,170,32,5,228)
    box(196,164,16,6,228)
    box(200,152,4,12,1)
    box(216,244,32,18,219)
    box(212,237,40,7,228)
    box(224,248,8,8,1)
    # Rocky foreground and silhouetted fir trees.
    box(0,400,640,48,1)
    ridge([(0,301),(92,326),(156,317),(284,369),(360,386),(440,363),
           (488,371),(560,336),(640,310)],400,1,8)
    for x,y in [(108,279),(136,244),(164,294),(544,286),(572,241),(608,208)]:
        box(x,y,4,360-y,1)
        for j in range(1,6):
            box(x-j*4,y+j*12,8*j+4,8+j*2,1)
    return ',\n'.join(','.join(map(str,row)) for row in rects)

