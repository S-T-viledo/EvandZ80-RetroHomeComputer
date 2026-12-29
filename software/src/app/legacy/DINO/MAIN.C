/* C80 dialect: numeric ASCII, explicit assignments, unsigned comparisons.
   All game rules and drawing composition run on the Z80 in C. */
struct Game {
    int height;
    int rise;
    int fall;
    int airborne;
    int obstacle;
    int kind;
    int score;
    int best;
    int speed;
    int level;
    int anim;
    int ground;
    int cloud;
    int state;
    int seed;
    int subscore;
};
struct Game game;

#include "GFX.H"

/* State: 0 ready, 1 running, 2 game over, 3 paused. */
int reset_game(void) {
    game.height = 0;
    game.rise = 0;
    game.fall = 0;
    game.airborne = 0;
    game.obstacle = 620;
    game.kind = 0;
    game.score = 0;
    game.speed = 8;
    game.level = 0;
    game.anim = 0;
    game.ground = 0;
    game.cloud = 520;
    game.state = 0;
    game.subscore = 0;
    return 0;
}

int jump(void) {
    if (game.airborne == 0) {
        game.airborne = 1;
        game.rise = 22;
        game.fall = 0;
    }
    return 0;
}

int step_game(void) {
    if (game.airborne != 0) {
        if (game.rise != 0) {
            game.height = game.height + game.rise;
            game.rise = game.rise - 2;
        } else {
            game.fall = game.fall + 2;
            if (game.height <= game.fall) {
                game.height = 0;
                game.airborne = 0;
                game.fall = 0;
            } else { game.height = game.height - game.fall; }
        }
    }
    /* Clamp before subtraction: C80 integer ordering is unsigned. */
    if (game.obstacle <= game.speed) {
        game.seed = game.seed * 5 + 1;
        while (game.seed >= 256) { game.seed = game.seed - 256; }
        game.obstacle = 640 + game.seed * 4;
        game.kind = 0;
        if (game.seed >= 85) { game.kind = 1; }
        if (game.seed >= 170) { game.kind = 2; }
    } else { game.obstacle = game.obstacle - game.speed; }
    if (game.obstacle < 132) {
        int right = game.obstacle + 24;
        int height = 44;
        if (game.kind == 1) { height = 60; }
        if (game.kind == 2) { right = right + 24; }
        if (right > 84) {
            if (game.height < height) {
                game.state = 2;
                return 0;
            }
        }
    }
    game.ground = game.ground + game.speed;
    if (game.ground >= 64) { game.ground = game.ground - 64; }
    if (game.cloud <= 2) { game.cloud = 580; }
    else { game.cloud = game.cloud - 2; }
    game.anim = game.anim + 1;
    if (game.anim >= 8) { game.anim = 0; }
    game.subscore = game.subscore + 1;
    if (game.subscore >= 3) {
        game.subscore = 0;
        if (game.score < 9999) { game.score = game.score + 1; }
        if (game.score > game.best) { game.best = game.score; }
        game.level = game.level + 1;
        if (game.level >= 100) {
            game.level = 0;
            if (game.speed < 16) { game.speed = game.speed + 4; }
        }
    }
    return 0;
}

int main(void) {
    int status = gpu_start();
    if (status != 0) { return status; }
    int now = gpu_ticks();
    game.seed = now;
    while (game.seed >= 256) { game.seed = game.seed - 256; }
    game.best = 0;
    int ignored = reset_game();
    int last = now;
    int toggle_age = 30;
    status = draw_scene();
    while (status == 0) {
        now = gpu_ticks();
        unsigned int elapsed = now - last;
        if (elapsed < 3) { continue; }
        last = now;
        if (toggle_age < 30) { toggle_age = toggle_age + 3; }
        int count = 0;
        int do_jump = 0;
        while (count < 8) {
            int key = gpu_poll();
            if (key == 0) { break; }
            if (key == 113) { return 0; }
            if (key == 81) { return 0; }
            if (key == 27) { return 0; }
            int action = 0;
            if (key == 32) { action = 1; }
            if (key == 17) { action = 1; }
            if (key == 13) { action = 1; }
            if (action != 0) {
                if (game.state == 2) { ignored = reset_game(); }
                if (game.state == 0) { game.state = 1; }
                if (game.state == 1) { do_jump = 1; }
            }
            int pause_key = 0;
            if (key == 112) { pause_key = 1; }
            if (key == 80) { pause_key = 1; }
            if (pause_key != 0) {
                if (toggle_age >= 30) {
                    if (game.state == 1) { game.state = 3; }
                    else { if (game.state == 3) { game.state = 1; } }
                    toggle_age = 0;
                }
            }
            count = count + 1;
        }
        if (game.state == 1) {
            if (do_jump != 0) { ignored = jump(); }
            ignored = step_game();
        }
        status = draw_scene();
    }
    return status;
}
