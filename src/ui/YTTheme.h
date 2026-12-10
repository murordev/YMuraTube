#import <UIKit/UIKit.h>
extern NSString *const YTThemeChangedNotification;
extern NSString *const YTThemeSystem;
extern NSString *const YTThemeLight;
extern NSString *const YTThemeDark;
@interface YTTheme : NSObject
+ (NSString *)mode;
+ (void)setMode:(NSString *)mode;
+ (NSString *)titleForMode:(NSString *)mode;
+ (BOOL)isDark;
#pragma mark Фирменные цвета
+ (UIColor *)brandRed;
+ (UIColor *)accentBlue;
#pragma mark Палитра App.xaml
+ (UIColor *)background;
+ (UIColor *)surface;
+ (UIColor *)surfaceAlt;
+ (UIColor *)surfaceHover;
+ (UIColor *)primaryText;
+ (UIColor *)secondaryText;
+ (UIColor *)mutedText;
+ (UIColor *)divider;
+ (UIColor *)videoPlaceholder;
+ (UIColor *)avatarPlaceholder;
+ (UIColor *)loadingRing;
+ (UIColor *)primaryActionBackground;
+ (UIColor *)primaryActionForeground;
+ (UIColor *)badge;
+ (UIColor *)barText;
+ (UIColor *)cardText;
+ (UIColor *)cardSecondaryText;
+ (UIStatusBarStyle)statusBarStyle;
@end
UIColor *YTColor(uint32_t argb);
