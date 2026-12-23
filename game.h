#import <UIKit/UIKit.h>

@interface GameView : UIView
- (id)initInView:(UIView *)parent target:(id)target exit:(SEL)exit;
- (void)stop;
@end
