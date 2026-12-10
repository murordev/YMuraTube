#import <UIKit/UIKit.h>
extern NSString *const YTSkinFlat;
extern NSString *const YTSkinClassic;
@interface YTSkin : NSObject
+ (NSString *)current;
+ (void)setCurrent:(NSString *)skin;
+ (BOOL)isClassic;
+ (NSArray *)options;
+ (NSString *)titleFor:(NSString *)skin;
+ (NSString *)hintFor:(NSString *)skin;
+ (UIImage *)assetNamed:(NSString *)name;
+ (UIImage *)iconNamed:(NSString *)name dark:(BOOL)dark;
+ (void)dropCache;
+ (void)paintBar:(UIView *)view;
+ (void)drawBarInRect:(CGRect)box;
+ (BOOL)drawRaisedInRect:(CGRect)box radius:(CGFloat)radius dark:(BOOL)dark;
+ (BOOL)drawCardInRect:(CGRect)box;
+ (BOOL)drawHeaderInRect:(CGRect)box;
+ (BOOL)dressTrack:(UIImageView *)track
              fill:(UIImageView *)fill
              knob:(UIImageView *)knob;
+ (void)glossInContext:(CGContextRef)context
                   box:(CGRect)box
                radius:(CGFloat)radius
              strength:(CGFloat)strength;
+ (UIImage *)previewFor:(NSString *)skin size:(CGSize)size;
@end
@interface YTSkinShelfView : UIView
@end
