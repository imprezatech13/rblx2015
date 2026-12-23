#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>

@interface ViewController : UIViewController {
    AVPlayer *player;
    UIView *videoView;
    UIView *sheet;
}
@end

@implementation ViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    UIImageView *picture = [[UIImageView alloc] initWithFrame:self.view.bounds];
    picture.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    picture.contentMode = UIViewContentModeScaleAspectFit;
    picture.image = [UIImage imageNamed:@"image.png"];
    [self.view addSubview:picture];
    [picture release];
    UIImageView *menu = [[UIImageView alloc] initWithFrame:self.view.bounds];
    menu.image = [UIImage imageNamed:@"image2.png"];
    menu.contentMode = UIViewContentModeScaleAspectFit;
    menu.userInteractionEnabled = YES;
    menu.alpha = 0.0;
    [self.view addSubview:menu];

    CGFloat w = menu.bounds.size.width, h = menu.bounds.size.height;
    CGFloat tops[3] = {828, 988, 1148}; /* Login, Sign Up, Play Now */
    for (int i = 0; i < 3; i++) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        button.frame = CGRectMake(w * 95 / 750, h * tops[i] / 1334, w * 570 / 750, h * 113 / 1334);
        SEL actions[3] = { @selector(openLogin), @selector(openSignup), @selector(playNow) };
        [button addTarget:self action:actions[i] forControlEvents:UIControlEventTouchUpInside];
        [menu addSubview:button];
    }
    [UIView animateWithDuration:0.5 delay:3.0 options:UIViewAnimationOptionCurveEaseInOut
        animations:^{ menu.alpha = 1.0; } completion:nil];
    [menu release];
}
- (void)addButton:(CGRect)r scale:(CGFloat)k action:(SEL)action to:(UIView *)card {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.frame = CGRectMake(r.origin.x * k, r.origin.y * k, r.size.width * k, r.size.height * k);
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:button];
}
/* Slides a picture panel up from the bottom. The text boxes are only part of the picture. */
- (UIImageView *)openSheet:(NSString *)name {
    [sheet removeFromSuperview];
    sheet = [[[UIView alloc] initWithFrame:self.view.bounds] autorelease];
    sheet.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.2];
    [self.view addSubview:sheet];

    UIImage *picture = [UIImage imageNamed:name];
    CGFloat w = self.view.bounds.size.width - 24;
    CGFloat h = w * picture.size.height / picture.size.width;
    UIImageView *card = [[[UIImageView alloc] initWithImage:picture] autorelease];
    card.userInteractionEnabled = YES;
    card.frame = CGRectMake(12, self.view.bounds.size.height, w, h);
    [sheet addSubview:card];
    [UIView animateWithDuration:0.3 animations:^{ card.frame = CGRectMake(12, 32, w, h); }];
    return card;
}
- (void)openLogin {
    UIImageView *card = [self openSheet:@"login.png"];
    CGFloat k = card.bounds.size.width / 572;
    [self addButton:CGRectMake(78, 380, 191, 82) scale:k action:@selector(closeSheet) to:card];
    [self addButton:CGRectMake(305, 490, 110, 45) scale:k action:@selector(openSignup) to:card];
}
- (void)openSignup {
    UIImageView *card = [self openSheet:@"signup.png"];
    CGFloat k = card.bounds.size.width / 574;
    [self addButton:CGRectMake(470, 28, 104, 50) scale:k action:@selector(openLogin) to:card];
    [self addButton:CGRectMake(88, 854, 190, 82) scale:k action:@selector(closeSheet) to:card];
}
- (void)closeSheet {
    UIView *closing = sheet;
    sheet = nil;
    CGRect below = CGRectOffset(closing.frame, 0, closing.frame.size.height);
    [UIView animateWithDuration:0.3 animations:^{ closing.frame = below; }
        completion:^(BOOL finished) { [closing removeFromSuperview]; }];
}
- (void)playNow {
    if (videoView) return;
    NSURL *url = [[NSBundle mainBundle] URLForResource:@"video" withExtension:@"mp4"];
    player = [[AVPlayer alloc] initWithURL:url];
    player.muted = YES;

    videoView = [[UIView alloc] initWithFrame:self.view.bounds];
    videoView.backgroundColor = [UIColor blackColor];
    videoView.alpha = 0.0;
    AVPlayerLayer *layer = [AVPlayerLayer playerLayerWithPlayer:player];
    layer.frame = videoView.bounds;
    layer.videoGravity = AVLayerVideoGravityResizeAspectFill;
    [videoView.layer addSublayer:layer];
    [self.view addSubview:videoView];

    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self selector:@selector(videoDone)
        name:AVPlayerItemDidPlayToEndTimeNotification object:player.currentItem];
    [center addObserver:self selector:@selector(videoDone)
        name:AVPlayerItemFailedToPlayToEndTimeNotification object:player.currentItem];
    [center addObserver:self selector:@selector(resume)
        name:UIApplicationDidBecomeActiveNotification object:nil];

    [UIView animateWithDuration:0.3 animations:^{ videoView.alpha = 1.0; }];
    [player play];
}
- (void)resume {
    [player play];
}
- (void)videoDone {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    UIImageView *home = [[UIImageView alloc] initWithFrame:self.view.bounds];
    home.image = [UIImage imageNamed:@"home.png"];
    home.userInteractionEnabled = YES; /* blocks the menu buttons underneath */
    [self.view insertSubview:home belowSubview:videoView];
    [home release];
    [UIView animateWithDuration:0.3 animations:^{ videoView.alpha = 0.0; }
        completion:^(BOOL finished) {
            [videoView removeFromSuperview];
            [player release];
            player = nil;
        }];
}
@end

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@property (retain, nonatomic) UIWindow *window;
@end

@implementation AppDelegate
@synthesize window;
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    self.window = [[[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]] autorelease];
    self.window.rootViewController = [[[ViewController alloc] init] autorelease];
    [self.window makeKeyAndVisible];
    return YES;
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([AppDelegate class]));
    }
}
