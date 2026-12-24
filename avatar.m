#import <QuartzCore/QuartzCore.h>
#import "avatar.h"
#import "character.h"

static const int kCounts[7] = {8, 9, 6, 8, 7, 2, 8};
static NSString *const kSections[7] = {@"Shirts", @"Pants", @"Faces", @"Skin Tone", @"Hats", @"Back", @"Animations"};
static const int kAnimIds[8] = {0, 4, 1, 2, 3, 5, 6, 7};
/* category -> first kind and number of kinds; category 0 is "currently wearing" */
static const int kFirst[5] = {0, 0, 2, 4, 6}, kTabs[5] = {0, 2, 2, 2, 1};

static UIImage *Thumb(int kind, int i) {
    if (kind == 2) { /* crop the face from the head texture and turn it upright */
        CGImageRef crop = CGImageCreateWithImageInRect([FaceImage(i, Hex(0xF5CD30)) CGImage], CGRectMake(903, 400, 96, 96));
        UIImage *face = [UIImage imageWithCGImage:crop scale:1 orientation:UIImageOrientationDown];
        CGImageRelease(crop);
        return face;
    }
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(80, 80), NO, 2);
    int color = kind == 0 ? kShirts[i] : kind == 1 ? (i ? kShirts[i - 1] : 0xA4BD47) : kind == 3 ? kSkins[i] : 0x6E7078;
    [Hex(color) setFill];
    [Hex(0x999999) setStroke];
    UIBezierPath *p = [UIBezierPath bezierPath];
    if (kind == 0 || kind == 1) {
        static const float shirt[] = {26,14, 54,14, 72,28, 63,40, 57,35, 57,68, 23,68, 23,35, 17,40, 8,28};
        static const float pants[] = {22,10, 58,10, 62,72, 44,72, 40,32, 36,72, 18,72};
        const float *v = kind ? pants : shirt;
        [p moveToPoint:CGPointMake(v[0], v[1])];
        for (int n = 1; n < (kind ? 7 : 10); n++) [p addLineToPoint:CGPointMake(v[n*2], v[n*2+1])];
        [p closePath];
        [p fill];
        [p stroke];
    } else if (kind == 3) {
        p = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(12, 12, 56, 56)];
        [p fill];
    } else {
        NSString *hats[7] = {@"None", @"Red Cap", @"Blue Cap", @"Top Hat", @"Crown", @"Halo", @"Horns"};
        NSString *anims[8] = {@"Idle", @"Walk", @"Run", @"Jump", @"Fall", @"Climb", @"Sit", @"Idle 2"};
        NSString *name = kind == 4 ? hats[i] : kind == 5 ? (i ? @"Wings" : @"None") : anims[i];
        NSDictionary *style = [NSDictionary dictionaryWithObjectsAndKeys:[UIFont boldSystemFontOfSize:15], NSFontAttributeName, Hex(0x555555), NSForegroundColorAttributeName, nil];
        CGSize size = [name sizeWithAttributes:style];
        [name drawAtPoint:CGPointMake(40 - size.width / 2, 31) withAttributes:style];
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

@implementation AvatarView {
    id target;
    SEL exitAction;
    CADisplayLink *link;
    UIView *port, *stage, *panel, *dim, *pill;
    UIScrollView *grid, *tabs;
    UIButton *expand;
    UILabel *toast;
    SCNNode *body, *turn;
    int wear[7], category, kind;
    float time, angle;
    BOOL full;
}

- (UIView *)box:(CGRect)r color:(UIColor *)c in:(UIView *)parent {
    UIView *v = [[[UIView alloc] initWithFrame:r] autorelease];
    v.backgroundColor = c;
    [parent addSubview:v];
    return v;
}
- (UIButton *)button:(CGRect)r image:(NSString *)name action:(SEL)a in:(UIView *)parent {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = r;
    if (name) [b setImage:[UIImage imageNamed:name] forState:UIControlStateNormal];
    [b addTarget:self action:a forControlEvents:UIControlEventTouchUpInside];
    [parent addSubview:b];
    return b;
}
- (UILabel *)label:(NSString *)text frame:(CGRect)r size:(float)s in:(UIView *)parent {
    UILabel *l = [[[UILabel alloc] initWithFrame:r] autorelease];
    l.text = text;
    l.font = [UIFont boldSystemFontOfSize:s];
    l.textAlignment = NSTextAlignmentCenter;
    [parent addSubview:l];
    return l;
}

- (id)initInView:(UIView *)parent target:(id)t exit:(SEL)exit {
    self = [super initWithFrame:parent.bounds];
    if (!self) return nil;
    target = t;
    exitAction = exit;
    full = YES;
    self.backgroundColor = [UIColor whiteColor];
    LoadWear(wear);
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;

    port = [self box:CGRectMake(0, 64, w, h - 64) color:[UIColor blackColor] in:self];
    port.clipsToBounds = YES;
    stage = [self box:CGRectMake((w - 500) / 2, 0, 500, 603) color:nil in:port];
    UIImageView *room = [[[UIImageView alloc] initWithImage:[UIImage imageNamed:@"room.jpg"]] autorelease];
    room.frame = CGRectMake(250 - 605 * 0.85f, 430 - 578 * 0.85f, 1338 * 0.85f, 734 * 0.85f);
    [stage addSubview:room];
    UIView *shadow = [self box:CGRectMake(190, 420, 120, 22) color:[UIColor colorWithWhite:0 alpha:0.2] in:stage];
    shadow.layer.cornerRadius = 11;

    SCNView *view = [[[SCNView alloc] initWithFrame:stage.bounds options:nil] autorelease];
    view.backgroundColor = [UIColor clearColor];
    view.antialiasingMode = SCNAntialiasingModeMultisampling2X;
    view.userInteractionEnabled = NO;
    SCNScene *scene = [SCNScene scene];
    turn = [SCNNode node];
    body = MakeCharacter();
    DressCharacter(body, wear);
    [turn addChildNode:body];
    [scene.rootNode addChildNode:turn];
    SCNNode *camera = [SCNNode node];
    camera.camera = [SCNCamera camera];
    camera.camera.yFov = 30;
    float d = (301.5f / tanf(M_PI / 12)) * 5.25f / 270;
    camera.position = SCNVector3Make(0, (430 - 301.5f) * 5.25f / 270, d);
    [scene.rootNode addChildNode:camera];
    SCNNode *ambient = [SCNNode node];
    ambient.light = [SCNLight light];
    ambient.light.type = SCNLightTypeAmbient;
    ambient.light.color = Hex(0x9A9080);
    [scene.rootNode addChildNode:ambient];
    SCNNode *lamp = [SCNNode node];
    lamp.light = [SCNLight light];
    lamp.light.type = SCNLightTypeDirectional;
    lamp.light.color = Hex(0x807060);
    lamp.eulerAngles = SCNVector3Make(-0.8, 0.3, 0);
    [scene.rootNode addChildNode:lamp];
    view.scene = scene;
    [stage addSubview:view];
    angle = M_PI;
    [port addGestureRecognizer:[[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(spin:)] autorelease]];

    UIView *rig = [self box:CGRectMake(w - 80, 8, 72, 26) color:[UIColor whiteColor] in:port];
    rig.layer.cornerRadius = 13;
    UIButton *r6 = [self button:CGRectMake(0, 0, 36, 26) image:nil action:@selector(noRig) in:rig];
    r6.enabled = NO;
    r6.backgroundColor = Hex(0x1CA2FC);
    r6.layer.cornerRadius = 13;
    [self label:@"R6" frame:r6.bounds size:11 in:r6].textColor = [UIColor whiteColor];
    [self label:@"R15" frame:CGRectMake(36, 0, 36, 26) size:11 in:rig];
    [self button:CGRectMake(36, 0, 36, 26) image:nil action:@selector(noRig) in:rig];
    toast = [self label:@"R15 isn't available yet" frame:CGRectMake(w / 2 - 110, 44, 220, 34) size:13 in:port];
    toast.backgroundColor = [UIColor colorWithWhite:0 alpha:0.7];
    toast.textColor = [UIColor whiteColor];
    toast.alpha = 0;

    UIView *header = [self box:CGRectMake(0, 0, w, 64) color:Hex(0x1074BB) in:self];
    [self button:CGRectMake(4, 22, 40, 40) image:@"ic-back-white.png" action:@selector(back) in:header];
    [self label:@"Avatar" frame:CGRectMake(0, 24, w, 36) size:17 in:header].textColor = [UIColor whiteColor];
    [self button:CGRectMake(w - 44, 26, 32, 32) image:@"ic-robux-filled.png" action:@selector(noRig) in:header];

    panel = [self box:CGRectMake(0, h, w, h - 344) color:Hex(0xF2F2F2) in:self];
    expand = [self button:CGRectMake(w - 44, h - 44, 36, 36) image:nil action:@selector(toggle) in:self];
    [expand setTitle:@"\u2922" forState:UIControlStateNormal];
    expand.titleLabel.font = [UIFont boldSystemFontOfSize:30];
    [self box:CGRectMake(0, 0, w, 48) color:[UIColor whiteColor] in:panel];
    tabs = [[[UIScrollView alloc] initWithFrame:CGRectMake(56, 0, w - 56, 48)] autorelease];
    [panel addSubview:tabs];
    grid = [[[UIScrollView alloc] initWithFrame:CGRectMake(0, 48, w, panel.bounds.size.height - 48)] autorelease];
    [panel addSubview:grid];
    dim = [self box:panel.bounds color:[UIColor colorWithWhite:0 alpha:0.5] in:panel];
    dim.alpha = 0;
    pill = [self box:CGRectMake(6, 4, 40, 40) color:[UIColor whiteColor] in:panel];
    pill.layer.cornerRadius = 20;
    pill.clipsToBounds = YES;
    [self showCategory:0];

    [parent addSubview:self];
    link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick)];
    [link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    [self tick];
    [self performSelector:@selector(toggle) withObject:nil afterDelay:0.7];
    return self;
}

