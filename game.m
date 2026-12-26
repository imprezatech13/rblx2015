#import <SceneKit/SceneKit.h>
#import <QuartzCore/QuartzCore.h>
#import "game.h"
#import "character.h"
#import "level.h"

static SCNGeometry *Colored(SCNGeometry *g, id contents) {
    SCNMaterial *m = [SCNMaterial material];
    m.diffuse.contents = contents;
    m.doubleSided = YES;
    g.materials = [NSArray arrayWithObject:m];
    return g;
}

/* One baseplate square with a darker edge, so movement is easy to see. */
static UIImage *Tile(void) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(64, 64), YES, 1);
    [[UIColor colorWithWhite:0.36 alpha:1] setFill];
    UIRectFill(CGRectMake(0, 0, 64, 64));
    [[UIColor colorWithWhite:0.44 alpha:1] setFill];
    UIRectFill(CGRectMake(2, 2, 60, 60));
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

@implementation GameView {
    id target;
    SEL exitAction;
    CADisplayLink *link;
    SCNNode *player, *camYaw, *camPitch;
    int anim;
    float animTime;
    UIImageView *stick, *jumpImage;
    UIView *knob, *bag;
    UITouch *joyTouch, *camTouch;
    BOOL loading;
    UITouch *jumpTouch, *pinchTouch;
    float zoom;
    CGFloat pinch; /* gap between the two zooming fingers */
    float vx, vz, heading, blend;
    CFTimeInterval last;
    NSData *level;
    NSMutableArray *nodes;
    float px, py, pz, spin, dead;
    int stage;
    BOOL ground, climbing;
    SCNNode *rug;
    SCNVector3 start[6], place[6], fly[6], twirl[6];
    float turned[6];
    SCNMatrix4 from[6]; /* the pose being blended away from */
    CGPoint joy, lastDrag;
    float yaw, pitch, height, speedUp;
}

- (SCNScene *)buildScene {
    SCNScene *scene = [SCNScene scene];

    nodes = [[NSMutableArray alloc] init];
    level = [LoadLevel(scene, nodes) retain];
    stage = (int)[[NSUserDefaults standardUserDefaults] integerForKey:@"stage"];
    stage = MAX(0, MIN(stage, (int)(sizeof(kStages) / sizeof(kStages[0])) - 1));
    player = [SCNNode node];
    [scene.rootNode addChildNode:player];
    rug = [SCNNode nodeWithGeometry:Colored([SCNBox boxWithWidth:4 height:0.2 length:6 chamferRadius:0], [UIColor colorWithRed:0.6 green:0.1 blue:0.5 alpha:1])];
    rug.position = SCNVector3Make(0, -0.1, 0);
    rug.hidden = YES;
    int wear[7];
    LoadWear(wear);
    SCNNode *body = MakeCharacter();
    DressCharacter(body, wear);
    [player addChildNode:body];

    [player insertChildNode:rug atIndex:0];

    camYaw = [SCNNode node];
    camPitch = [SCNNode node];
    SCNNode *camera = [SCNNode node];
    camera.camera = [SCNCamera camera];
    camera.camera.zFar = 4000;
    camera.position = SCNVector3Make(0, 0, 16);
    [camPitch addChildNode:camera];
    [camYaw addChildNode:camPitch];
    [scene.rootNode addChildNode:camYaw];

    SCNNode *ambient = [SCNNode node];
    ambient.light = [SCNLight light];
    ambient.light.type = SCNLightTypeAmbient;
    ambient.light.color = [UIColor colorWithWhite:0.55 alpha:1];
    [scene.rootNode addChildNode:ambient];
    SCNNode *sun = [SCNNode node];
    sun.light = [SCNLight light];
    sun.light.type = SCNLightTypeDirectional;
    sun.light.color = [UIColor colorWithWhite:0.6 alpha:1];
    sun.eulerAngles = SCNVector3Make(-0.9, 0.5, 0);
    [scene.rootNode addChildNode:sun];
    return scene;
}

- (UIImageView *)image:(NSString *)name frame:(CGRect)frame {
    UIImageView *v = [[[UIImageView alloc] initWithFrame:frame] autorelease];
    v.image = [UIImage imageNamed:name];
    v.contentMode = UIViewContentModeScaleAspectFit;
    [self addSubview:v];
    return v;
}

