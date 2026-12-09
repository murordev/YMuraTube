#import <UIKit/UIKit.h>

extern const CGFloat YTMMiniPlayerBarHeight;

@interface YTMMiniPlayerBar : UIView

@property (nonatomic, copy) dispatch_block_t onExpand;

- (void)refresh;
- (void)applyTheme;

@end
