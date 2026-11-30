#import <UIKit/UIKit.h>

@interface FFUIButton : UIButton
@end

@interface FFPanel : UIView
@property (nonatomic, strong) UIView *content;
@property (nonatomic, strong) UILabel *clock;
@property (nonatomic, strong) UILabel *fpsLabel;
@property (nonatomic, strong) UIColor *accent;
@property (nonatomic, copy) void (^onClose)(void);
- (UILabel *)label:(NSString *)s size:(CGFloat)size weight:(UIFontWeight)w color:(UIColor *)c;
- (void)setTabs:(NSArray<NSString *> *)names selected:(NSInteger)sel target:(id)t action:(SEL)a;
@end

@interface FFRootViewController : UIViewController
@end