- (id)initInView:(UIView *)parent target:(id)t exit:(SEL)exit {
    CGFloat w = parent.bounds.size.height, h = parent.bounds.size.width; /* landscape */
    self = [super initWithFrame:CGRectMake(0, 0, w, h)];
    if (!self) return nil;
    target = t;
    exitAction = exit;
    self.center = CGPointMake(h / 2, w / 2);
    self.transform = CGAffineTransformMakeRotation(M_PI_2);
    self.multipleTouchEnabled = YES;
    pitch = 0.3;
    anim = -1;
    zoom = 16;

    SCNView *view = [[[SCNView alloc] initWithFrame:self.bounds options:nil] autorelease];
    view.userInteractionEnabled = NO;
    view.backgroundColor = [UIColor colorWithRed:0.56 green:0.76 blue:0.95 alpha:1];
    view.antialiasingMode = SCNAntialiasingModeMultisampling2X;
    view.scene = [self buildScene];
    [self addSubview:view];

    UIView *bar = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 44)] autorelease];
    bar.backgroundColor = [UIColor colorWithWhite:0 alpha:0.3];
    [self addSubview:bar];
    for (int i = 0; i < 3; i++) { /* the three lines */
        UIView *line = [[[UIView alloc] initWithFrame:CGRectMake(16, 13 + i * 8, 26, 3)] autorelease];
        line.backgroundColor = [UIColor whiteColor];
        [self addSubview:line];
    }
    [self image:@"backpack.png" frame:CGRectMake(66, 8, 24, 30)];
    stick = [self image:@"stick.png" frame:CGRectMake(30, h - 140, 110, 110)];
    jumpImage = [self image:@"jump.png" frame:CGRectMake(w - 125, h - 130, 90, 90)];

    jumpImage.highlightedImage = [UIImage imageNamed:@"ic-jumpdown.png"];
    knob = [self image:@"ic-knob.png" frame:CGRectMake(0, 0, 56, 56)];
    knob.center = stick.center;
    stick.alpha = knob.alpha = jumpImage.alpha = 0.8;

    [self respawn];

    UILabel *empty = [[[UILabel alloc] initWithFrame:CGRectMake((w - 300) / 2, (h - 160) / 2, 300, 160)] autorelease];
    empty.text = @"Your backpack is empty";
    empty.textAlignment = NSTextAlignmentCenter;
    empty.textColor = [UIColor whiteColor];
    empty.backgroundColor = [UIColor colorWithWhite:0 alpha:0.6];
    empty.hidden = YES;
    [self addSubview:empty];
    bag = empty;

    /* loading screen: the ring spins for 3 seconds, then everything fades into the game */
    loading = YES;
    UIImageView *cover = [self image:@"ic-loading.png" frame:self.bounds];
    cover.contentMode = UIViewContentModeScaleToFill;
    UIImageView *ring = [[[UIImageView alloc] initWithImage:[UIImage imageNamed:@"ic-spinner.png"]] autorelease];
    CGFloat side = h * 124 / 750; /* scales with the screen, like the picture behind it */
    ring.frame = CGRectMake(w * 1188 / 1334 - side / 2, h * 651 / 750 - side / 2, side, side);
    [cover addSubview:ring];
    CABasicAnimation *spin = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
    spin.toValue = [NSNumber numberWithDouble:2 * M_PI];
    spin.duration = 1.0;
    spin.repeatCount = HUGE_VALF;
    [ring.layer addAnimation:spin forKey:@"spin"];
    [UIView animateWithDuration:0.5 delay:3.0 options:0 animations:^{ cover.alpha = 0; }
        completion:^(BOOL done) { [cover removeFromSuperview]; loading = NO; }];

    [parent addSubview:self];
    link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick)];
    [link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    [self tick];
    return self;
}

