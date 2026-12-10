#import <UIKit/UIKit.h>
#import "YTImageLoader.h"
@interface YTRoundedImageView : UIView <YTImageTarget>
@property (nonatomic, assign) CGFloat cornerRadius;
@property (nonatomic, assign) BOOL circular;
@property (nonatomic, strong) UIColor *placeholderColor;
- (void)setImage:(UIImage *)image;
- (void)dropContents;
- (NSUInteger)contentsBytes;
+ (void)trimFrames;
@end
