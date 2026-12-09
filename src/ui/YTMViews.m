#import "YTMViews.h"

#import <QuartzCore/QuartzCore.h>

#import "YTImageLoader.h"
#import "YTMModels.h"
#import "YTMetrics.h"
#import "YTRoundedImageView.h"
#import "YTTheme.h"
#import "YTUtil.h"

#pragma mark - YTMChipsBar

@implementation YTMChipsBar {
    UIScrollView *_scroll;
    NSMutableArray *_buttons;
    NSArray *_chips;
}

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self == nil) {
        return nil;
    }

    _buttons = [NSMutableArray array];
    _scroll = [[UIScrollView alloc] initWithFrame:CGRectZero];
    [_scroll setShowsHorizontalScrollIndicator:NO];
    [_scroll setShowsVerticalScrollIndicator:NO];
    [self addSubview:_scroll];

    return self;
}

- (void)setChips:(NSArray *)chips {
    _chips = chips;
    for (UIView *v in _buttons) {
        [v removeFromSuperview];
    }
    [_buttons removeAllObjects];

    __weak YTMChipsBar *weakSelf = self;
    for (NSUInteger i = 0; i < [chips count]; i++) {
        YTMChip *chip = [chips objectAtIndex:i];
        YTTappableView *pill = [[YTTappableView alloc] initWithFrame:CGRectZero];
        [pill setHighlights:YES];
        [[pill layer] setCornerRadius:8];
        [[pill layer] setBorderWidth:1.0];

        UILabel *label = YTLabel(YTFontMedium(14), [YTTheme primaryText], 1);
        [label setTag:101];
        [label setText:chip.title];
        [label setTextAlignment:NSTextAlignmentCenter];
        [pill addSubview:label];

        NSInteger idx = (NSInteger)i;
        [pill setOnTap:^{
            if (weakSelf.onSelect != nil) {
                weakSelf.onSelect(chip, idx);
            }
        }];

        [_scroll addSubview:pill];
        [_buttons addObject:pill];
    }

    [self applyTheme];
    [self setNeedsLayout];
}

- (void)applyTheme {
    [self setBackgroundColor:[UIColor clearColor]];
    for (NSUInteger i = 0; i < [_buttons count] && i < [_chips count]; i++) {
        YTTappableView *pill = [_buttons objectAtIndex:i];
        YTMChip *chip = [_chips objectAtIndex:i];
        UILabel *label = (UILabel *)[pill viewWithTag:101];

        if (chip.selected) {
            [pill setBackgroundColor:[YTTheme primaryActionBackground]];
            [[pill layer] setBorderColor:[[YTTheme primaryActionBackground] CGColor]];
            [label setTextColor:[YTTheme primaryActionForeground]];
        } else {
            [pill setBackgroundColor:YTColor(0x18FFFFFF)];
            [[pill layer] setBorderColor:[YTColor(0x28FFFFFF) CGColor]];
            [label setTextColor:[YTTheme primaryText]];
        }
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect box = [self bounds];
    [_scroll setFrame:box];

    CGFloat x = 16;
    CGFloat h = 34;
    CGFloat y = floor((box.size.height - h) / 2.0);

    for (NSUInteger i = 0; i < [_buttons count] && i < [_chips count]; i++) {
        YTTappableView *pill = [_buttons objectAtIndex:i];
        UILabel *label = (UILabel *)[pill viewWithTag:101];
        YTMChip *chip = [_chips objectAtIndex:i];

        CGSize ts = [chip.title sizeWithFont:YTFontMedium(14)];
        CGFloat w = ceil(ts.width) + 26;
        [pill setFrame:CGRectMake(x, y, w, h)];
        [label setFrame:CGRectMake(0, 0, w, h)];
        x += w + 8;
    }

    [_scroll setContentSize:CGSizeMake(MAX(x + 8, box.size.width), box.size.height)];
}

@end

#pragma mark - YTMTrackRowCell

@implementation YTMTrackRowCell {
    YTRoundedImageView *_thumb;
    UILabel *_indexLabel;
    UILabel *_titleLabel;
    UILabel *_subLabel;
    YTTappableView *_moreButton;
    UIImageView *_moreIcon;
    YTMItem *_item;
}

- (id)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self == nil) {
        return nil;
    }

    [self setSelectionStyle:UITableViewCellSelectionStyleNone];
    [self setBackgroundColor:[UIColor clearColor]];
    [[self contentView] setBackgroundColor:[UIColor clearColor]];

    _thumb = [[YTRoundedImageView alloc] initWithFrame:CGRectZero];
    [_thumb setCornerRadius:4];
    [_thumb setPlaceholderColor:[YTTheme surfaceAlt]];
    [_thumb setUserInteractionEnabled:NO];
    [[self contentView] addSubview:_thumb];

    _indexLabel = YTLabel(YTFontMedium(14), [YTTheme secondaryText], 1);
    [_indexLabel setTextAlignment:NSTextAlignmentCenter];
    [_indexLabel setHidden:YES];
    [[self contentView] addSubview:_indexLabel];

    _titleLabel = YTLabel(YTFontMedium(15), [YTTheme primaryText], 1);
    [[self contentView] addSubview:_titleLabel];

    _subLabel = YTLabel(YTFontRegular(13), [YTTheme secondaryText], 1);
    [[self contentView] addSubview:_subLabel];

    _moreButton = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_moreButton setHighlights:YES];
    _moreIcon = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_moreIcon setContentMode:UIViewContentModeScaleAspectFit];
    [_moreIcon setUserInteractionEnabled:NO];
    [_moreButton addSubview:_moreIcon];
    [[self contentView] addSubview:_moreButton];

    __weak YTMTrackRowCell *weakSelf = self;
    [_moreButton setOnTap:^{
        [weakSelf fireMore];
    }];

    return self;
}

