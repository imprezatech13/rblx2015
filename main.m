#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <CommonCrypto/CommonKeyDerivation.h>
#import "game.h"
#import "avatar.h"

/* Accounts stay on this phone. Only a salted hash of each password is stored. */
static NSData *HashPassword(NSString *password, NSString *salt) {
    uint8_t out[32];
    const char *pw = [password UTF8String], *st = [salt UTF8String];
    CCKeyDerivationPBKDF(kCCPBKDF2, pw, strlen(pw), (const uint8_t *)st, strlen(st),
                         kCCPRFHmacAlgSHA256, 10000, out, sizeof(out));
    return [NSData dataWithBytes:out length:sizeof(out)];
}
static NSDictionary *SavedAccounts(void) {
    NSDictionary *saved = [[NSUserDefaults standardUserDefaults] dictionaryForKey:@"accounts"];
    return saved ? saved : [NSDictionary dictionary];
}

@interface ViewController : UIViewController <UITextFieldDelegate> {
    AVPlayer *player;
    UIView *videoView;
    UIView *sheet;
    UITextField *fields[4]; /* username, password, confirm, email */
    UIView *genderMark, *signupFade;
    UILabel *hint;
    NSString *greetName;
    int gender;
    UIImageView *homeView;
    UILabel *helloLabel;
    UIButton *gameBox;
    GameView *game;
    AvatarView *editor;
    UITextField *loginName, *loginPass;
    UIView *loginFade;
    UILabel *loginHint;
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
    [self.view endEditing:YES];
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
- (UITextField *)loginField:(NSString *)name top:(CGFloat)top scale:(CGFloat)k card:(UIView *)card {
    UITextField *field = [[[UITextField alloc] initWithFrame:
        CGRectMake(19 * k, top * k, 534 * k, 76 * k)] autorelease];
    field.backgroundColor = [UIColor whiteColor];
    field.textColor = [UIColor blackColor];
    field.font = [UIFont systemFontOfSize:17];
    field.placeholder = name;
    field.leftView = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 10, 10)] autorelease];
    field.leftViewMode = UITextFieldViewModeAlways;
    field.autocorrectionType = UITextAutocorrectionTypeNo;
    field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    field.returnKeyType = UIReturnKeyNext;
    field.delegate = self;
    [field addTarget:self action:@selector(checkLogin) forControlEvents:UIControlEventEditingChanged];
    [card addSubview:field];
    return field;
}
- (NSString *)loginKey {
    return [[loginName.text stringByTrimmingCharactersInSet:
        [NSCharacterSet whitespaceCharacterSet]] lowercaseString];
}
- (void)checkLogin {
    loginFade.hidden = [self loginKey].length > 0 && loginPass.text.length > 0;
    loginHint.text = @"";
}
- (void)logIn {
    if ([self loginKey].length == 0 || loginPass.text.length == 0) return;
    NSDictionary *account = [SavedAccounts() objectForKey:[self loginKey]];
    if (!account || ![[account objectForKey:@"hash"]
            isEqualToData:HashPassword(loginPass.text, [account objectForKey:@"salt"])]) {
        loginHint.text = @"Wrong username or password";
        return;
    }
    [self enterAs:[account objectForKey:@"name"]];
}
- (void)enterAs:(NSString *)name {
    [greetName release];
    greetName = [name copy];
    [[NSUserDefaults standardUserDefaults] setObject:name forKey:@"current"];
    [self hideKeyboard];
    [sheet removeFromSuperview];
    sheet = nil;
    [self playNow];
}
- (void)openLogin {
    UIImageView *card = [self openSheet:@"login.png"];
    CGFloat k = card.bounds.size.width / 572;
    [self addButton:CGRectMake(78, 380, 191, 82) scale:k action:@selector(closeSheet) to:card];
    [self addButton:CGRectMake(305, 490, 110, 45) scale:k action:@selector(openSignup) to:card];
    [self addButton:CGRectMake(0, 0, 572, 614) scale:k action:@selector(hideKeyboard) to:card];
    [card sendSubviewToBack:[card.subviews lastObject]];

    loginName = [self loginField:@"Username" top:123 scale:k card:card];
    loginPass = [self loginField:@"Password" top:245 scale:k card:card];
    loginPass.secureTextEntry = YES;
    loginPass.returnKeyType = UIReturnKeyGo;

    [self addButton:CGRectMake(304, 380, 191, 82) scale:k action:@selector(logIn) to:card];
    loginFade = [[[UIView alloc] initWithFrame:CGRectMake(304 * k, 380 * k, 191 * k, 82 * k)] autorelease];
    loginFade.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.6];
    loginFade.userInteractionEnabled = NO;
    [card addSubview:loginFade];

    loginHint = [[[UILabel alloc] initWithFrame:
        CGRectMake(12, 34 + card.bounds.size.height, card.bounds.size.width, 30)] autorelease];
    loginHint.textAlignment = NSTextAlignmentCenter;
    loginHint.font = [UIFont boldSystemFontOfSize:13];
    loginHint.textColor = [UIColor blackColor];
    [sheet addSubview:loginHint];
    [self checkLogin];
}
- (void)openSignup {
    UIImageView *card = [self openSheet:@"signup.png"];
    CGFloat k = card.bounds.size.width / 574;
    loginName = loginPass = nil;
    gender = 0;
    /* tapping an empty part of the panel closes the keyboard */
    [self addButton:CGRectMake(0, 0, 574, 960) scale:k action:@selector(hideKeyboard) to:card];
    [self addButton:CGRectMake(470, 28, 104, 50) scale:k action:@selector(openLogin) to:card];
    [self addButton:CGRectMake(88, 854, 190, 82) scale:k action:@selector(closeSheet) to:card];
    NSString *names[4] = { @"Username", @"Password", @"Confirm Password", @"Email (optional)" };
    CGFloat tops[4] = { 120, 241, 363, 485 };
    for (int i = 0; i < 4; i++) {
        UITextField *field = [[[UITextField alloc] initWithFrame:
            CGRectMake(23 * k, tops[i] * k, 532 * k, 75 * k)] autorelease];
        field.backgroundColor = [UIColor whiteColor];
        field.textColor = [UIColor blackColor];
        field.font = [UIFont systemFontOfSize:17];
        field.placeholder = names[i];
        field.leftView = [[[UIView alloc] initWithFrame:CGRectMake(0, 0, 10, 10)] autorelease];
        field.leftViewMode = UITextFieldViewModeAlways;
        field.secureTextEntry = (i == 1 || i == 2);
        field.autocorrectionType = UITextAutocorrectionTypeNo;
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.keyboardType = (i == 3) ? UIKeyboardTypeEmailAddress : UIKeyboardTypeDefault;
        field.returnKeyType = (i == 3) ? UIReturnKeyDone : UIReturnKeyNext;
        field.delegate = self;
        [field addTarget:self action:@selector(checkForm) forControlEvents:UIControlEventEditingChanged];
        [card addSubview:field];
        fields[i] = field;
    }

    genderMark = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];
    genderMark.backgroundColor = [UIColor colorWithRed:0.1 green:0.64 blue:1.0 alpha:0.3];
    genderMark.userInteractionEnabled = NO;
    [card addSubview:genderMark];
    [self addButton:CGRectMake(202, 605, 178, 80) scale:k action:@selector(pickMale) to:card];
    [self addButton:CGRectMake(381, 605, 179, 80) scale:k action:@selector(pickFemale) to:card];

    [self addButton:CGRectMake(295, 854, 191, 82) scale:k action:@selector(signUp) to:card];
    signupFade = [[[UIView alloc] initWithFrame:CGRectMake(295 * k, 854 * k, 191 * k, 82 * k)] autorelease];
    signupFade.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.6];
    signupFade.userInteractionEnabled = NO;
    [card addSubview:signupFade];

    hint = [[[UILabel alloc] initWithFrame:
        CGRectMake(12, 34 + card.bounds.size.height, card.bounds.size.width, 30)] autorelease];
    hint.textAlignment = NSTextAlignmentCenter;
    hint.font = [UIFont boldSystemFontOfSize:13];
    hint.textColor = [UIColor blackColor];
    hint.adjustsFontSizeToFitWidth = YES;
    [sheet addSubview:hint];
    [self checkForm];
}
- (NSString *)typedName {
    return [fields[0].text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
}
- (BOOL)formReady {
    return [self typedName].length > 0 && fields[1].text.length > 0 &&
        [fields[1].text isEqualToString:fields[2].text] && gender != 0;
}
- (void)checkForm {
    signupFade.hidden = [self formReady];
    BOOL mismatch = fields[2].text.length > 0 && ![fields[1].text isEqualToString:fields[2].text];
    hint.text = mismatch ? @"Passwords don't match" : @"";
}
- (void)pickGender:(int)choice {
    gender = choice;
    CGFloat k = genderMark.superview.bounds.size.width / 574;
    genderMark.frame = CGRectMake((choice == 1 ? 202 : 381) * k, 605 * k, 178 * k, 80 * k);
    [self hideKeyboard];
    [self checkForm];
}
- (void)pickMale { [self pickGender:1]; }
- (void)pickFemale { [self pickGender:2]; }
- (void)hideKeyboard { [self.view endEditing:YES]; }
- (BOOL)textFieldShouldReturn:(UITextField *)field {
    if (field.returnKeyType == UIReturnKeyGo) {
        [field resignFirstResponder];
        [self logIn];
        return YES;
    }
    if (field == loginName) {
        [loginPass becomeFirstResponder];
        return YES;
    }
    for (int i = 0; i < 3; i++) {
        if (field == fields[i]) { [fields[i + 1] becomeFirstResponder]; return YES; }
    }
    [field resignFirstResponder];
    return YES;
}
- (void)signUp {
    if (![self formReady]) return;
    NSString *name = [self typedName];
    NSString *key = [name lowercaseString];
    if ([SavedAccounts() objectForKey:key]) {
        hint.text = @"That username is taken";
        return;
    }
    NSString *salt = [[NSUUID UUID] UUIDString];
    NSMutableDictionary *all = [NSMutableDictionary dictionaryWithDictionary:SavedAccounts()];
    [all setObject:[NSDictionary dictionaryWithObjectsAndKeys:name, @"name", salt, @"salt",
        HashPassword(fields[1].text, salt), @"hash", nil] forKey:key];
    [[NSUserDefaults standardUserDefaults] setObject:all forKey:@"accounts"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    [self enterAs:name];
}
- (void)closeSheet {
    [self.view endEditing:YES];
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
- (void)showTab:(UIButton *)tab {
    NSString *pages[3] = { @"home.png", @"games.png", @"avatar.png" };
    homeView.image = [UIImage imageNamed:pages[tab.tag]];
    helloLabel.hidden = (tab.tag != 0);
    gameBox.hidden = (tab.tag != 1);
    if (tab.tag == 2 && !editor) {
        editor = [[AvatarView alloc] initInView:self.view target:self exit:@selector(exitEditor)];
        [self setNeedsStatusBarAppearanceUpdate];
    }
}
- (UIStatusBarStyle)preferredStatusBarStyle {
    return editor ? UIStatusBarStyleLightContent : UIStatusBarStyleDefault;
}
- (void)exitEditor {
    [editor stop];
    [editor release];
    editor = nil;
    homeView.image = [UIImage imageNamed:@"home.png"];
    helloLabel.hidden = NO;
    [self setNeedsStatusBarAppearanceUpdate];
}
- (BOOL)prefersStatusBarHidden {
    return game != nil;
}
- (void)startGame {
    if (game) return;
    self.view.userInteractionEnabled = NO; /* no second taps while waiting */
    [self performSelector:@selector(openGame) withObject:nil afterDelay:1.5];
}
- (void)openGame {
    self.view.userInteractionEnabled = YES;
    game = [[GameView alloc] initInView:self.view target:self exit:@selector(exitGame)];
    [self setNeedsStatusBarAppearanceUpdate];
}
- (void)exitGame {
    [game stop];
    [game release];
    game = nil;
    [self setNeedsStatusBarAppearanceUpdate];
}
- (void)videoDone {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    UIImageView *home = [[UIImageView alloc] initWithFrame:self.view.bounds];
    home.image = [UIImage imageNamed:@"home.png"];
    home.userInteractionEnabled = YES; /* blocks the menu buttons underneath */
    if (greetName) {
        UILabel *hello = [[UILabel alloc] initWithFrame:
            CGRectMake(16, self.view.bounds.size.height * 0.13, self.view.bounds.size.width - 32, 40)];
        hello.text = [NSString stringWithFormat:@"Hello, %@!", greetName];
        hello.font = [UIFont boldSystemFontOfSize:28];
        hello.textColor = [UIColor blackColor];
        hello.textAlignment = NSTextAlignmentCenter;
        hello.adjustsFontSizeToFitWidth = YES;
        [home addSubview:hello];
        helloLabel = hello;
        [hello release];
    }
    /* invisible buttons over the Home, Games and Avatar tabs */
    homeView = home;
    CGFloat tabW = self.view.bounds.size.width / 5, tabH = self.view.bounds.size.height * 0.11;
    for (int i = 0; i < 3; i++) {
        UIButton *tab = [UIButton buttonWithType:UIButtonTypeCustom];
        tab.frame = CGRectMake(tabW * i, self.view.bounds.size.height - tabH, tabW, tabH);
        tab.tag = i;
        [tab addTarget:self action:@selector(showTab:) forControlEvents:UIControlEventTouchUpInside];
        [home addSubview:tab];
    }
    /* the game tile on the Games tab: replace gamebox.png with your own picture */
    gameBox = [UIButton buttonWithType:UIButtonTypeCustom];
    gameBox.frame = CGRectMake(16, self.view.bounds.size.height * 0.095 + 16, 110, 110);
    [gameBox setBackgroundImage:[UIImage imageNamed:@"gamebox.png"] forState:UIControlStateNormal];
    [gameBox addTarget:self action:@selector(startGame) forControlEvents:UIControlEventTouchUpInside];
    gameBox.hidden = YES;
    [home addSubview:gameBox];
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
