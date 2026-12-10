#import "YTFeedViews.h"
#import "YTImageLoader.h"
#import "YTMetrics.h"
#import "YTRoundedImageView.h"
#import "YTSettings.h"
#import "YTSkin.h"
#import "YTTheme.h"
#import "YTUtil.h"
#import "YTVideoItem.h"
static const CGFloat YTCardMetaTop = 12;
static const CGFloat YTCardMetaGap = 10;
static const CGFloat YTCardTextGap = 4;
#pragma mark - Карточка
@implementation YTVideoCard {
    YTTappableView *_touch;
    YTRoundedImageView *_thumb;
    UIView *_watchedTrack;
    UIView *_watchedFill;
    double _watchedShare;
    YTPillView *_durationPill;
    UILabel *_duration;
    YTRoundedImageView *_avatar;
    UILabel *_title;
    UILabel *_meta;
    YTVideoItem *_item;
    BOOL _imagesReleased;
}
+ (CGFloat)thumbHeightForWidth:(CGFloat)width {
    return floor(width * 9.0 / 16.0);
}
+ (CGFloat)thumbHeightForWidth:(CGFloat)width portrait:(BOOL)portrait {
    if (!portrait) {
        return [self thumbHeightForWidth:width];
    }
    return floor(width * 16.0 / 9.0);
}
+ (CGFloat)cardPadding {
    return [YTSkin isClassic] ? 6 : 0;
}
+ (CGFloat)cardShadowRoom {
    return [YTSkin isClassic] ? 3 : 0;
}
+ (CGFloat)heightForWidth:(CGFloat)width item:(YTVideoItem *)item {
    CGFloat titleHeight = ceil([YTFontMedium(14) lineHeight]);
    CGFloat metaHeight = ceil([YTFontRegular(12) lineHeight]);
    CGFloat text = titleHeight + YTCardTextGap + metaHeight;
    CGFloat metaBlock = MAX(text, YTCardAvatar);
    CGFloat pad = [self cardPadding];
    CGFloat room = [self cardShadowRoom];
    return [self thumbHeightForWidth:(width - pad * 2 - room * 2)
                            portrait:item.isShort]
         + YTCardMetaTop + metaBlock + pad * 2 + room * 2;
}
- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self == nil) {
        return nil;
    }
    [self setBackgroundColor:[UIColor clearColor]];
    [self setOpaque:NO];
    [self setContentMode:UIViewContentModeRedraw];
    _touch = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_touch setHighlights:NO];
    [self addSubview:_touch];
    _thumbRadius = YTThumbRadius;
    _thumb = [[YTRoundedImageView alloc] initWithFrame:CGRectZero];
    [_thumb setCornerRadius:_thumbRadius];
    [_touch addSubview:_thumb];
    _watchedTrack = [[UIView alloc] initWithFrame:CGRectZero];
    [_watchedTrack setUserInteractionEnabled:NO];
    [_touch addSubview:_watchedTrack];
    _watchedFill = [[UIView alloc] initWithFrame:CGRectZero];
    [_watchedFill setUserInteractionEnabled:NO];
    [_touch addSubview:_watchedFill];
    _durationPill = [[YTPillView alloc] initWithFrame:CGRectZero];
    [_durationPill setCornerRadius:4];
    [_durationPill setFillColor:[YTTheme badge]];
    [_touch addSubview:_durationPill];
    _duration = YTLabel(YTFontMedium(12), [UIColor whiteColor], 1);
    [_duration setTextAlignment:NSTextAlignmentCenter];
    [_touch addSubview:_duration];
    _avatar = [[YTRoundedImageView alloc] initWithFrame:CGRectZero];
    [_avatar setCircular:YES];
    [_touch addSubview:_avatar];
    _title = YTLabel(YTFontMedium(14), [YTTheme primaryText], 1);
    [_touch addSubview:_title];
    _meta = YTLabel(YTFontRegular(12), [YTTheme mutedText], 1);
    [_touch addSubview:_meta];
    __weak YTVideoCard *weakSelf = self;
    [_touch setOnTap:^{
        YTVideoCard *card = weakSelf;
        if (card == nil || card->_item == nil) {
            return;
        }
        if ([card->_item.videoId length] == 0 &&
            [card->_item.playlistId length] == 0 &&
            [card->_item.channelId length] > 0) {
            [YTNav openChannel:card->_item.channelId title:card->_item.title];
            return;
        }
        if ([card->_item isPlaylist]) {
            [YTNav openPlaylist:card->_item.playlistId title:card->_item.title];
        } else if (card->_item.isShort) {
            [YTNav openShort:card->_item];
        } else {
            [YTNav openVideo:card->_item.videoId
                       title:card->_item.title
                    playlist:card->_item.playlistId
                    resumeAt:card->_item.resumeAt];
        }
    }];
    return self;
}
- (void)setThumbRadius:(CGFloat)thumbRadius {
    _thumbRadius = thumbRadius;
    [_thumb setCornerRadius:thumbRadius];
}
- (void)drawRect:(CGRect)rect {
    CGFloat room = [[self class] cardShadowRoom];
    [YTSkin drawCardInRect:CGRectInset([self bounds], room, room)];
}
- (void)bind:(YTVideoItem *)item {
    _item = item;
    [_title setTextColor:[YTTheme cardText]];
    [_meta setTextColor:[YTTheme cardSecondaryText]];
    [_thumb setPlaceholderColor:[YTTheme surfaceAlt]];
    [_avatar setPlaceholderColor:[YTTheme avatarPlaceholder]];
    [_title setText:item.title];
    [_meta setText:[item metadataLine]];
    _watchedShare = (item.isLive || [item.playlistId length] > 0)
        ? 0 : MAX(0.0, item.watchedShare);
    [self setNeedsDisplay];
    [_watchedTrack setBackgroundColor:[UIColor colorWithWhite:1 alpha:0.28]];
    [_watchedFill setBackgroundColor:YTColor(0xFF0000)];
    [_watchedTrack setHidden:(_watchedShare <= 0)];
    [_watchedFill setHidden:(_watchedShare <= 0)];
    [_durationPill setFillColor:[YTTheme badge]];
    [_duration setText:item.duration];
    BOOL hasDuration = [item.duration length] > 0;
    [_duration setHidden:!hasDuration];
    [_durationPill setHidden:!hasDuration];
    BOOL hasAvatar = [item.channelThumbnail length] > 0 && [YTSettings showsChannelIcons];
    [_avatar setHidden:!hasAvatar];
    [self setNeedsLayout];
    if (hasAvatar && !_imagesReleased) {
        [YTImageLoader loadInto:_avatar url:item.channelThumbnail targetWidth:YTCardAvatar];
    } else {
        [YTImageLoader loadInto:_avatar url:nil targetWidth:YTCardAvatar];
    }
}
- (void)releaseImages {
    if (_imagesReleased) {
        return;
    }
    _imagesReleased = YES;
    [_thumb dropContents];
    [_avatar dropContents];
    [YTImageLoader loadInto:_thumb url:nil targetWidth:0];
    [YTImageLoader loadInto:_avatar url:nil targetWidth:YTCardAvatar];
}
- (BOOL)hasImages {
    return !_imagesReleased;
}
- (NSUInteger)imageBytes {
    return [_thumb contentsBytes] + [_avatar contentsBytes];
}
- (void)restoreImages {
    if (!_imagesReleased) {
        return;
    }
    _imagesReleased = NO;
    [_thumb setPlaceholderColor:[YTTheme surfaceAlt]];
    if (_item != nil && ![_avatar isHidden] && [_item.channelThumbnail length] > 0) {
        [_avatar setPlaceholderColor:[YTTheme avatarPlaceholder]];
        [YTImageLoader loadInto:_avatar url:_item.channelThumbnail targetWidth:YTCardAvatar];
    }
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    CGRect box = [self bounds];
    [_touch setFrame:box];
    CGFloat pad = [[self class] cardPadding];
    CGFloat room = [[self class] cardShadowRoom];
    CGFloat left = pad + room;
    CGFloat top = pad + room;
    CGFloat width = box.size.width - left * 2;
    CGFloat thumbHeight = [[self class] thumbHeightForWidth:width
                                                   portrait:_item.isShort];
    [_thumb setFrame:CGRectMake(left, top, width, thumbHeight)];
    if (![_watchedTrack isHidden]) {
        CGFloat bar = 4;
        CGFloat line = top + thumbHeight - bar;
        [_watchedTrack setFrame:CGRectMake(left, line, width, bar)];
        [_watchedFill setFrame:CGRectMake(left, line,
                                          (CGFloat)(width * _watchedShare), bar)];
    }
    if (_item != nil && !_imagesReleased) {
        [YTImageLoader loadInto:_thumb url:_item.thumbnail targetWidth:width];
    }
    CGSize text = [[_duration text] sizeWithFont:[_duration font]];
    CGFloat badgeWidth = ceil(text.width) + 12;
    CGFloat badgeHeight = ceil(text.height) + 4;
    CGRect badge = CGRectMake(left + width - badgeWidth - 8,
                              top + thumbHeight - badgeHeight - 8,
                              badgeWidth, badgeHeight);
    [_durationPill setFrame:badge];
    [_duration setFrame:badge];
    CGFloat y = top + thumbHeight + YTCardMetaTop;
    CGFloat textLeft = left;
    if (![_avatar isHidden]) {
        [_avatar setFrame:CGRectMake(left, y, YTCardAvatar, YTCardAvatar)];
        textLeft = left + YTCardAvatar + YTCardMetaGap;
    }
    CGFloat textWidth = box.size.width - textLeft - left;
    CGFloat titleHeight = ceil([[_title font] lineHeight]);
    CGFloat metaHeight = ceil([[_meta font] lineHeight]);
    [_title setFrame:CGRectMake(textLeft, y, textWidth, titleHeight)];
    [_meta setFrame:CGRectMake(textLeft, y + titleHeight + YTCardTextGap,
                               textWidth, metaHeight)];
}
@end
#pragma mark - Ряд карточек
@implementation YTFeedRowCell {
    NSMutableArray *_cards;
    NSArray *_items;
    NSInteger _columns;
}
- (id)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    self = [super initWithStyle:style reuseIdentifier:identifier];
    if (self == nil) {
        return nil;
    }
    _cards = [NSMutableArray array];
    _columns = 1;
    [self setSelectionStyle:UITableViewCellSelectionStyleNone];
    [self setBackgroundColor:[UIColor clearColor]];
    [[self contentView] setBackgroundColor:[UIColor clearColor]];
    [self setClipsToBounds:NO];
    [[self contentView] setClipsToBounds:NO];
    return self;
}
- (void)bindRow:(NSArray *)items width:(CGFloat)width columns:(NSInteger)columns {
    [self setBackgroundColor:[YTTheme background]];
    [[self contentView] setBackgroundColor:[YTTheme background]];
    _items = items;
    _columns = MAX(1, columns);
    while ([_cards count] < [items count]) {
        YTVideoCard *card = [[YTVideoCard alloc] initWithFrame:CGRectZero];
        [[self contentView] addSubview:card];
        [_cards addObject:card];
    }
    for (NSUInteger i = 0; i < [_cards count]; i++) {
        YTVideoCard *card = [_cards objectAtIndex:i];
        if (i >= [items count]) {
            [card setHidden:YES];
            continue;
        }
        [card setHidden:NO];
        [card bind:[items objectAtIndex:i]];
    }
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = [[self contentView] bounds].size.width;
    if (width <= 0) {
        return;
    }
    CGFloat available = width - YTFeedPadding * 2;
    CGFloat cardWidth = floor((available - YTCardSpacing * (_columns - 1)) / _columns);
    if (cardWidth <= 0) {
        return;
    }
    for (NSUInteger i = 0; i < [_cards count] && i < [_items count]; i++) {
        YTVideoCard *card = [_cards objectAtIndex:i];
        CGFloat height = [YTVideoCard heightForWidth:cardWidth
                                                item:[_items objectAtIndex:i]];
        [card setFrame:CGRectMake(YTFeedPadding + (cardWidth + YTCardSpacing) * i, 0,
                                  cardWidth, height)];
    }
}
@end
#pragma mark - Ряд заглушек
@implementation YTSkeletonRowCell {
    NSMutableArray *_slots;
    NSInteger _columns;
}
+ (CGFloat)heightForWidth:(CGFloat)width columns:(NSInteger)columns {
    UIImage *image = YTIcon(@"skeleton_video");
    if (image == nil || [image size].width <= 0) {
        return 0;
    }
    CGFloat available = width - YTFeedPadding * 2;
    CGFloat cardWidth = floor((available - YTCardSpacing * (MAX(1, columns) - 1))
                              / MAX(1, columns));
    return floor(cardWidth * [image size].height / [image size].width) + YTCardSpacing;
}
- (id)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    self = [super initWithStyle:style reuseIdentifier:identifier];
    if (self == nil) {
        return nil;
    }
    _slots = [NSMutableArray array];
    _columns = 1;
    [self setSelectionStyle:UITableViewCellSelectionStyleNone];
    [self setClipsToBounds:NO];
    [[self contentView] setClipsToBounds:NO];
    return self;
}
- (void)bindColumns:(NSInteger)columns {
    _columns = MAX(1, columns);
    [self setBackgroundColor:[YTTheme background]];
    [[self contentView] setBackgroundColor:[YTTheme background]];
    while ((NSInteger)[_slots count] < _columns) {
        UIImageView *slot = [[UIImageView alloc] initWithFrame:CGRectZero];
        [slot setContentMode:UIViewContentModeScaleToFill];
        [slot setUserInteractionEnabled:NO];
        [[self contentView] addSubview:slot];
        [_slots addObject:slot];
    }
    for (NSUInteger i = 0; i < [_slots count]; i++) {
        UIImageView *slot = [_slots objectAtIndex:i];
        [slot setImage:YTIcon(@"skeleton_video")];
        [slot setHidden:((NSInteger)i >= _columns)];
    }
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = [[self contentView] bounds].size.width;
    if (width <= 0) {
        return;
    }
    CGFloat available = width - YTFeedPadding * 2;
    CGFloat cardWidth = floor((available - YTCardSpacing * (_columns - 1)) / _columns);
    UIImage *image = YTIcon(@"skeleton_video");
    if (image == nil || [image size].width <= 0 || cardWidth <= 0) {
        return;
    }
    CGFloat height = floor(cardWidth * [image size].height / [image size].width);
    for (NSInteger i = 0; i < _columns && i < (NSInteger)[_slots count]; i++) {
        [[_slots objectAtIndex:i]
            setFrame:CGRectMake(YTFeedPadding + (cardWidth + YTCardSpacing) * i, 0,
                                cardWidth, height)];
    }
}
@end
#pragma mark - Таблетка категории
@implementation YTChipView {
    YTPillView *_fill;
    UILabel *_label;
    YTTappableView *_touch;
}
- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self == nil) {
        return nil;
    }
    _fill = [[YTPillView alloc] initWithFrame:CGRectZero];
    [_fill setCornerRadius:YTChipRadius];
    [self addSubview:_fill];
    _label = YTLabel(YTFontSemiBold(14), [YTTheme primaryText], 1);
    [_label setTextAlignment:NSTextAlignmentCenter];
    [self addSubview:_label];
    _touch = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_touch setHighlights:NO];
    [self addSubview:_touch];
    __weak YTChipView *weakSelf = self;
    [_touch setOnTap:^{
        YTChipView *chip = weakSelf;
        if (chip != nil && chip.onTap != nil) {
            chip.onTap();
        }
    }];
    return self;
}
- (void)setTitle:(NSString *)title {
    _title = [title copy];
    [_label setText:title];
    [self applyState];
}
- (void)setSelected:(BOOL)selected {
    _selected = selected;
    [self applyState];
}
- (void)applyState {
    [_fill setFillColor:_selected ? [YTTheme primaryActionBackground] : [YTTheme surface]];
    [_label setTextColor:_selected ? [YTTheme primaryActionForeground] : [YTTheme primaryText]];
}
- (CGFloat)widthForTitle {
    CGSize size = [(_title ?: @"") sizeWithFont:[_label font]];
    return MAX(48, ceil(size.width) + YTChipPadding * 2);
}
- (void)layoutSubviews {
    CGRect box = [self bounds];
    [_fill setFrame:box];
    [_label setFrame:box];
    [_touch setFrame:box];
}
@end