- (void)fireMore {
    if (self.onMore != nil && _item != nil) {
        self.onMore(_item);
    }
}

- (void)bind:(YTMItem *)item index:(NSInteger)index isCurrent:(BOOL)isCurrent {
    _item = item;

    [_titleLabel setText:(item.title ?: @"")];
    [_titleLabel setTextColor:isCurrent ? [YTTheme brandRed] : [YTTheme primaryText]];
    [_subLabel setText:[item displaySubtitle]];
    [_subLabel setTextColor:[YTTheme secondaryText]];
    [_moreIcon setImage:YTTintedImage(YTImage(@"ytm_more"), [YTTheme secondaryText])];

    if (_showsTrackIndex && [item.thumbnail length] == 0) {
        [_thumb setHidden:YES];
        [_indexLabel setHidden:NO];
        [_indexLabel setText:[NSString stringWithFormat:@"%ld", (long)(index + 1)]];
        [_indexLabel setTextColor:isCurrent ? [YTTheme brandRed] : [YTTheme secondaryText]];
    } else {
        [_indexLabel setHidden:YES];
        [_thumb setHidden:NO];
        [_thumb setCircular:item.isCircleThumbnail];
        [_thumb setCornerRadius:item.isCircleThumbnail ? 24 : 4];
        [_thumb setPlaceholderColor:[YTTheme surfaceAlt]];
        [YTImageLoader loadInto:_thumb url:item.thumbnail targetWidth:96];
    }

    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect box = [[self contentView] bounds];

    CGFloat leftPad = 16;
    CGFloat thumbSide = 48;
    CGFloat thumbY = floor((box.size.height - thumbSide) / 2.0);

    if (![_indexLabel isHidden]) {
        [_indexLabel setFrame:CGRectMake(leftPad, thumbY, 28, thumbSide)];
        leftPad += 36;
    } else {
        [_thumb setFrame:CGRectMake(leftPad, thumbY, thumbSide, thumbSide)];
        leftPad += thumbSide + 12;
    }

    CGFloat moreW = 40;
    [_moreButton setFrame:CGRectMake(box.size.width - moreW - 6, 0, moreW, box.size.height)];
    [_moreIcon setFrame:CGRectMake((moreW - 20) / 2.0, (box.size.height - 20) / 2.0, 20, 20)];

    CGFloat textW = MAX(40, box.size.width - leftPad - moreW - 10);
    CGFloat titleH = 20;
    CGFloat subH = 17;
    CGFloat topY = floor((box.size.height - (titleH + subH + 2)) / 2.0);

    [_titleLabel setFrame:CGRectMake(leftPad, topY, textW, titleH)];
    [_subLabel setFrame:CGRectMake(leftPad, topY + titleH + 2, textW, subH)];
}

@end

#pragma mark - Вспомогательные карточки внутри полок

@interface YTMCardTileView : YTTappableView
@end

