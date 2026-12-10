#import "YTSimpleScreens.h"
#import "YTStrings.h"
#import <QuartzCore/QuartzCore.h>
#import "YTApi.h"
#import "YTAuth.h"
#import "YTFeedViews.h"
#import "YTImageLoader.h"
#import "YTMetrics.h"
#import "YTSettings.h"
#import "YTRoundedImageView.h"
#import "YTTheme.h"
#import "YTUtil.h"
#import "YTVideoItem.h"
static const CGFloat YTStripHeight = 96;
static const CGFloat YTStripTop = 10;
static const CGFloat YTStripBottom = 16;
static const CGFloat YTChannelWidth = 72;
static const CGFloat YTChannelGap = 10;
static const CGFloat YTChannelAvatar = 56;
#pragma mark - Плитка канала
@interface YTChannelTile : YTTappableView
- (void)bind:(NSDictionary *)channel;
- (void)loadAvatarIfNeeded;
- (void)setOnPick:(void (^)(NSString *channelId))onPick;
- (void)setPicked:(BOOL)picked;
@end
@implementation YTChannelTile {
    NSString *_thumbnail;
    BOOL _loaded;
    YTRoundedImageView *_avatar;
    UIImageView *_mark;
    UILabel *_title;
    NSString *_channelId;
    void (^_onPick)(NSString *channelId);
}
- (void)setOnPick:(void (^)(NSString *channelId))onPick {
    _onPick = [onPick copy];
}
- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self == nil) {
        return nil;
    }
    [self setHighlights:NO];
    _avatar = [[YTRoundedImageView alloc] initWithFrame:CGRectZero];
    [_avatar setCircular:YES];
    [self addSubview:_avatar];
    _mark = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_mark setContentMode:UIViewContentModeScaleAspectFit];
    [_mark setUserInteractionEnabled:NO];
    [_mark setHidden:YES];
    [self addSubview:_mark];
    _loaded = NO;
    _title = YTLabel(YTFontRegular(12), [YTTheme primaryText], 2);
    [_title setTextAlignment:NSTextAlignmentCenter];
    [self addSubview:_title];
    __weak YTChannelTile *weakSelf = self;
    [self setOnTap:^{
        YTChannelTile *tile = weakSelf;
        if (tile != nil && tile->_onPick != nil) {
            tile->_onPick(tile->_channelId);
        }
    }];
    return self;
}
- (void)bind:(NSDictionary *)channel {
    _channelId = [channel objectForKey:@"channelId"];
    [_avatar setPlaceholderColor:[YTTheme avatarPlaceholder]];
    [_title setTextColor:[YTTheme primaryText]];
    [_title setText:[channel objectForKey:@"title"]];
    _thumbnail = [[channel objectForKey:@"thumbnail"] copy];
    _loaded = NO;
    [_avatar setImage:nil];
    BOOL isAll = [_channelId length] == 0;
    [_mark setHidden:!isAll];
    if (isAll) {
        [_mark setImage:YTIcon(@"tab_subs_on")];
    }
    [self setNeedsLayout];
}
- (void)loadAvatarIfNeeded {
    if (_loaded || [_thumbnail length] == 0) {
        return;
    }
    _loaded = YES;
    [YTImageLoader loadInto:_avatar
                        url:_thumbnail
                targetWidth:YTChannelAvatar];
}
- (void)setPicked:(BOOL)picked {
    [_title setFont:picked ? YTFontSemiBold(12) : YTFontRegular(12)];
    [_title setTextColor:picked ? [YTTheme primaryText] : [YTTheme secondaryText]];
}
- (void)layoutSubviews {
    CGFloat width = [self bounds].size.width;
    [_avatar setFrame:CGRectMake((width - YTChannelAvatar) / 2, 0,
                                 YTChannelAvatar, YTChannelAvatar)];
    CGFloat side = round(YTChannelAvatar * 0.5f);
    [_mark setFrame:CGRectMake((width - side) / 2,
                               (YTChannelAvatar - side) / 2, side, side)];
    [_title setFrame:CGRectMake(0, YTChannelAvatar + 8, width, 28)];
}
@end
#pragma mark - Раздел
@interface YTSubscriptionsView () <UITableViewDataSource, UITableViewDelegate>
@end
@implementation YTSubscriptionsView {
    UIScrollView *_strip;
    NSMutableArray *_tiles;
    NSArray *_channels;
    NSString *_channelFilter;
    CGFloat _stripWidth;
    UITableView *_table;
    YTStatusView *_status;
    NSMutableArray *_items;
    NSMutableArray *_rows;
    YTPager *_pager;
    YTGeneration *_generation;
    YTGeneration *_stripGeneration;
    NSInteger _columns;
    CGFloat _laidOutWidth;
    BOOL _loaded;
    BOOL _hidShorts;
}
- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self == nil) {
        return nil;
    }
    _tiles = [NSMutableArray array];
    _items = [NSMutableArray array];
    _rows = [NSMutableArray array];
    _pager = [[YTPager alloc] init];
    _generation = [[YTGeneration alloc] init];
    _stripGeneration = [[YTGeneration alloc] init];
    _columns = 1;
    [self setBackgroundColor:[YTTheme background]];
    _strip = [[UIScrollView alloc] initWithFrame:CGRectZero];
    [_strip setShowsHorizontalScrollIndicator:NO];
    [_strip setShowsVerticalScrollIndicator:NO];
    [_strip setDelegate:self];
    _table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    [_table setDataSource:self];
    [_table setDelegate:self];
    [_table setSeparatorStyle:UITableViewCellSeparatorStyleNone];
    [_table setBackgroundColor:[YTTheme background]];
    [_table setBackgroundView:nil];
    [self addSubview:_table];
    _status = [[YTStatusView alloc] initWithFrame:CGRectZero];
    [self addSubview:_status];
    _hidShorts = [YTSettings hidesShorts];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(authChanged)
                                                 name:YTAuthChangedNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(settingsChanged)
                                                 name:YTSettingsChangedNotification
                                               object:nil];
    return self;
}
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}
- (void)authChanged {
    _loaded = NO;
    [self activate];
}
- (void)settingsChanged {
    BOOL hides = [YTSettings hidesShorts];
    if (hides == _hidShorts) {
        return;
    }
    _hidShorts = hides;
    _loaded = NO;
    [self activate];
}
- (void)activate {
    if (_loaded) {
        return;
    }
    _loaded = YES;
    if (![YTAuth isSignedIn]) {
        [_table setTableHeaderView:nil];
        [_table setHidden:YES];
        [_status showOffline:YTLoc(@"Войдите в аккаунт")
                        hint:YTLoc(@"Подписки и их свежие ролики появятся здесь после входа")
                 actionTitle:YTLoc(@"Войти")
                      action:^{
            [YTNav selectTab:3];
        }];
        return;
    }
    [_table setHidden:NO];
    [self loadChannels];
    [self loadFeed];
}
- (void)loadChannels {
    NSInteger generation = [_stripGeneration next];
    YTAsync(^{
        NSArray *channels = [YTApi subscriptions];
        YTMain(^{
            if (![_stripGeneration isCurrent:generation]) {
                return;
            }
            [self rebuildStrip:channels];
        });
    });
}
- (void)rebuildStrip:(NSArray *)channels {
    NSMutableArray *all = [NSMutableArray arrayWithObject:
        [NSDictionary dictionaryWithObjectsAndKeys:YTLoc(@"Все"), @"title", nil]];
    [all addObjectsFromArray:channels];
    channels = all;
    _channels = channels;
    while ([_tiles count] < [channels count]) {
        YTChannelTile *tile = [[YTChannelTile alloc] initWithFrame:CGRectZero];
        [_strip addSubview:tile];
        [_tiles addObject:tile];
    }
    for (NSUInteger i = 0; i < [_tiles count]; i++) {
        YTChannelTile *tile = [_tiles objectAtIndex:i];
        if (i >= [channels count]) {
            [tile setHidden:YES];
            continue;
        }
        NSDictionary *channel = [channels objectAtIndex:i];
        NSString *channelId = [channel objectForKey:@"channelId"];
        [tile setHidden:NO];
        [tile bind:channel];
        [tile setPicked:(channelId == nil)
            ? [_channelFilter length] == 0
            : [channelId isEqualToString:_channelFilter]];
        __weak YTSubscriptionsView *weakSelf = self;
        [tile setOnPick:^(NSString *picked) {
            [weakSelf pickChannel:picked];
        }];
        [tile setFrame:CGRectMake(16 + (YTChannelWidth + YTChannelGap) * i, YTStripTop,
                                  YTChannelWidth, YTStripHeight)];
    }
    [_strip setContentSize:CGSizeMake(16 + (YTChannelWidth + YTChannelGap) * [channels count] + 4,
                                      YTStripTop + YTStripHeight + YTStripBottom)];
    [self loadVisibleAvatars];
    if ([channels count] < 2) {
        [_table setTableHeaderView:nil];
        return;
    }
    [self attachStrip];
}
- (void)attachStrip {
    CGFloat width = [self bounds].size.width;
    if (width <= 0) {
        return;
    }
    _stripWidth = width;
    [_strip setFrame:CGRectMake(0, 0, width,
                                YTStripTop + YTStripHeight + YTStripBottom)];
    [_table setTableHeaderView:_strip];
    [self loadVisibleAvatars];
}
- (void)pickChannel:(NSString *)channelId {
    if (channelId == nil && [_channelFilter length] == 0) {
        return;
    }
    if (channelId != nil && [channelId isEqualToString:_channelFilter]) {
        return;
    }
    _channelFilter = [channelId copy];
    for (NSUInteger i = 0; i < [_tiles count] && i < [_channels count]; i++) {
        NSString *tileId = [[_channels objectAtIndex:i] objectForKey:@"channelId"];
        [[_tiles objectAtIndex:i] setPicked:(tileId == nil)
            ? [_channelFilter length] == 0
            : [tileId isEqualToString:_channelFilter]];
    }
    [self loadFeed];
}
- (void)loadFeed {
    NSInteger generation = [_generation next];
    [_pager reset];
    if ([_items count] == 0) {
        [_status showBusy];
    }
    NSString *filter = _channelFilter;
    YTAsync(^{
        NSDictionary *feed = [filter length] > 0
            ? [YTApi channel:filter tab:@"videos"]
            : [YTApi subscriptionsFeed:nil];
        YTMain(^{
            if (![_generation isCurrent:generation]) {
                return;
            }
            NSArray *items = [feed objectForKey:@"items"];
            [_items removeAllObjects];
            [_items addObjectsFromArray:items];
            [_pager setToken:[feed objectForKey:@"continuation"]];
            if ([_items count] == 0) {
                [_status showMessage:[filter length] > 0
                    ? YTLoc(@"У канала пока нет роликов")
                    : YTLoc(@"В подписках пока пусто")];
            } else {
                [_status hide];
            }
            [self rebuildRows];
            [_table reloadData];
        });
    });
}
- (void)rebuildRows {
    [_rows removeAllObjects];
    NSMutableArray *current = nil;
    for (YTVideoItem *item in _items) {
        if (current == nil || [current count] >= (NSUInteger)_columns) {
            current = [NSMutableArray array];
            [_rows addObject:current];
        }
        [current addObject:item];
    }
}
#pragma mark Таблица
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[_rows count];
}
- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)path {
    NSArray *row = [_rows objectAtIndex:[path row]];
    CGFloat available = [self bounds].size.width - YTFeedPadding * 2;
    CGFloat cardWidth = floor((available - YTCardSpacing * (_columns - 1)) / _columns);
    CGFloat height = 0;
    for (YTVideoItem *item in row) {
        height = MAX(height, [YTVideoCard heightForWidth:cardWidth item:item]);
    }
    return height + YTCardSpacing;
}
- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)path {
    static NSString *identifier = @"row";
    YTFeedRowCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (cell == nil) {
        cell = [[YTFeedRowCell alloc] initWithStyle:UITableViewCellStyleDefault
                                    reuseIdentifier:identifier];
    }
    [cell bindRow:[_rows objectAtIndex:[path row]]
            width:[self bounds].size.width
          columns:_columns];
    return cell;
}
- (void)loadVisibleAvatars {
    CGFloat width = [_strip bounds].size.width;
    if (width <= 0) {
        return;
    }
    CGFloat from = [_strip contentOffset].x - width;
    CGFloat to = [_strip contentOffset].x + width * 2;
    for (YTChannelTile *tile in _tiles) {
        if ([tile isHidden]) {
            continue;
        }
        CGRect frame = [tile frame];
        if (CGRectGetMaxX(frame) < from || frame.origin.x > to) {
            continue;
        }
        [tile loadAvatarIfNeeded];
    }
}
- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    if (scrollView == _strip) {
        [self loadVisibleAvatars];
        return;
    }
    if (scrollView != _table || ![_pager claimOn:scrollView]) {
        return;
    }
    NSInteger generation = [_generation current];
    NSString *token = [_pager token];
    NSString *filter = _channelFilter;
    YTAsync(^{
        NSDictionary *feed = [filter length] > 0
            ? [YTApi browseContinuation:token]
            : [YTApi subscriptionsFeed:token];
        YTMain(^{
            [_pager finish];
            if (![_generation isCurrent:generation]) {
                return;
            }
            NSArray *items = [feed objectForKey:@"items"];
            if ([items count] == 0) {
                [_pager setToken:nil];
                return;
            }
            [_pager setToken:[feed objectForKey:@"continuation"]];
            [_items addObjectsFromArray:items];
            [self rebuildRows];
            [_table reloadData];
        });
    });
}
#pragma mark Раскладка
- (void)applyTheme {
    [self setBackgroundColor:[YTTheme background]];
    [_table setBackgroundColor:[YTTheme background]];
    [_strip setBackgroundColor:[YTTheme background]];
    [_table reloadData];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect box = [self bounds];
    [_table setFrame:box];
    [_status setFrame:box];
    if ([_table tableHeaderView] == _strip && _stripWidth != box.size.width) {
        [self attachStrip];
    }
    if (_laidOutWidth == box.size.width) {
        return;
    }
    _laidOutWidth = box.size.width;
    NSInteger columns = YTColumnsForWidth(box.size.width - YTFeedPadding * 2);
    if (columns != _columns) {
        _columns = columns;
        [self rebuildRows];
    }
    [_table reloadData];
}
@end