- (void)respawn {
    const float *f = level.bytes;
    for (int i = 0; i < (int)(level.length / (PART * 4)); i++, f += PART)
        if ((int)f[21] == SPAWN && (int)f[22] == stage) { px = f[0]; py = f[1] + f[13] / 2; pz = f[2]; }
    vx = vz = speedUp = dead = 0;
    heading = M_PI;
    yaw = M_PI; /* look down the course */
}
/* The six body parts come loose and tumble about, bouncing off the map. */
- (void)fallApart {
    dead = 2.5f;
    SCNNode *body = [player.childNodes objectAtIndex:1];
    for (int i = 0; i < 6; i++) {
        SCNNode *part = [body.childNodes objectAtIndex:i];
        SCNVector3 c;
        CGFloat radius;
        [part.geometry getBoundingSphereCenter:&c radius:&radius];
        SCNMatrix4 m = part.transform;
        SCNVector3 at = SCNVector3Make(m.m11 * c.x + m.m21 * c.y + m.m31 * c.z + m.m41,
                                       m.m12 * c.x + m.m22 * c.y + m.m32 * c.z + m.m42,
                                       m.m13 * c.x + m.m23 * c.y + m.m33 * c.z + m.m43);
        from[i] = m;
        start[i] = place[i] = at;
        fly[i] = SCNVector3Make((int)arc4random_uniform(17) - 8, 8 + arc4random_uniform(14), (int)arc4random_uniform(17) - 8);
        twirl[i] = SCNVector3Make((int)arc4random_uniform(200) - 100, (int)arc4random_uniform(200) - 100, (int)arc4random_uniform(200) - 100);
        turned[i] = 0;
    }
}
- (void)tumble:(float)dt {
    SCNNode *body = [player.childNodes objectAtIndex:1];
    const float *all = level.bytes;
    int count = (int)(level.length / (PART * 4));
    float cs = cosf(heading), sn = sinf(heading);
    for (int i = 0; i < 6; i++) {
        fly[i].y = MAX(-90.0f, fly[i].y - 120 * dt);
        place[i].x += fly[i].x * dt;
        place[i].y += fly[i].y * dt;
        place[i].z += fly[i].z * dt;
        /* collide in map space, then bring the push back into the player's space */
        float c[3] = { px + place[i].x * cs + place[i].z * sn, py + place[i].y, pz - place[i].x * sn + place[i].z * cs };
        const float *f = all;
        for (int n = 0; n < count; n++, f += PART) {
            float push[3];
            if (f[19] < 0.5f || !Push(f, f + 3, c, 0.6f, push)) continue;
            for (int k = 0; k < 3; k++) c[k] += push[k];
            place[i].x += push[0] * cs - push[2] * sn;
            place[i].y += push[1];
            place[i].z += push[0] * sn + push[2] * cs;
            if (push[1] > 0) { /* bounce a little and slide to a stop */
                fly[i].y = fly[i].y < -12 ? -fly[i].y * 0.3f : 0;
                fly[i].x *= 0.85f;
                fly[i].z *= 0.85f;
                twirl[i].x *= 0.85f;
                twirl[i].y *= 0.85f;
                twirl[i].z *= 0.85f;
            }
        }
        float speed = sqrtf(twirl[i].x * twirl[i].x + twirl[i].y * twirl[i].y + twirl[i].z * twirl[i].z);
        turned[i] += speed / 15 * dt;
        float len = speed + 0.001f;
        SCNMatrix4 m = SCNMatrix4Mult(from[i], SCNMatrix4MakeTranslation(-start[i].x, -start[i].y, -start[i].z));
        m = SCNMatrix4Mult(m, SCNMatrix4MakeRotation(turned[i], twirl[i].x / len, twirl[i].y / len, twirl[i].z / len));
        [(SCNNode *)[body.childNodes objectAtIndex:i] setTransform:SCNMatrix4Mult(m, SCNMatrix4MakeTranslation(place[i].x, place[i].y, place[i].z))];
    }
}