@implementation YTMCardTileView {
    YTRoundedImageView *_thumb;
    UILabel *_title;
    UILabel *_subtitle;
    BOOL _wide;
    BOOL _circle;
}

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self == nil) {
        return nil;
    }
    [self setHighlights:NO];

    _thumb = [[YTRoundedImageView alloc] initWithFrame:CGRectZero];
    [_thumb setUserInteractionEnabled:NO];
    [self addSubview:_thumb];

    _title = YTLabel(YTFontMedium(14), [YTTheme primaryText], 2);
    [self addSubview:_title];

    _subtitle = YTLabel(YTFontRegular(12), [YTTheme secondaryText], 2);
    [self addSubview:_subtitle];

    return self;
}

- (void)bind:(YTMItem *)item {
    _wide = item.isWideThumbnail;
    _circle = item.isCircleThumbnail;

    [_thumb setCircular:_circle];
    [_thumb setCornerRadius:_circle ? 0 : 6];
    [_thumb setPlaceholderColor:[YTTheme surfaceAlt]];

    [_title setText:(item.title ?: @"")];
    [_title setTextColor:[YTTheme primaryText]];
    [_title setTextAlignment:_circle ? NSTextAlignmentCenter : NSTextAlignmentLeft];

    [_subtitle setText:[item displaySubtitle]];
    [_subtitle setTextColor:[YTTheme secondaryText]];
    [_subtitle setTextAlignment:_circle ? NSTextAlignmentCenter : NSTextAlignmentLeft];

    CGFloat w = _wide ? 220 : 148;
    [YTImageLoader loadInto:_thumb url:item.thumbnail targetWidth:w];
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect box = [self bounds];

    CGFloat imgH = _wide ? floor(box.size.width * 9.0 / 16.0) : box.size.width;
    [_thumb setFrame:CGRectMake(0, 0, box.size.width, imgH)];

    CGFloat y = imgH + 8;
    CGFloat th = YTTextHeight([_title text], [_title font], box.size.width, 2);
    if (th < 18) { th = 18; }
    [_title setFrame:CGRectMake(0, y, box.size.width, th)];

    y += th + 3;
    CGFloat sh = YTTextHeight([_subtitle text], [_subtitle font], box.size.width, 2);
    [_subtitle setFrame:CGRectMake(0, y, box.size.width, sh)];
}

@end

@interface YTMQuickPickRowView : YTTappableView
@end

@implementation YTMQuickPickRowView {
    YTRoundedImageView *_thumb;
    UILabel *_title;
    UILabel *_subtitle;
    YTTappableView *_moreBtn;
    UIImageView *_moreIcon;
}

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self == nil) {
        return nil;
    }
    [self setHighlights:YES];

    _thumb = [[YTRoundedImageView alloc] initWithFrame:CGRectZero];
    [_thumb setCornerRadius:4];
    [_thumb setUserInteractionEnabled:NO];
    [self addSubview:_thumb];

    _title = YTLabel(YTFontMedium(15), [YTTheme primaryText], 1);
    [self addSubview:_title];

    _subtitle = YTLabel(YTFontRegular(13), [YTTheme secondaryText], 1);
    [self addSubview:_subtitle];

    _moreBtn = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_moreBtn setHighlights:YES];
    _moreIcon = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_moreIcon setContentMode:UIViewContentModeScaleAspectFit];
    [_moreIcon setUserInteractionEnabled:NO];
    [_moreBtn addSubview:_moreIcon];
    [self addSubview:_moreBtn];

    return self;
}

- (void)bind:(YTMItem *)item onMore:(dispatch_block_t)onMore {
    [_title setText:(item.title ?: @"")];
    [_title setTextColor:[YTTheme primaryText]];
    [_subtitle setText:[item displaySubtitle]];
    [_subtitle setTextColor:[YTTheme secondaryText]];
    [_thumb setPlaceholderColor:[YTTheme surfaceAlt]];
    [YTImageLoader loadInto:_thumb url:item.thumbnail targetWidth:96];
    [_moreIcon setImage:YTTintedImage(YTImage(@"ytm_more"), [YTTheme secondaryText])];
    [_moreBtn setOnTap:onMore];
    [_moreBtn setHidden:(onMore == nil)];
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect box = [self bounds];

    CGFloat side = 48;
    CGFloat y = floor((box.size.height - side) / 2.0);
    [_thumb setFrame:CGRectMake(0, y, side, side)];

    CGFloat moreW = [_moreBtn isHidden] ? 0 : 34;
    [_moreBtn setFrame:CGRectMake(box.size.width - moreW, 0, moreW, box.size.height)];
    [_moreIcon setFrame:CGRectMake((moreW - 18) / 2.0, (box.size.height - 18) / 2.0, 18, 18)];

    CGFloat tx = side + 12;
    CGFloat tw = MAX(40, box.size.width - tx - moreW - 6);
    CGFloat ty = floor((box.size.height - 38) / 2.0);
    [_title setFrame:CGRectMake(tx, ty, tw, 20)];
    [_subtitle setFrame:CGRectMake(tx, ty + 21, tw, 17)];
}

