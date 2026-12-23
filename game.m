#import <SceneKit/SceneKit.h>
#import <QuartzCore/QuartzCore.h>
#import "game.h"
#import "meshes.h"

#define GREY [UIColor colorWithRed:163/255.0 green:162/255.0 blue:165/255.0 alpha:1.0]

static SCNGeometry *Colored(SCNGeometry *g, id contents) {
    SCNMaterial *m = [SCNMaterial material];
    m.diffuse.contents = contents;
    m.doubleSided = YES;
    g.materials = [NSArray arrayWithObject:m];
    return g;
}

static SCNGeometry *Mesh(const float *v, const unsigned short *idx, int count) {
    SCNVector3 pos[42], nor[42];
    for (int i = 0; i < 42; i++) {
        pos[i] = SCNVector3Make(v[i*6], v[i*6+1], v[i*6+2]);
        nor[i] = SCNVector3Make(v[i*6+3], v[i*6+4], v[i*6+5]);
    }
    NSData *data = [NSData dataWithBytes:idx length:count * sizeof(unsigned short)];
    SCNGeometry *g = [SCNGeometry geometryWithSources:[NSArray arrayWithObjects:
            [SCNGeometrySource geometrySourceWithVertices:pos count:42],
            [SCNGeometrySource geometrySourceWithNormals:nor count:42], nil]
        elements:[NSArray arrayWithObject:[SCNGeometryElement geometryElementWithData:data
            primitiveType:SCNGeometryPrimitiveTypeTriangles primitiveCount:count / 3 bytesPerIndex:2]]];
    return Colored(g, GREY);
}
#define MESH(n) Mesh(n##_v, n##_i, sizeof(n##_i) / sizeof(n##_i[0]))

/* A simple drawn face. */
static UIImage *Face(void) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(128, 128), NO, 1);
    [[UIColor blackColor] set];
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(38, 36, 12, 24)] fill];
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(78, 36, 12, 24)] fill];
    UIBezierPath *mouth = [UIBezierPath bezierPathWithArcCenter:CGPointMake(64, 66) radius:30
        startAngle:0.5 endAngle:M_PI - 0.5 clockwise:YES];
    mouth.lineWidth = 6;
    [mouth stroke];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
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
    SCNNode *player, *camYaw, *camPitch, *leftArm, *rightArm, *leftLeg, *rightLeg;
    UIImageView *stick, *jumpImage;
    UIView *knob, *bag;
    UITouch *joyTouch, *camTouch;
    CGPoint joy, lastDrag;
    float yaw, pitch, height, speedUp, walk;
}

