#import <UIKit/UIKit.h>
@protocol YTImageTarget <NSObject>
- (void)setImage:(UIImage *)image;
@end
@interface UIImageView (YTImageTarget) <YTImageTarget>
@end
@interface YTImageLoader : NSObject
+ (void)loadInto:(UIView<YTImageTarget> *)view
             url:(NSString *)url
     targetWidth:(CGFloat)targetWidth;
+ (void)loadUrl:(NSString *)url
    targetWidth:(CGFloat)targetWidth
     completion:(void (^)(UIImage *image))completion;
+ (void)dropCache;
+ (void)trim;
@end