@end

#pragma mark - Кубик Speed Dial (3×3)

@interface YTMSpeedDialTileView : YTTappableView
@end

@implementation YTMSpeedDialTileView {
    UIImageView *_thumb;
    CAGradientLayer *_scrim;
    UILabel *_title;
    NSString *_lastUrl;
}

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self == nil) {
        return nil;
    }

    [self setHighlights:YES];
    [self setBackgroundColor:[YTTheme surfaceAlt]];
    [[self layer] setCornerRadius:8];
    [self setClipsToBounds:YES];

    _thumb = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_thumb setContentMode:UIViewContentModeScaleAspectFill];
    [_thumb setClipsToBounds:YES];
    [_thumb setUserInteractionEnabled:NO];
    [self addSubview:_thumb];

    _scrim = [CAGradientLayer layer];
    [_scrim setColors:@[
        (id)[[UIColor clearColor] CGColor],
        (id)[YTColor(0xD8000000) CGColor]
    ]];
    [_scrim setLocations:@[@0.42, @1.0]];
    [[self layer] addSublayer:_scrim];

    _title = YTLabel(YTFontMedium(12), [UIColor whiteColor], 1);
    [self addSubview:_title];

    return self;
}

- (void)bind:(YTMItem *)item targetWidth:(CGFloat)width {
    [_title setText:(item.title ?: @"")];
    if (![_lastUrl isEqualToString:item.thumbnail]) {
        _lastUrl = [item.thumbnail copy];
        [_thumb setImage:nil];
    }
    [YTImageLoader loadInto:_thumb url:item.thumbnail targetWidth:width];
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect box = [self bounds];
    [_thumb setFrame:box];
    [_scrim setFrame:box];

    CGFloat lh = ceil([[_title font] lineHeight]);
    [_title setFrame:CGRectMake(6, box.size.height - lh - 5, box.size.width - 12, lh)];
}

@end

#pragma mark - YTMShelfCell

@interface YTMShelfCell () <UIScrollViewDelegate>
@end

@implementation YTMShelfCell {
    UILabel *_strapLabel;
    UILabel *_titleLabel;
    YTTappableView *_moreBtn;
    UILabel *_moreLabel;

    UIScrollView *_scroll;
    UIPageControl *_pageControl;
    NSMutableArray *_views;
    YTMShelf *_shelf;
}

- (id)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self == nil) {
        return nil;
    }

    [self setSelectionStyle:UITableViewCellSelectionStyleNone];
    [self setBackgroundColor:[UIColor clearColor]];
    [[self contentView] setBackgroundColor:[UIColor clearColor]];

    _views = [NSMutableArray array];

    _strapLabel = YTLabel(YTFontRegular(11), [YTTheme secondaryText], 1);
    [[self contentView] addSubview:_strapLabel];

    _titleLabel = YTLabel(YTMFontDisplayBold(20), [YTTheme primaryText], 1);
    [[self contentView] addSubview:_titleLabel];

    _moreBtn = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_moreBtn setHighlights:YES];
    [[_moreBtn layer] setCornerRadius:14];
    [[_moreBtn layer] setBorderWidth:1.0];
    _moreLabel = YTLabel(YTFontMedium(12), [YTTheme primaryText], 1);
    [_moreLabel setTextAlignment:NSTextAlignmentCenter];
    [_moreBtn addSubview:_moreLabel];
    [[self contentView] addSubview:_moreBtn];

    __weak YTMShelfCell *weakSelf = self;
    [_moreBtn setOnTap:^{
        [weakSelf fireMoreShelf];
    }];

    _scroll = [[UIScrollView alloc] initWithFrame:CGRectZero];
    [_scroll setDelegate:self];
    [_scroll setShowsHorizontalScrollIndicator:NO];
    [_scroll setShowsVerticalScrollIndicator:NO];
    [[self contentView] addSubview:_scroll];

    _pageControl = [[UIPageControl alloc] initWithFrame:CGRectZero];
    [_pageControl setHidesForSinglePage:YES];
    [_pageControl setUserInteractionEnabled:NO];
    if ([_pageControl respondsToSelector:@selector(setPageIndicatorTintColor:)]) {
        [_pageControl setPageIndicatorTintColor:YTColor(0x55FFFFFF)];
    }
    if ([_pageControl respondsToSelector:@selector(setCurrentPageIndicatorTintColor:)]) {
        [_pageControl setCurrentPageIndicatorTintColor:[UIColor whiteColor]];
    }
    [_pageControl setHidden:YES];
    [[self contentView] addSubview:_pageControl];

    return self;
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    if (_shelf.style != YTMShelfSpeedDial || [_pageControl isHidden]) {
        return;
    }
    CGFloat w = [scrollView bounds].size.width;
    if (w > 0) {
        NSInteger page = (NSInteger)floor(([scrollView contentOffset].x + w * 0.5) / w);
        if (page >= 0 && page < [_pageControl numberOfPages]) {
            [_pageControl setCurrentPage:page];
        }
    }
}

