#import <UIKit/UIKit.h>
#pragma mark Шрифты
UIFont *YTFontRegular(CGFloat size);
UIFont *YTFontMedium(CGFloat size);
UIFont *YTFontSemiBold(CGFloat size);
UIFont *YTFontBold(CGFloat size);
UIFont *YTMFontDisplayRegular(CGFloat size);
UIFont *YTMFontDisplayMedium(CGFloat size);
UIFont *YTMFontDisplaySemiBold(CGFloat size);
UIFont *YTMFontDisplayBold(CGFloat size);
#pragma mark Значки
UIImage *YTIcon(NSString *name);
UIImage *YTTintedImage(UIImage *picture, UIColor *color);
UIImage *YTDarkIcon(NSString *name);
UIImage *YTImage(NSString *name);
void YTIconCacheDrop(void);
#pragma mark Размеры
extern const CGFloat YTTabBarHeight;
extern const CGFloat YTTabBarDivider;
extern const CGFloat YTNavBarHeight;
extern const CGFloat YTChipsBarHeight;
extern const CGFloat YTChipHeight;
extern const CGFloat YTChipRadius;
extern const CGFloat YTChipPadding;
extern const CGFloat YTFeedPadding;
extern const CGFloat YTCardSpacing;
extern const CGFloat YTThumbRadius;
extern const CGFloat YTCardAvatar;
extern const CGFloat YTCardWidth;
NSInteger YTColumnsForWidth(CGFloat width);
#pragma mark Текст
CGFloat YTTextHeight(NSString *text, UIFont *font, CGFloat width, NSInteger maxLines);
NSString *YTClampText(NSString *text, NSUInteger limit);
UILabel *YTLabel(UIFont *font, UIColor *color, NSInteger lines);
#pragma mark Общие виды
@interface YTBadgeLabel : UILabel
@property (nonatomic, assign) UIEdgeInsets padding;
- (CGSize)badgeSize;
@end
@interface YTPillView : UIView
@property (nonatomic, strong) UIColor *fillColor;
@property (nonatomic, assign) CGFloat cornerRadius;
@end