/* A limb hangs from a pivot so that it can swing from the shoulder or hip. */
- (SCNNode *)limb:(SCNGeometry *)g at:(SCNVector3)pivot drop:(float)drop {
    SCNNode *joint = [SCNNode node];
    joint.position = pivot;
    SCNNode *part = [SCNNode nodeWithGeometry:g];
    part.position = SCNVector3Make(0, -drop, 0);
    [joint addChildNode:part];
    [player addChildNode:joint];
    return joint;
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
    SCNNode *torso = [SCNNode nodeWithGeometry:MESH(torso)];
    torso.position = SCNVector3Make(0, 3, 0);
    [player addChildNode:torso];

    SCNNode *head = [SCNNode nodeWithGeometry:Colored(
        [SCNBox boxWithWidth:1.25 height:1.2 length:1.25 chamferRadius:0.4], GREY)];
    head.position = SCNVector3Make(0, 4.6, 0);
    [player addChildNode:head];
    SCNNode *face = [SCNNode nodeWithGeometry:Colored([SCNPlane planeWithWidth:1.0 height:1.0], Face())];
    face.position = SCNVector3Make(0, 0, -0.64);
    face.eulerAngles = SCNVector3Make(0, M_PI, 0);
    [head addChildNode:face];

    /* The character faces -Z, so its right side is +X. */
    rightArm = [self limb:MESH(rightarm) at:SCNVector3Make(1.5, 3.5, 0) drop:0.5];
    leftArm = [self limb:MESH(leftarm) at:SCNVector3Make(-1.5, 3.5, 0) drop:0.5];
    rightLeg = [self limb:MESH(rightleg) at:SCNVector3Make(0.5, 2, 0) drop:1];
    leftLeg = [self limb:MESH(leftleg) at:SCNVector3Make(-0.5, 2, 0) drop:1];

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

    knob = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 50, 50)] autorelease];
    knob.backgroundColor = [UIColor colorWithWhite:0.75 alpha:0.85];
    knob.layer.cornerRadius = 25;
    knob.center = stick.center;
    [self addSubview:knob];

    UILabel *empty = [[[UILabel alloc] initWithFrame:CGRectMake((w - 300) / 2, (h - 160) / 2, 300, 160)] autorelease];
    empty.text = @"Your backpack is empty";
    empty.textAlignment = NSTextAlignmentCenter;
    empty.textColor = [UIColor whiteColor];
    empty.backgroundColor = [UIColor colorWithWhite:0 alpha:0.6];
    empty.hidden = YES;
    [self addSubview:empty];
    bag = empty;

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
    float dt = 1.0f / 60.0f;
    float forward = -joy.y, side = joy.x;
    float mx = -sinf(yaw) * forward + cosf(yaw) * side;
    float mz = -cosf(yaw) * forward - sinf(yaw) * side;
    BOOL moving = fabsf(mx) + fabsf(mz) > 0.05f;

    SCNVector3 p = player.position;
    p.x = MAX(-254.0f, MIN(254.0f, p.x + mx * 16 * dt));
    p.z = MAX(-254.0f, MIN(254.0f, p.z + mz * 16 * dt));
    speedUp -= 196.2f * dt;
    height += speedUp * dt;
    if (height <= 0) { height = 0; speedUp = 0; }
    p.y = height;
    player.position = p;
    if (moving) player.eulerAngles = SCNVector3Make(0, atan2f(-mx, -mz), 0);

    walk = moving ? walk + dt * 10 : 0;
    float swing = sinf(walk) * 0.9f;
    BOOL air = height > 0;
    rightArm.eulerAngles = SCNVector3Make(air ? M_PI : swing, 0, 0);
    leftArm.eulerAngles = SCNVector3Make(air ? M_PI : -swing, 0, 0);
    rightLeg.eulerAngles = SCNVector3Make(air ? 0 : -swing, 0, 0);
    leftLeg.eulerAngles = SCNVector3Make(air ? 0 : swing, 0, 0);

    camYaw.position = SCNVector3Make(p.x, p.y + 4, p.z);
    camYaw.eulerAngles = SCNVector3Make(0, yaw, 0);
    camPitch.eulerAngles = SCNVector3Make(-pitch, 0, 0);
}

- (void)moveStick:(CGPoint)at {
    float dx = at.x - stick.center.x, dy = at.y - stick.center.y;
    float length = sqrtf(dx * dx + dy * dy);
    if (length > 45) { dx *= 45 / length; dy *= 45 / length; }
    joy = CGPointMake(dx / 45, dy / 45);
    knob.center = CGPointMake(stick.center.x + dx, stick.center.y + dy);
}

- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event {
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
            if (height <= 0) speedUp = 50;
        } else if (!joyTouch && CGRectContainsPoint(CGRectInset(stick.frame, -30, -30), at)) {
            joyTouch = touch;
            [self moveStick:at];
        } else if (!camTouch) {
            camTouch = touch;
            lastDrag = at;
        }
    }
}

- (void)touchesMoved:(NSSet *)touches withEvent:(UIEvent *)event {
    for (UITouch *touch in touches) {
        CGPoint at = [touch locationInView:self];
        if (touch == joyTouch) {
            [self moveStick:at];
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
        if (touch == camTouch) camTouch = nil;
    }
}

- (void)touchesCancelled:(NSSet *)touches withEvent:(UIEvent *)event {
    [self touchesEnded:touches withEvent:event];
}
@end
