#import <UIKit/UIKit.h>
@class YTMItem;
@class YTMShelf;
@class YTMChip;
@protocol YTMInteractionDelegate <NSObject>
@optional
- (void)ytmDidTapItem:(YTMItem *)item inShelf:(YTMShelf *)shelf atIndex:(NSInteger)index;
- (void)ytmDidTapMoreForShelf:(YTMShelf *)shelf;
- (void)ytmDidTapMoreForItem:(YTMItem *)item;
@end
@interface YTMChipsBar : UIView
@property (nonatomic, copy) void (^onSelect)(YTMChip *chip, NSInteger index);
- (void)setChips:(NSArray *)chips;
- (void)applyTheme;
@end
@interface YTMTrackRowCell : UITableViewCell
@property (nonatomic, copy) void (^onMore)(YTMItem *item);
@property (nonatomic, assign) BOOL showsTrackIndex;
- (void)bind:(YTMItem *)item index:(NSInteger)index isCurrent:(BOOL)isCurrent;
@end
@interface YTMShelfCell : UITableViewCell
@property (nonatomic, weak) id<YTMInteractionDelegate> delegate;
+ (CGFloat)heightForShelf:(YTMShelf *)shelf width:(CGFloat)width;
- (void)bindShelf:(YTMShelf *)shelf width:(CGFloat)width;
@end
