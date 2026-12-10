#import <UIKit/UIKit.h>
@class YTVideoItem;
@interface YTVideoCard : UIView
+ (CGFloat)heightForWidth:(CGFloat)width item:(YTVideoItem *)item;
@property (nonatomic, assign) CGFloat thumbRadius;
- (void)bind:(YTVideoItem *)item;
- (void)releaseImages;
- (void)restoreImages;
- (BOOL)hasImages;
- (NSUInteger)imageBytes;
@end
@interface YTFeedRowCell : UITableViewCell
- (void)bindRow:(NSArray *)items width:(CGFloat)width columns:(NSInteger)columns;
@end
@interface YTSkeletonRowCell : UITableViewCell
+ (CGFloat)heightForWidth:(CGFloat)width columns:(NSInteger)columns;
- (void)bindColumns:(NSInteger)columns;
@end
@interface YTChipView : UIView
@property (nonatomic, copy) NSString *title;
@property (nonatomic, assign) BOOL selected;
@property (nonatomic, copy) dispatch_block_t onTap;
- (CGFloat)widthForTitle;
- (void)applyState;
@end