- (void)fireMoreShelf {
    if ([self.delegate respondsToSelector:@selector(ytmDidTapMoreForShelf:)] && _shelf != nil) {
        [self.delegate ytmDidTapMoreForShelf:_shelf];
    }
}

+ (CGFloat)headerHeightForShelf:(YTMShelf *)shelf {
    if ([shelf.title length] == 0) {
        return 8;
    }
    return ([shelf.strapline length] > 0) ? 58 : 44;
}

+ (CGFloat)heightForShelf:(YTMShelf *)shelf width:(CGFloat)width {
    CGFloat h = [self headerHeightForShelf:shelf];

    if (shelf.style == YTMShelfSpeedDial) {
        CGFloat w = (width > 100) ? width : 320;
        CGFloat tileSide = floor((w - 32 - 16) / 3.0);
        NSInteger count = MIN(9, (NSInteger)[shelf.items count]);
        NSInteger rows = MAX(1, (count + 2) / 3);
        NSInteger pages = ((NSInteger)[shelf.items count] + 8) / 9;
        CGFloat dotsH = (pages > 1) ? 26 : 10;
        return h + rows * tileSide + MAX(0, rows - 1) * 8 + dotsH + 6;
    }
    if (shelf.style == YTMShelfNavButtons) {
        return h + 56 + 12;
    }
    if (shelf.style == YTMShelfMoodGrid) {
        NSInteger rows = MIN(3, (NSInteger)[shelf.items count]);
        return h + rows * 52 + 16;
    }
    if (shelf.style == YTMShelfQuickPicks) {
        NSInteger rows = MIN(4, (NSInteger)[shelf.items count]);
        return h + rows * 60 + 16;
    }
    if (shelf.style == YTMShelfList) {
        return h + [shelf.items count] * 62 + 12;
    }

    // YTMShelfCarousel
    BOOL wide = NO;
    for (YTMItem *it in shelf.items) {
        if (it.isWideThumbnail) {
            wide = YES;
            break;
        }
    }
    CGFloat cardImgH = wide ? 124 : 148;
    return h + cardImgH + 74 + 12;
}