/* Moves the player through the map in small steps and handles what gets touched. */
- (void)physics:(float)dt {
    const float *all = level.bytes;
    int count = (int)(level.length / (PART * 4));
    spin += dt * 2.4f;
    for (int i = 0; i < count; i++) {
        const float *f = all + i * PART;
        if ((int)f[21] != SPIN && (int)f[21] != KILLSPIN) continue;
        SCNMatrix4 m = { f[3], f[6], f[9], 0,  f[4], f[7], f[10], 0,  f[5], f[8], f[11], 0,  f[0], f[1], f[2], 1 };
        [(SCNNode *)[nodes objectAtIndex:i] setTransform:SCNMatrix4Mult(SCNMatrix4MakeRotation(spin, 1, 0, 0), m)];
    }
    ground = NO;
    climbing = NO;
    for (int step = 0; step < 4; step++) {
        float h = dt / 4;
        px += vx * h;
        pz += vz * h;
        py += speedUp * h;
        for (int i = 0; i < count; i++) {
            const float *f = all + i * PART;
            int kind = (int)f[21];
            BOOL solid = f[19] > 0.5f;
            if (!solid && kind == 0) continue;
            float R[9];
            memcpy(R, f + 3, sizeof(R));
            if (kind == SPIN || kind == KILLSPIN) { /* turn about the part's own X axis */
                float cs = cosf(spin), sn = sinf(spin);
                for (int row = 0; row < 3; row++) {
                    R[row * 3 + 1] = f[4 + row * 3] * cs + f[5 + row * 3] * sn;
                    R[row * 3 + 2] = f[5 + row * 3] * cs - f[4 + row * 3] * sn;
                }
            }
            const float heights[3] = { 1.0f, 2.6f, 4.0f };
            for (int s = 0; s < 3; s++) {
                float c[3] = { px, py + heights[s], pz }, push[3];
                if (!Push(f, R, c, 1.0f, push)) continue;
                if (kind == KILL || kind == KILLSPIN) { [self fallApart]; return; }
                if (kind == TELEPORT) { px = f[23]; py = f[24] + 1; pz = f[25]; return; }
                if (kind == SPAWN && (int)f[22] != stage) {
                    stage = (int)f[22];
                    [[NSUserDefaults standardUserDefaults] setInteger:stage forKey:@"stage"];
                }
                if (!solid) continue;
                if ((int)f[20] == 4 && (fabsf(joy.x) + fabsf(joy.y)) > 0.2f) climbing = YES;
                float flat = sqrtf(push[0] * push[0] + push[2] * push[2]);
                float top = f[1] + f[13] / 2;
                if (s == 0 && flat > fabsf(push[1]) && R[4] > 0.99f && top > py && top - py < 1.6f && speedUp <= 0) {
                    py = top; /* walk up small steps */
                    ground = YES;
                    continue;
                }
                px += push[0];
                py += push[1];
                pz += push[2];
                if (push[1] > 0.6f * flat && push[1] > 0) { ground = YES; speedUp = MAX(speedUp, 0); }
                if (push[1] < -0.6f * flat) speedUp = MIN(speedUp, 0);
            }
        }
    }
    if (py < -160) [self fallApart];
}

- (void)stop {
    [level release];
    level = nil;
    [nodes release];
    nodes = nil;
    [link invalidate]; /* the link keeps the view alive until this */
    link = nil;
    [self removeFromSuperview];
}

- (void)tick {
    /* real time between frames, so a slow frame does not cause a jolt */
    float dt = last ? MIN(link.timestamp - last, 0.05) : 1.0f / 60.0f;
    last = link.timestamp;
    if (dead > 0) { /* in pieces: only the camera still works */
        dead -= dt;
        [self tumble:dt];
        if (dead <= 0) {
            [self respawn];
            anim = -1;
        }
        camYaw.eulerAngles = SCNVector3Make(0, yaw, 0);
        camPitch.eulerAngles = SCNVector3Make(-pitch, 0, 0);
        [(SCNNode *)[camPitch.childNodes objectAtIndex:0] setPosition:SCNVector3Make(0, 0, zoom)];
        return;
    }
    float forward = -joy.y, side = joy.x;
    float ease = 1 - expf(-10 * dt); /* speed up and slow down gently */
    vx += ((-sinf(yaw) * forward + cosf(yaw) * side) * 16 - vx) * ease;
    vz += ((-cosf(yaw) * forward - sinf(yaw) * side) * 16 - vz) * ease;
    float speed = sqrtf(vx * vx + vz * vz);
    BOOL moving = speed > 1.0f;

    if (jumpTouch && ground && !loading) speedUp = 53; /* Roblox-style jump: 7.2 studs high */
    speedUp = MAX(-150.0f, speedUp - 196.2f * dt);
    if (climbing) speedUp = 12;
    if (!loading) {
        [self physics:dt];
    }
    SCNVector3 p = SCNVector3Make(px, py, pz);
    player.position = p;
    if (moving) { /* turn the short way round */
        float turn = atan2f(-vx, -vz) - heading;
        turn = atan2f(sinf(turn), cosf(turn));
        heading += turn * (1 - expf(-14 * dt));
    }
    player.eulerAngles = SCNVector3Make(0, heading, 0);

    SCNNode *body = [player.childNodes objectAtIndex:1];
    int next = !ground && fabsf(speedUp) > 8 ? (speedUp > 0 ? 2 : 3) : (moving ? 1 : 0);
    if (next != anim) {
        for (int i = 0; i < 6; i++) from[i] = [(SCNNode *)[body.childNodes objectAtIndex:i] transform];
        blend = anim < 0 ? 1 : 0;
        anim = next;
        animTime = 0;
    }
    animTime += anim == 1 ? dt * MAX(0.45f, speed / 16) : dt;
    PoseCharacter(body, anim, animTime);
    blend = MIN(1.0f, blend + dt / 0.1f);
    if (blend < 1) {
        for (int i = 0; i < 6; i++) {
            SCNNode *part = [body.childNodes objectAtIndex:i];
            SCNMatrix4 m = part.transform;
            float *to = (float *)&m, *was = (float *)&from[i];
            for (int n = 0; n < 16; n++) to[n] = was[n] + (to[n] - was[n]) * blend;
            part.transform = m;
        }
    }

    /* the camera is locked to the character, as in Roblox */
    camYaw.position = SCNVector3Make(p.x, p.y + 4, p.z);
    camYaw.eulerAngles = SCNVector3Make(0, yaw, 0);
    camPitch.eulerAngles = SCNVector3Make(-pitch, 0, 0);
    [(SCNNode *)[camPitch.childNodes objectAtIndex:0] setPosition:SCNVector3Make(0, 0, zoom)];
}

