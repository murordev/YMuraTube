#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
@interface YTAppIcon : NSObject
+ (BOOL)helperReady;
+ (BOOL)usesAlternate;
+ (NSString *)currentName;
+ (UIImage *)currentIcon;
+ (UIImage *)iconFromTheme:(NSString *)archive found:(NSString **)entry;
+ (BOOL)applyIcon:(UIImage *)icon name:(NSString *)name;
+ (BOOL)restore;
+ (BOOL)respring;
+ (NSArray *)themeFolders;
+ (NSArray *)themeArchives;
@end