/* The five round category buttons; closed, only the current one shows. */
- (void)fillPill:(BOOL)open {
    for (UIView *v in [NSArray arrayWithArray:pill.subviews]) [v removeFromSuperview];
    NSString *icons[5] = {nil, @"ic-bundle-white.png", @"ic-face.png", @"ic-star.png", @"ic-avatareditor.png"};
    for (int n = 0; n < (open ? 5 : 1); n++) {
        int c = open ? n : category;
        UIButton *b = [self button:CGRectMake(n * 48, 0, 40, 40) image:nil action:@selector(pickCategory:) in:pill];
        b.tag = c;
        b.layer.cornerRadius = 20;
        BOOL on = c == category;
        b.backgroundColor = on ? Hex(0xF68802) : [UIColor whiteColor];
        if (c == 0) {
            [b setTitle:@"\u25F7" forState:UIControlStateNormal];
            b.titleLabel.font = [UIFont systemFontOfSize:26];
            [b setTitleColor:on ? [UIColor whiteColor] : [UIColor blackColor] forState:UIControlStateNormal];
        } else {
            UIImage *icon = [[UIImage imageNamed:icons[c]] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
            [b setImage:icon forState:UIControlStateNormal];
            b.tintColor = on ? [UIColor whiteColor] : Hex(0x222222);
            b.imageEdgeInsets = UIEdgeInsetsMake(7, 7, 7, 7);
        }
    }
}
- (void)openPill:(BOOL)open {
    if (open) [self fillPill:YES];
    [UIView animateWithDuration:0.25 animations:^{
        pill.frame = CGRectMake(6, 4, open ? 232 : 40, 40);
        dim.alpha = open ? 1 : 0;
    } completion:^(BOOL done) { if (!open) [self fillPill:NO]; }];
}
- (void)pickCategory:(UIButton *)b {
    if (pill.bounds.size.width < 100) { [self openPill:YES]; return; }
    [self showCategory:(int)b.tag];
    [self openPill:NO];
}
- (void)showCategory:(int)c {
    category = c;
    kind = c ? kFirst[c] : -1;
    [self fillPill:NO];
    [self showTabs];
    [self showGrid];
}
- (void)showTabs {
    for (UIView *v in [NSArray arrayWithArray:tabs.subviews]) [v removeFromSuperview];
    for (int n = 0; n < kTabs[category]; n++) {
        int k = kFirst[category] + n;
        UIButton *b = [self button:CGRectMake(n * 100, 6, 96, 36) image:nil action:@selector(pickTab:) in:tabs];
        b.tag = k;
        b.backgroundColor = k == kind ? Hex(0xF68802) : [UIColor whiteColor];
        [b setTitle:kSections[k] forState:UIControlStateNormal];
        [b setTitleColor:k == kind ? [UIColor whiteColor] : Hex(0x333333) forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    }
}
- (void)pickTab:(UIButton *)b {
    kind = (int)b.tag;
    [self showTabs];
    [self showGrid];
    [self frameCamera];
}

- (void)showGrid {
    for (UIView *v in [NSArray arrayWithArray:grid.subviews]) [v removeFromSuperview];
    CGFloat w = self.bounds.size.width, side = (w - 40) / 4;
    UILabel *title = [self label:kind < 0 ? @"Currently Wearing" : kSections[kind] frame:CGRectMake(10, 2, w, 22) size:12 in:grid];
    title.textAlignment = NSTextAlignmentLeft;
    title.textColor = Hex(0x888888);
    int count = kind < 0 ? 7 : kCounts[kind];
    for (int n = 0; n < count; n++) {
        int k = kind < 0 ? n : kind, i = kind < 0 ? wear[n] : n;
        UIButton *b = [self button:CGRectMake(8 + (n % 4) * (side + 8), 28 + (n / 4) * (side + 8), side, side) image:nil action:@selector(wearItem:) in:grid];
        b.tag = k * 100 + i;
        b.backgroundColor = [UIColor whiteColor];
        [b setImage:Thumb(k, i) forState:UIControlStateNormal];
        b.imageView.contentMode = UIViewContentModeScaleAspectFit;
        b.imageEdgeInsets = UIEdgeInsetsMake(5, 5, 5, 5);
        if (wear[k] == i) {
            b.layer.borderWidth = 2;
            b.layer.borderColor = Hex(0x02B757).CGColor;
            UIView *corner = [self box:CGRectMake(side - 14, -14, 28, 28) color:Hex(0x02B757) in:b];
            corner.transform = CGAffineTransformMakeRotation(M_PI_4);
            corner.userInteractionEnabled = NO;
            b.clipsToBounds = YES;
        }
    }
    grid.contentSize = CGSizeMake(w, 36 + ((count + 3) / 4) * (side + 8));
    grid.alpha = 0;
    [UIView animateWithDuration:0.25 animations:^{ grid.alpha = 1; }];
}
- (void)wearItem:(UIButton *)b {
    int k = (int)b.tag / 100, i = (int)b.tag % 100;
    if (kind < 0) return;
    wear[k] = i;
    SaveWear(wear);
    if (k == 6) time = 0;
    else DressCharacter(body, wear);
    CGPoint scroll = grid.contentOffset;
    [self showGrid];
    grid.contentOffset = scroll;
    stage.alpha = 0.6;
    [UIView animateWithDuration:0.3 animations:^{ stage.alpha = 1; }];
}

/* Zooms the room and character together, like the camera moving. */
- (void)frameCamera {
    CGFloat w = self.bounds.size.width, tall = full ? self.bounds.size.height - 64 : 280;
    float x = 250, y = 295, s = full ? 1.0f : 0.82f;
    if (!full) {
        if (kind == 2 || kind == 4) { y = 190; s = 1.6f; }
        if (kind == 0 || kind == 5) { y = 275; s = 1.35f; }
        if (kind == 1) { y = 375; s = 1.5f; }
    }
    float tx = w / 2 - (w - 500) / 2 - 250 - s * (x - 250);
    float ty = (full ? 300 : tall / 2) - 301.5f - s * (y - 301.5f);
    [UIView animateWithDuration:0.45 animations:^{
        port.frame = CGRectMake(0, 64, w, tall);
        stage.transform = CGAffineTransformMake(s, 0, 0, s, tx, ty);
        panel.frame = CGRectMake(0, full ? self.bounds.size.height : 344, w, panel.bounds.size.height);
        expand.center = CGPointMake(w - 26, (full ? self.bounds.size.height : 344) - 26);
    }];
}
- (void)toggle {
    full = !full;
    [self frameCamera];
}
- (void)noRig {
    toast.alpha = 1;
    [UIView animateWithDuration:0.4 delay:1.2 options:0 animations:^{ toast.alpha = 0; } completion:nil];
}
- (void)spin:(UIPanGestureRecognizer *)pan {
    angle += [pan translationInView:self].x * 0.012f;
    [pan setTranslation:CGPointZero inView:self];
}
- (void)tick {
    time += 1.0f / 60;
    int anim = kAnimIds[wear[6]];
    if ((anim == 2 && time > 1.2f) || (anim == 6 && time > 3)) time = 0;
    turn.eulerAngles = SCNVector3Make(0, angle, 0);
    PoseCharacter(body, anim, time);
}
- (void)back {
    [self retain];
    [target performSelector:exitAction];
    [self release];
}
- (void)stop {
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    [link invalidate];
    link = nil;
    [self removeFromSuperview];
}
@end