- (void)moveStick:(CGPoint)at {
    float dx = at.x - stick.center.x, dy = at.y - stick.center.y;
    float length = sqrtf(dx * dx + dy * dy);
    if (length > 45) { dx *= 45 / length; dy *= 45 / length; }
    /* small dead zone, then speed grows with how far you push */
    float push = MIN(length, 45) / 45;
    float amount = length > 6 ? (push - 0.13f) / 0.87f / push : 0;
    joy = CGPointMake(dx / 45 * MAX(0, amount), dy / 45 * MAX(0, amount));
    knob.center = CGPointMake(stick.center.x + dx, stick.center.y + dy);
}

- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event {
    if (loading) return;
    for (UITouch *touch in touches) {
        CGPoint at = [touch locationInView:self];
        if (CGRectContainsPoint(CGRectMake(0, 0, 55, 50), at)) {
            [self retain];
            [target performSelector:exitAction];
            [self release];
            return;
        }
        if (CGRectContainsPoint(CGRectMake(55, 0, 55, 50), at)) {
            bag.hidden = !bag.hidden;
        } else if (CGRectContainsPoint(CGRectInset(jumpImage.frame, -10, -10), at)) {
            jumpTouch = touch;
            jumpImage.highlighted = YES;
        } else if (!joyTouch && CGRectContainsPoint(CGRectInset(stick.frame, -30, -30), at)) {
            joyTouch = touch;
            [self moveStick:at];
        } else if (!camTouch) {
            camTouch = touch;
            lastDrag = at;
        } else if (!pinchTouch) {
            pinchTouch = touch;
            CGPoint other = [camTouch locationInView:self];
            pinch = hypot(at.x - other.x, at.y - other.y);
        }
    }
}

- (void)touchesMoved:(NSSet *)touches withEvent:(UIEvent *)event {
    for (UITouch *touch in touches) {
        CGPoint at = [touch locationInView:self];
        if (touch == joyTouch) {
            [self moveStick:at];
        } else if (pinchTouch && (touch == camTouch || touch == pinchTouch)) {
            CGPoint a = [camTouch locationInView:self], b = [pinchTouch locationInView:self];
            CGFloat gap = hypot(a.x - b.x, a.y - b.y);
            /* spreading the fingers zooms in, pinching them zooms out */
            if (gap > 10 && pinch > 10) zoom = MAX(6.0f, MIN(45.0f, zoom * (float)(pinch / gap)));
            pinch = gap;
        } else if (touch == camTouch) {
            yaw -= (at.x - lastDrag.x) * 0.008f;
            pitch = MAX(0.0f, MIN(1.3f, pitch + (float)(at.y - lastDrag.y) * 0.006f));
            lastDrag = at;
        }
    }
}

- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event {
    for (UITouch *touch in touches) {
        if (touch == joyTouch) {
            joyTouch = nil;
            joy = CGPointZero;
            knob.center = stick.center;
        }
        if (touch == pinchTouch) {
            pinchTouch = nil;
            lastDrag = [camTouch locationInView:self];
        }
        if (touch == camTouch) { /* the finger still down takes over turning */
            camTouch = pinchTouch;
            pinchTouch = nil;
            if (camTouch) lastDrag = [camTouch locationInView:self];
        }
        if (touch == jumpTouch) {
            jumpTouch = nil;
            jumpImage.highlighted = NO;
        }
    }
}

- (void)touchesCancelled:(NSSet *)touches withEvent:(UIEvent *)event {
    [self touchesEnded:touches withEvent:event];
}
@end