- (void)bindShelf:(YTMShelf *)shelf width:(CGFloat)width {
    _shelf = shelf;

    for (UIView *v in _views) {
        [v removeFromSuperview];
    }
    [_views removeAllObjects];

    [_strapLabel setText:([shelf.strapline length] > 0 ? [shelf.strapline uppercaseString] : @"")];
    [_strapLabel setTextColor:[YTTheme secondaryText]];
    [_strapLabel setHidden:([shelf.strapline length] == 0)];

    [_titleLabel setText:(shelf.title ?: @"")];
    [_titleLabel setTextColor:[YTTheme primaryText]];
    [_titleLabel setHidden:([shelf.title length] == 0)];

    BOOL hasMore = ([shelf.browseId length] > 0 || [shelf.moreTitle length] > 0);
    [_moreBtn setHidden:!hasMore || [shelf.title length] == 0];
    if (hasMore) {
        [_moreLabel setText:([shelf.moreTitle length] > 0 ? shelf.moreTitle : @"Ещё")];
        [_moreLabel setTextColor:[YTTheme primaryText]];
        [[_moreBtn layer] setBorderColor:[YTColor(0x38FFFFFF) CGColor]];
    }

    BOOL paged = (shelf.style == YTMShelfQuickPicks || shelf.style == YTMShelfSpeedDial);
    [_scroll setPagingEnabled:paged];
    [_scroll setContentOffset:CGPointZero animated:NO];
    [_pageControl setHidden:(shelf.style != YTMShelfSpeedDial)];

    __weak YTMShelfCell *weakSelf = self;

    if (shelf.style == YTMShelfSpeedDial) {
        NSInteger pages = MAX(1, ((NSInteger)[shelf.items count] + 8) / 9);
        [_pageControl setNumberOfPages:pages];
        [_pageControl setCurrentPage:0];
        [_pageControl setHidden:(pages <= 1)];

        CGFloat w = (width > 100) ? width : 320;
        CGFloat tileSide = floor((w - 32 - 16) / 3.0);
        for (NSUInteger i = 0; i < [shelf.items count]; i++) {
            YTMItem *it = [shelf.items objectAtIndex:i];
            YTMSpeedDialTileView *tile = [[YTMSpeedDialTileView alloc] initWithFrame:CGRectZero];
            NSInteger idx = (NSInteger)i;
            [tile setOnTap:^{
                if ([weakSelf.delegate respondsToSelector:@selector(ytmDidTapItem:inShelf:atIndex:)]) {
                    [weakSelf.delegate ytmDidTapItem:it inShelf:shelf atIndex:idx];
                }
            }];
            [_scroll addSubview:tile];
            [_views addObject:tile];
        }
        // Стек YTImageLoader забирает с конца (LIFO): сначала ставим скрытые страницы,
        // а видимую первую (0..8) — последней, чтобы её обложки грузились первыми.
        for (NSUInteger i = 9; i < [shelf.items count]; i++) {
            [[_views objectAtIndex:i] bind:[shelf.items objectAtIndex:i] targetWidth:tileSide];
        }
        for (NSUInteger i = 0; i < MIN((NSUInteger)9, [shelf.items count]); i++) {
            [[_views objectAtIndex:i] bind:[shelf.items objectAtIndex:i] targetWidth:tileSide];
        }
    } else if (shelf.style == YTMShelfNavButtons) {
        for (NSUInteger i = 0; i < [shelf.items count]; i++) {
            YTMItem *it = [shelf.items objectAtIndex:i];
            YTTappableView *btn = [[YTTappableView alloc] initWithFrame:CGRectZero];
            [btn setBackgroundColor:[YTTheme surface]];
            [[btn layer] setCornerRadius:8];
            [btn setHighlights:YES];

            UILabel *lbl = YTLabel(YTFontSemiBold(14), [YTTheme primaryText], 2);
            [lbl setText:it.title];
            [lbl setTag:101];
            [btn addSubview:lbl];

            NSInteger idx = (NSInteger)i;
            [btn setOnTap:^{
                if ([weakSelf.delegate respondsToSelector:@selector(ytmDidTapItem:inShelf:atIndex:)]) {
                    [weakSelf.delegate ytmDidTapItem:it inShelf:shelf atIndex:idx];
                }
            }];
            [_scroll addSubview:btn];
            [_views addObject:btn];
        }
    } else if (shelf.style == YTMShelfMoodGrid) {
        for (NSUInteger i = 0; i < [shelf.items count]; i++) {
            YTMItem *it = [shelf.items objectAtIndex:i];
            YTTappableView *tile = [[YTTappableView alloc] initWithFrame:CGRectZero];
            [tile setBackgroundColor:[YTTheme surface]];
            [[tile layer] setCornerRadius:6];
            [tile setClipsToBounds:YES];
            [tile setHighlights:YES];

            UIView *stripe = [[UIView alloc] initWithFrame:CGRectZero];
            [stripe setTag:102];
            UIColor *sc = (it.stripeColor != 0) ? YTColor(it.stripeColor) : [YTTheme brandRed];
            [stripe setBackgroundColor:sc];
            [stripe setUserInteractionEnabled:NO];
            [tile addSubview:stripe];

            UILabel *lbl = YTLabel(YTFontMedium(14), [YTTheme primaryText], 1);
            [lbl setTag:101];
            [lbl setText:it.title];
            [tile addSubview:lbl];

            NSInteger idx = (NSInteger)i;
            [tile setOnTap:^{
                if ([weakSelf.delegate respondsToSelector:@selector(ytmDidTapItem:inShelf:atIndex:)]) {
                    [weakSelf.delegate ytmDidTapItem:it inShelf:shelf atIndex:idx];
                }
            }];
            [_scroll addSubview:tile];
            [_views addObject:tile];
        }
    } else if (shelf.style == YTMShelfQuickPicks || shelf.style == YTMShelfList) {
        UIView *host = (shelf.style == YTMShelfQuickPicks) ? _scroll : [self contentView];
        for (NSUInteger i = 0; i < [shelf.items count]; i++) {
            YTMItem *it = [shelf.items objectAtIndex:i];
            YTMQuickPickRowView *row = [[YTMQuickPickRowView alloc] initWithFrame:CGRectZero];
            [row bind:it onMore:^{
                if ([weakSelf.delegate respondsToSelector:@selector(ytmDidTapMoreForItem:)]) {
                    [weakSelf.delegate ytmDidTapMoreForItem:it];
                }
            }];
            NSInteger idx = (NSInteger)i;
            [row setOnTap:^{
                if ([weakSelf.delegate respondsToSelector:@selector(ytmDidTapItem:inShelf:atIndex:)]) {
                    [weakSelf.delegate ytmDidTapItem:it inShelf:shelf atIndex:idx];
                }
            }];
            [host addSubview:row];
            [_views addObject:row];
        }
    } else {
        // YTMShelfCarousel
        for (NSUInteger i = 0; i < [shelf.items count]; i++) {
            YTMItem *it = [shelf.items objectAtIndex:i];
            YTMCardTileView *card = [[YTMCardTileView alloc] initWithFrame:CGRectZero];
            NSInteger idx = (NSInteger)i;
            [card setOnTap:^{
                if ([weakSelf.delegate respondsToSelector:@selector(ytmDidTapItem:inShelf:atIndex:)]) {
                    [weakSelf.delegate ytmDidTapItem:it inShelf:shelf atIndex:idx];
                }
            }];
            [_scroll addSubview:card];
            [_views addObject:card];
        }
        for (NSUInteger i = 3; i < [shelf.items count]; i++) {
            [[_views objectAtIndex:i] bind:[shelf.items objectAtIndex:i]];
        }
        for (NSUInteger i = 0; i < MIN((NSUInteger)3, [shelf.items count]); i++) {
            [[_views objectAtIndex:i] bind:[shelf.items objectAtIndex:i]];
        }
    }

    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect box = [[self contentView] bounds];
    CGFloat hdrH = [YTMShelfCell headerHeightForShelf:_shelf];

    if (![_titleLabel isHidden]) {
        CGFloat moreW = 0;
        if (![_moreBtn isHidden]) {
            CGSize ms = [[_moreLabel text] sizeWithFont:YTFontMedium(12)];
            moreW = MAX(52, ceil(ms.width) + 22);
            [_moreBtn setFrame:CGRectMake(box.size.width - 16 - moreW, hdrH - 34, moreW, 28)];
            [_moreLabel setFrame:CGRectMake(0, 0, moreW, 28)];
        }
        CGFloat titleW = box.size.width - 32 - (moreW > 0 ? moreW + 10 : 0);
        CGFloat th = ceil([[_titleLabel font] lineHeight]);
        if (![_strapLabel isHidden]) {
            [_strapLabel setFrame:CGRectMake(16, 10, titleW, 14)];
            [_titleLabel setFrame:CGRectMake(16, 25, titleW, MAX(26, th))];
        } else {
            [_titleLabel setFrame:CGRectMake(16, 10, titleW, MAX(26, th))];
        }
    }

    CGRect body = CGRectMake(0, hdrH, box.size.width, MAX(0, box.size.height - hdrH));

    if (_shelf.style == YTMShelfList) {
        [_scroll setHidden:YES];
        CGFloat y = hdrH;
        for (UIView *v in _views) {
            [v setFrame:CGRectMake(16, y, box.size.width - 32, 60)];
            y += 62;
        }
        return;
    }

    [_scroll setHidden:NO];

    if (_shelf.style == YTMShelfSpeedDial) {
        CGFloat dotsH = [_pageControl isHidden] ? 6 : 24;
        CGRect scrollBox = CGRectMake(0, hdrH, box.size.width, MAX(0, box.size.height - hdrH - dotsH));
        [_scroll setFrame:scrollBox];
        if (![_pageControl isHidden]) {
            [_pageControl setFrame:CGRectMake(0, box.size.height - dotsH - 2, box.size.width, dotsH)];
        }

        CGFloat pageW = box.size.width;
        CGFloat gap = 8;
        CGFloat tileSide = floor((pageW - 32 - gap * 2) / 3.0);

        for (NSUInteger i = 0; i < [_views count]; i++) {
            NSInteger page = (NSInteger)(i / 9);
            NSInteger pos = (NSInteger)(i % 9);
            NSInteger row = pos / 3;
            NSInteger col = pos % 3;

            CGFloat x = page * pageW + 16 + col * (tileSide + gap);
            CGFloat y = row * (tileSide + gap);
            UIView *v = [_views objectAtIndex:i];
            [v setFrame:CGRectMake(x, y, tileSide, tileSide)];
        }

        NSInteger pages = MAX(1, ((NSInteger)[_views count] + 8) / 9);
        [_scroll setContentSize:CGSizeMake(pages * pageW, scrollBox.size.height)];
        return;
    }

    [_scroll setFrame:body];

    if (_shelf.style == YTMShelfNavButtons) {
        CGFloat x = 16;
        for (UIView *v in _views) {
            UILabel *lbl = (UILabel *)[v viewWithTag:101];
            CGSize ts = [[lbl text] sizeWithFont:YTFontSemiBold(14)];
            CGFloat w = MAX(108, ceil(ts.width) + 28);
            [v setFrame:CGRectMake(x, 4, w, 46)];
            [lbl setFrame:CGRectMake(12, 4, w - 24, 38)];
            x += w + 10;
        }
        [_scroll setContentSize:CGSizeMake(MAX(x + 6, body.size.width), body.size.height)];
        return;
    }

    if (_shelf.style == YTMShelfMoodGrid) {
        NSInteger rows = 3;
        CGFloat colW = 164;
        for (NSUInteger i = 0; i < [_views count]; i++) {
            NSInteger col = (NSInteger)(i / rows);
            NSInteger row = (NSInteger)(i % rows);
            UIView *v = [_views objectAtIndex:i];
            CGFloat x = 16 + col * (colW + 10);
            CGFloat y = 4 + row * 50;
            [v setFrame:CGRectMake(x, y, colW, 42)];
            UIView *stripe = [v viewWithTag:102];
            UILabel *lbl = (UILabel *)[v viewWithTag:101];
            [stripe setFrame:CGRectMake(0, 0, 6, 42)];
            [lbl setFrame:CGRectMake(14, 0, colW - 20, 42)];
        }
        NSInteger cols = ((NSInteger)[_views count] + rows - 1) / rows;
        [_scroll setContentSize:CGSizeMake(MAX(16 + cols * (colW + 10) + 6, body.size.width), body.size.height)];
        return;
    }

    if (_shelf.style == YTMShelfQuickPicks) {
        NSInteger perPage = 4;
        CGFloat pageW = body.size.width;
        CGFloat rowW = pageW - 32;
        for (NSUInteger i = 0; i < [_views count]; i++) {
            NSInteger page = (NSInteger)(i / perPage);
            NSInteger row = (NSInteger)(i % perPage);
            UIView *v = [_views objectAtIndex:i];
            [v setFrame:CGRectMake(page * pageW + 16, 4 + row * 60, rowW, 58)];
        }
        NSInteger pages = ((NSInteger)[_views count] + perPage - 1) / perPage;
        [_scroll setContentSize:CGSizeMake(MAX(pages * pageW, pageW), body.size.height)];
        return;
    }

    // YTMShelfCarousel
    CGFloat x = 16;
    for (NSUInteger i = 0; i < [_views count]; i++) {
        UIView *v = [_views objectAtIndex:i];
        YTMItem *it = (i < [_shelf.items count]) ? [_shelf.items objectAtIndex:i] : nil;
        CGFloat w = it.isWideThumbnail ? 220 : (it.isCircleThumbnail ? 132 : 148);
        [v setFrame:CGRectMake(x, 4, w, body.size.height - 12)];
        x += w + 14;
    }
    [_scroll setContentSize:CGSizeMake(MAX(x + 2, body.size.width), body.size.height)];
}

@end
