#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>

@interface ViewController : UIViewController {
    AVPlayer *player;
    UIView *videoView;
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
        [button addTarget:self action:(i == 2 ? @selector(playNow) : @selector(warn))
            forControlEvents:UIControlEventTouchUpInside];
        [menu addSubview:button];
    }
    [UIView animateWithDuration:0.5 delay:3.0 options:UIViewAnimationOptionCurveEaseInOut
        animations:^{ menu.alpha = 1.0; } completion:nil];
    [menu release];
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
- (void)warn {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Request timed out"
        message:nil preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Got it." style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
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
