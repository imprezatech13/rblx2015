#import <SceneKit/SceneKit.h>
#import <QuartzCore/QuartzCore.h>
#import "game.h"
#import "character.h"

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
    SCNMatrix4 from[6]; /* the pose being blended away from */
    CGPoint joy, lastDrag;
    float yaw, pitch, height, speedUp;
}

- (SCNScene *)buildScene {
    SCNScene *scene = [SCNScene scene];

    SCNBox *plate = [SCNBox boxWithWidth:512 height:2 length:512 chamferRadius:0];
    Colored(plate, Tile());
    SCNMaterial *m = plate.firstMaterial;
    m.diffuse.wrapS = SCNWrapModeRepeat;
    m.diffuse.wrapT = SCNWrapModeRepeat;
    m.diffuse.contentsTransform = SCNMatrix4MakeScale(64, 64, 1);
    SCNNode *ground = [SCNNode nodeWithGeometry:plate];
    ground.position = SCNVector3Make(0, -1, 0);
    [scene.rootNode addChildNode:ground];

    player = [SCNNode node];
    [scene.rootNode addChildNode:player];
    int wear[7];
    LoadWear(wear);
    SCNNode *body = MakeCharacter();
    DressCharacter(body, wear);
    [player addChildNode:body];

    camYaw = [SCNNode node];
    camPitch = [SCNNode node];
    SCNNode *camera = [SCNNode node];
    camera.camera = [SCNCamera camera];
    camera.camera.zFar = 1500;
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

- (void)stop {
    [link invalidate]; /* the link keeps the view alive until this */
    link = nil;
    [self removeFromSuperview];
}

- (void)tick {
    /* real time between frames, so a slow frame does not cause a jolt */
    float dt = last ? MIN(link.timestamp - last, 0.05) : 1.0f / 60.0f;
    last = link.timestamp;
    float forward = -joy.y, side = joy.x;
    float ease = 1 - expf(-10 * dt); /* speed up and slow down gently */
    vx += ((-sinf(yaw) * forward + cosf(yaw) * side) * 16 - vx) * ease;
    vz += ((-cosf(yaw) * forward - sinf(yaw) * side) * 16 - vz) * ease;
    float speed = sqrtf(vx * vx + vz * vz);
    BOOL moving = speed > 1.0f;

    if (jumpTouch && height <= 0 && !loading) speedUp = 53; /* Roblox-style jump: 7.2 studs high */
    speedUp -= 196.2f * dt; /* Roblox gravity */
    height += speedUp * dt;
    if (height <= 0) { height = 0; speedUp = 0; }
    SCNVector3 p = player.position;
    p.x = MAX(-254.0f, MIN(254.0f, p.x + vx * dt));
    p.z = MAX(-254.0f, MIN(254.0f, p.z + vz * dt));
    p.y = height;
    player.position = p;
    if (moving) { /* turn the short way round */
        float turn = atan2f(-vx, -vz) - heading;
        turn = atan2f(sinf(turn), cosf(turn));
        heading += turn * (1 - expf(-14 * dt));
    }
    player.eulerAngles = SCNVector3Make(0, heading, 0);

    SCNNode *body = [player.childNodes objectAtIndex:0];
    int next = height > 0 ? (speedUp > -8 ? 2 : 3) : (moving ? 1 : 0);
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
