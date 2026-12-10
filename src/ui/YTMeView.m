#import "YTSimpleScreens.h"
#import "YTStrings.h"
#import "YTAccountSheet.h"
#import "YTApi.h"
#import "YTDownloads.h"
#import "YTAuth.h"
#import "YTImageLoader.h"
#import "YTMetrics.h"
#import "YTSettings.h"
#import "YTRoundedImageView.h"
#import "YTSkin.h"
#import "YTTheme.h"
#import "YTUtil.h"
#import "YTVideoItem.h"
static const CGFloat YTMeBar = 44;
static const CGFloat YTMeAvatar = 60;
static const CGFloat YTHistoryCard = 160;
static const CGFloat YTHistoryThumb = 90;
#pragma mark - Карточка истории
@interface YTHistoryTile : YTTappableView
- (void)bind:(YTVideoItem *)item;
- (void)loadThumbIfNeeded;
- (void)applyTheme;
@end
@implementation YTHistoryTile {
    YTRoundedImageView *_thumb;
    YTPillView *_badgePill;
    UILabel *_badge;
    UILabel *_title;
    UILabel *_subtitle;
    YTVideoItem *_item;
    NSString *_thumbUrl;
    BOOL _thumbAsked;
    UIView *_watchedTrack;
    UIView *_watchedFill;
    double _watchedShare;
}
- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self == nil) {
        return nil;
    }
    [self setHighlights:NO];
    [self setBackgroundColor:[UIColor clearColor]];
    [self setOpaque:NO];
    [self setContentMode:UIViewContentModeRedraw];
    _thumb = [[YTRoundedImageView alloc] initWithFrame:CGRectZero];
    [_thumb setCornerRadius:YTThumbRadius];
    [self addSubview:_thumb];
    _badgePill = [[YTPillView alloc] initWithFrame:CGRectZero];
    [_badgePill setCornerRadius:4];
    [self addSubview:_badgePill];
    _watchedTrack = [[UIView alloc] initWithFrame:CGRectZero];
    [_watchedTrack setUserInteractionEnabled:NO];
    [self addSubview:_watchedTrack];
    _watchedFill = [[UIView alloc] initWithFrame:CGRectZero];
    [_watchedFill setUserInteractionEnabled:NO];
    [self addSubview:_watchedFill];
    _badge = YTLabel(YTFontSemiBold(10), [UIColor whiteColor], 1);
    [_badge setTextAlignment:NSTextAlignmentCenter];
    [self addSubview:_badge];
    _title = YTLabel(YTFontRegular(13), [YTTheme primaryText], 2);
    [self addSubview:_title];
    _subtitle = YTLabel(YTFontRegular(11), [YTTheme secondaryText], 1);
    [self addSubview:_subtitle];
    __weak YTHistoryTile *weakSelf = self;
    [self setOnTap:^{
        YTHistoryTile *tile = weakSelf;
        if (tile == nil || tile->_item == nil) {
            return;
        }
        if ([tile->_item isPlaylist]) {
            [YTNav openPlaylist:tile->_item.playlistId title:tile->_item.title];
        } else {
            [YTNav openVideo:tile->_item.videoId
                       title:tile->_item.title
                    playlist:nil
                    resumeAt:tile->_item.resumeAt];
        }
    }];
    return self;
}
- (void)applyTheme {
    [_thumb setPlaceholderColor:[YTTheme surfaceAlt]];
    [_title setTextColor:[YTTheme cardText]];
    [_subtitle setTextColor:[YTTheme cardSecondaryText]];
    [self setNeedsDisplay];
    [_badgePill setFillColor:[UIColor colorWithWhite:0 alpha:0.82]];
    [_watchedTrack setBackgroundColor:[UIColor colorWithWhite:1 alpha:0.28]];
    [_watchedFill setBackgroundColor:YTColor(0xFF0000)];
}
- (void)drawRect:(CGRect)rect {
    [YTSkin drawCardInRect:CGRectInset(
        CGRectMake(0, 0, YTHistoryCard, [self bounds].size.height), 1, 1)];
}
- (void)bind:(YTVideoItem *)item {
    _item = item;
    [self applyTheme];
    [_title setText:item.title];
    NSMutableArray *parts = [NSMutableArray array];
    if ([item.channelTitle length] > 0) { [parts addObject:item.channelTitle]; }
    if ([item.published length] > 0)    { [parts addObject:item.published]; }
    [_subtitle setText:[parts componentsJoinedByString:@" • "]];
    [_badge setText:item.duration];
    BOOL hasDuration = [item.duration length] > 0;
    [_badge setHidden:!hasDuration];
    [_badgePill setHidden:!hasDuration];
    _watchedShare = (item.isLive || [item isPlaylist])
        ? 0 : MAX(0.0, item.watchedShare);
    [_watchedTrack setHidden:(_watchedShare <= 0)];
    [_watchedFill setHidden:(_watchedShare <= 0)];
    _thumbUrl = [item.thumbnail copy];
    _thumbAsked = NO;
    [_thumb setImage:nil];
    [self setNeedsLayout];
}
- (void)loadThumbIfNeeded {
    if (_thumbAsked || [_thumbUrl length] == 0) {
        return;
    }
    _thumbAsked = YES;
    [YTImageLoader loadInto:_thumb url:_thumbUrl targetWidth:YTHistoryCard];
}
- (void)layoutSubviews {
    CGFloat pad = [YTSkin isClassic] ? 4 : 0;
    CGFloat inner = YTHistoryCard - pad * 2;
    CGFloat thumbHeight = YTHistoryThumb - pad * 2;
    [_thumb setFrame:CGRectMake(pad, pad, inner, thumbHeight)];
    CGSize text = [[_badge text] sizeWithFont:[_badge font]];
    CGFloat width = ceil(text.width) + 8;
    CGFloat height = ceil(text.height) + 2;
    CGRect badge = CGRectMake(YTHistoryCard - pad - width - 4,
                              pad + thumbHeight - height - 4, width, height);
    [_badgePill setFrame:badge];
    [_badge setFrame:badge];
    if (![_watchedTrack isHidden]) {
        CGFloat bar = 4;
        CGFloat line = pad + thumbHeight - bar;
        [_watchedTrack setFrame:CGRectMake(pad, line, inner, bar)];
        [_watchedFill setFrame:CGRectMake(pad, line,
            (CGFloat)(inner * _watchedShare), bar)];
    }
    [_title setFrame:CGRectMake(pad, YTHistoryThumb + 6, inner, 34)];
    [_subtitle setFrame:CGRectMake(pad, YTHistoryThumb + 6 + 34 + 3, inner, 14)];
}
@end
#pragma mark - Раздел
@interface YTMeView () <UIScrollViewDelegate>
@end
@implementation YTMeView {
    UIScrollView *_page;
    YTTappableView *_searchButton;
    UIImageView *_searchIcon;
    YTTappableView *_settingsButton;
    UIImageView *_settingsIcon;
    YTRoundedImageView *_avatar;
    UILabel *_name;
    UILabel *_handle;
    YTTappableView *_profileTouch;
    YTTappableView *_historyHeader;
    UILabel *_historyTitle;
    UIScrollView *_historyStrip;
    NSMutableArray *_tiles;
    NSMutableArray *_historyItems;
    YTPager *_historyPager;
    UILabel *_playlistsTitle;
    YTSkinShelfView *_historyShelf;
    YTSkinShelfView *_playlistsShelf;
    YTSkinShelfView *_downloadsShelf;
    UIScrollView *_playlistsStrip;
    NSMutableArray *_playlistTiles;
    YTTappableView *_downloadsHeader;
    UILabel *_downloadsTitle;
    UIScrollView *_downloadsStrip;
    NSMutableArray *_downloadTiles;
    YTLoginView *_login;
    YTGeneration *_generation;
    YTRefreshHeader *_refresh;
    BOOL _loaded;
    BOOL _hidShorts;
}
- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self == nil) {
        return nil;
    }
    _tiles = [NSMutableArray array];
    _playlistTiles = [NSMutableArray array];
    _historyItems = [NSMutableArray array];
    _historyPager = [[YTPager alloc] init];
    _generation = [[YTGeneration alloc] init];
    [self setBackgroundColor:[YTTheme background]];
    _page = [[UIScrollView alloc] initWithFrame:CGRectZero];
    [_page setDelegate:self];
    [_page setAlwaysBounceVertical:YES];
    [self addSubview:_page];
    __weak YTMeView *weakSelf = self;
    _refresh = [YTRefreshHeader attachedTo:_page action:^{
        [weakSelf refreshPage];
    }];
    _searchButton = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_searchButton setHighlights:NO];
    [_searchButton setOnTap:^{
        [YTNav push:[[YTSearchViewController alloc] init]];
    }];
    [_page addSubview:_searchButton];
    _searchIcon = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_searchIcon setContentMode:UIViewContentModeScaleAspectFit];
    [_searchIcon setUserInteractionEnabled:NO];
    [_searchButton addSubview:_searchIcon];
    _settingsButton = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_settingsButton setHighlights:NO];
    [_settingsButton setOnTap:^{
        [YTNav push:[[YTSettingsViewController alloc] init]];
    }];
    [_page addSubview:_settingsButton];
    _settingsIcon = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_settingsIcon setContentMode:UIViewContentModeScaleAspectFit];
    [_settingsIcon setUserInteractionEnabled:NO];
    [_settingsButton addSubview:_settingsIcon];
    _avatar = [[YTRoundedImageView alloc] initWithFrame:CGRectZero];
    [_avatar setCircular:YES];
    [_page addSubview:_avatar];
    _name = YTLabel(YTFontSemiBold(20), [YTTheme primaryText], 1);
    [_page addSubview:_name];
    _handle = YTLabel(YTFontRegular(12), [YTTheme secondaryText], 1);
    [_page addSubview:_handle];
    _profileTouch = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_profileTouch setHighlights:NO];
    [_page addSubview:_profileTouch];
    {
        __weak YTMeView *weakSelf = self;
        [_profileTouch setOnTap:^{ [weakSelf pickAccount]; }];
    }
    _historyHeader = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_historyHeader setHighlights:NO];
    [_page addSubview:_historyHeader];
    [_historyHeader setOnTap:^{
        [YTNav push:[[YTHistoryViewController alloc] init]];
    }];
    _historyShelf = [[YTSkinShelfView alloc] initWithFrame:CGRectZero];
    [_page insertSubview:_historyShelf belowSubview:_historyHeader];
    _historyTitle = YTLabel(YTFontSemiBold(18), [YTTheme primaryText], 1);
    [_historyTitle setText:YTLoc(@"История  ›")];
    [_historyHeader addSubview:_historyTitle];
    _historyStrip = [[UIScrollView alloc] initWithFrame:CGRectZero];
    [_historyStrip setShowsHorizontalScrollIndicator:NO];
    [_historyStrip setDelegate:self];
    [_page addSubview:_historyStrip];
    _playlistsShelf = [[YTSkinShelfView alloc] initWithFrame:CGRectZero];
    [_page addSubview:_playlistsShelf];
    _playlistsTitle = YTLabel(YTFontSemiBold(18), [YTTheme primaryText], 1);
    [_playlistsTitle setText:YTLoc(@"Плейлисты")];
    [_page addSubview:_playlistsTitle];
    _playlistsStrip = [[UIScrollView alloc] initWithFrame:CGRectZero];
    [_playlistsStrip setShowsHorizontalScrollIndicator:NO];
    [_playlistsStrip setDelegate:self];
    [_page addSubview:_playlistsStrip];
    _downloadTiles = [NSMutableArray array];
    _downloadsHeader = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_downloadsHeader setHighlights:NO];
    [_page addSubview:_downloadsHeader];
    [_downloadsHeader setOnTap:^{
        [YTNav push:[[YTDownloadsViewController alloc] init]];
    }];
    _downloadsShelf = [[YTSkinShelfView alloc] initWithFrame:CGRectZero];
    [_page insertSubview:_downloadsShelf belowSubview:_downloadsHeader];
    _downloadsTitle = YTLabel(YTFontSemiBold(18), [YTTheme primaryText], 1);
    [_downloadsTitle setText:YTLoc(@"Скачанные  ›")];
    [_downloadsHeader addSubview:_downloadsTitle];
    _downloadsStrip = [[UIScrollView alloc] initWithFrame:CGRectZero];
    [_downloadsStrip setShowsHorizontalScrollIndicator:NO];
    [_downloadsStrip setDelegate:self];
    [_page addSubview:_downloadsStrip];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(rebuildDownloads)
                                                 name:YTDownloadsChangedNotification
                                               object:nil];
    _login = [[YTLoginView alloc] initWithFrame:CGRectZero];
    [self addSubview:_login];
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
- (void)pickAccount {
    [YTAccountSheet openIn:self];
}
- (void)authChanged {
    YTMain(^{
        _loaded = NO;
        [self activate];
    });
}
- (void)settingsChanged {
    BOOL hides = [YTSettings hidesShorts];
    if (hides == _hidShorts) {
        return;
    }
    _hidShorts = hides;
    YTMain(^{
        _loaded = NO;
        [self activate];
    });
}
- (void)activate {
    if (_loaded) {
        return;
    }
    _loaded = YES;
    BOOL signedIn = [YTAuth isSignedIn];
    [_login setHidden:signedIn];
    [_page setHidden:!signedIn];
    if (signedIn) {
        [_login deactivate];
    } else {
        [_login activate];
    }
    [_avatar setHidden:!signedIn];
    [_name setHidden:!signedIn];
    [_handle setHidden:!signedIn];
    [_historyHeader setHidden:!signedIn];
    [_historyStrip setHidden:!signedIn];
    [_playlistsTitle setHidden:!signedIn];
    [_playlistsStrip setHidden:!signedIn];
    [self rebuildDownloads];
    if (!signedIn) {
        [_refresh finish];
        [self setNeedsLayout];
        return;
    }
    NSInteger generation = [_generation next];
    YTAsync(^{
        NSDictionary *profile = [YTApi accountProfile];
        NSDictionary *history = [YTApi history:nil];
        NSArray *playlists = [YTApi myPlaylists];
        YTMain(^{
            if (![_generation isCurrent:generation]) {
                return;
            }
            [_refresh finish];
            NSString *name = [profile objectForKey:@"name"];
            NSString *handle = [profile objectForKey:@"handle"];
            NSString *avatar = [profile objectForKey:@"avatar"];
            [_name setText:[name length] > 0 ? name : YTLoc(@"Без имени")];
            if ([handle length] > 0) {
                [_handle setText:[handle hasPrefix:@"@"]
                    ? handle
                    : [@"@" stringByAppendingString:handle]];
            }
            [_handle setHidden:[handle length] == 0];
            if ([avatar length] > 0) {
                [YTImageLoader loadInto:_avatar url:avatar targetWidth:YTMeAvatar];
            }
            [_historyItems removeAllObjects];
            [_historyItems addObjectsFromArray:[history objectForKey:@"items"]];
            [_historyPager reset];
            [_historyPager setToken:[history objectForKey:@"continuation"]];
            [self rebuildHistory:_historyItems];
            [self rebuildPlaylists:playlists];
        });
    });
}
- (void)rebuildHistory:(NSArray *)items {
    while ([_tiles count] < [items count]) {
        YTHistoryTile *tile = [[YTHistoryTile alloc] initWithFrame:CGRectZero];
        [_historyStrip addSubview:tile];
        [_tiles addObject:tile];
    }
    for (NSUInteger i = 0; i < [_tiles count]; i++) {
        YTHistoryTile *tile = [_tiles objectAtIndex:i];
        if (i >= [items count]) {
            [tile setHidden:YES];
            continue;
        }
        [tile setHidden:NO];
        [tile bind:[items objectAtIndex:i]];
        [tile setFrame:CGRectMake(16 + (YTHistoryCard + 16) * i, 0,
                                  YTHistoryCard, YTHistoryThumb + 57)];
    }
    [_historyStrip setContentSize:
        CGSizeMake(16 + (YTHistoryCard + 16) * [items count],
                   YTHistoryThumb + 57)];
    NSLog(@"[YouTube/Аккаунт] История: записей %lu, карточек %lu",
          (unsigned long)[items count], (unsigned long)[_tiles count]);
    [self loadVisibleThumbsIn:_historyStrip tiles:_tiles];
    [self setNeedsLayout];
}
- (void)loadVisibleThumbsIn:(UIScrollView *)strip tiles:(NSArray *)tiles {
    CGFloat width = [strip bounds].size.width;
    if (width <= 0) {
        return;
    }
    CGFloat left = [strip contentOffset].x - YTHistoryCard;
    CGFloat right = [strip contentOffset].x + width + YTHistoryCard;
    for (YTHistoryTile *tile in tiles) {
        if ([tile isHidden]) {
            continue;
        }
        CGRect box = [tile frame];
        if (CGRectGetMaxX(box) >= left && CGRectGetMinX(box) <= right) {
            [tile loadThumbIfNeeded];
        }
    }
}
- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    if (scrollView == _page) {
        [_refresh followScroll];
    } else if (scrollView == _historyStrip) {
        [self loadVisibleThumbsIn:_historyStrip tiles:_tiles];
        [self loadMoreHistory];
    } else if (scrollView == _playlistsStrip) {
        [self loadVisibleThumbsIn:_playlistsStrip tiles:_playlistTiles];
    }
}
- (void)scrollViewDidEndDragging:(UIScrollView *)scrollView
                  willDecelerate:(BOOL)decelerate {
    if (scrollView == _page) {
        [_refresh releaseScroll];
    }
}
- (void)refreshPage {
    _loaded = NO;
    [self activate];
}
- (void)loadMoreHistory {
    if (![_historyPager claimSidewaysOn:_historyStrip]) {
        return;
    }
    NSInteger generation = [_generation current];
    NSString *token = [_historyPager token];
    YTAsync(^{
        NSDictionary *page = [YTApi history:token];
        YTMain(^{
            [_historyPager finish];
            if (![_generation isCurrent:generation]) {
                return;
            }
            NSArray *items = [page objectForKey:@"items"];
            if ([items count] == 0) {
                [_historyPager setToken:nil];
                return;
            }
            [_historyPager setToken:[page objectForKey:@"continuation"]];
            [_historyItems addObjectsFromArray:items];
            [self rebuildHistory:_historyItems];
        });
    });
}
- (void)rebuildPlaylists:(NSArray *)items {
    while ([_playlistTiles count] < [items count]) {
        YTHistoryTile *tile = [[YTHistoryTile alloc] initWithFrame:CGRectZero];
        [_playlistsStrip addSubview:tile];
        [_playlistTiles addObject:tile];
    }
    for (NSUInteger i = 0; i < [_playlistTiles count]; i++) {
        YTHistoryTile *tile = [_playlistTiles objectAtIndex:i];
        if (i >= [items count]) {
            [tile setHidden:YES];
            continue;
        }
        [tile setHidden:NO];
        [tile bind:[items objectAtIndex:i]];
        [tile setFrame:CGRectMake(16 + (YTHistoryCard + 16) * i, 0,
                                  YTHistoryCard, YTHistoryThumb + 57)];
    }
    [_playlistsStrip setContentSize:
        CGSizeMake(16 + (YTHistoryCard + 16) * [items count],
                   YTHistoryThumb + 57)];
    [_playlistsTitle setHidden:[items count] == 0];
    [_playlistsStrip setHidden:[items count] == 0];
    [self loadVisibleThumbsIn:_playlistsStrip tiles:_playlistTiles];
    [self setNeedsLayout];
}
- (void)rebuildDownloads {
    NSArray *items = [YTDownloads videos];
    while ([_downloadTiles count] < [items count]) {
        YTDownloadTile *tile = [[YTDownloadTile alloc] initWithFrame:CGRectZero];
        [_downloadsStrip addSubview:tile];
        [_downloadTiles addObject:tile];
    }
    CGFloat card = [YTDownloadTile cardWidth];
    CGFloat height = [YTDownloadTile cardHeight];
    for (NSUInteger i = 0; i < [_downloadTiles count]; i++) {
        YTDownloadTile *tile = [_downloadTiles objectAtIndex:i];
        if (i >= [items count]) {
            [tile setHidden:YES];
            continue;
        }
        [tile setHidden:NO];
        [tile bind:[items objectAtIndex:i]];
        [tile setFrame:CGRectMake(16 + (card + 16) * i, 0, card, height)];
    }
    [_downloadsStrip setContentSize:
        CGSizeMake(16 + (card + 16) * [items count], height)];
    [_downloadsHeader setHidden:[items count] == 0];
    [_downloadsStrip setHidden:[items count] == 0];
    [self setNeedsLayout];
}
- (void)applyTheme {
    [self setBackgroundColor:[YTTheme background]];
    [_page setBackgroundColor:[YTTheme background]];
    [_searchIcon setImage:YTIcon(@"search")];
    [_settingsIcon setImage:YTIcon(@"pl_settings")];
    [_name setTextColor:[YTTheme primaryText]];
    [_handle setTextColor:[YTTheme secondaryText]];
    [_historyTitle setTextColor:[YTTheme barText]];
    [_playlistsTitle setTextColor:[YTTheme barText]];
    [_downloadsTitle setTextColor:[YTTheme barText]];
    for (YTDownloadTile *tile in _downloadTiles) {
        [tile applyTheme];
    }
    for (YTHistoryTile *tile in _tiles) {
        [tile applyTheme];
    }
    for (YTHistoryTile *tile in _playlistTiles) {
        [tile applyTheme];
    }
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect box = [self bounds];
    [_page setFrame:box];
    [_searchIcon setImage:YTIcon(@"search")];
    [_settingsIcon setImage:YTIcon(@"pl_settings")];
    CGFloat y = 10;
    CGFloat right = box.size.width - 16;
    [_settingsButton setFrame:CGRectMake(right - 38, y + (YTMeBar - 38) / 2, 38, 38)];
    [_settingsIcon setFrame:CGRectMake(7, 7, 24, 24)];
    [_searchButton setFrame:CGRectMake(right - 38 - 6 - 38, y + (YTMeBar - 38) / 2, 38, 38)];
    [_searchIcon setFrame:CGRectMake(8, 8, 22, 22)];
    y += YTMeBar + 4;
    [_login setFrame:box];
    if ([_avatar isHidden]) {
        return;
    }
    y += 6;
    [_avatar setFrame:CGRectMake(16, y, YTMeAvatar, YTMeAvatar)];
    [_profileTouch setFrame:CGRectMake(16, y, [self bounds].size.width - 32, YTMeAvatar)];
    CGFloat textLeft = 16 + YTMeAvatar + 12;
    CGFloat textWidth = box.size.width - textLeft - 16;
    CGFloat nameHeight = ceil([[_name font] lineHeight]);
    CGFloat handleHeight = ceil([[_handle font] lineHeight]);
    CGFloat block = nameHeight + 3 + handleHeight;
    [_name setFrame:CGRectMake(textLeft, y + (YTMeAvatar - block) / 2, textWidth, nameHeight)];
    [_handle setFrame:CGRectMake(textLeft, y + (YTMeAvatar - block) / 2 + nameHeight + 3,
                                 textWidth, handleHeight)];
    y += YTMeAvatar + 16;
    CGFloat headerHeight = ceil([[_historyTitle font] lineHeight]);
    [_historyShelf setFrame:CGRectMake(0, y - 4, box.size.width, headerHeight + 8)];
    [_historyHeader setFrame:CGRectMake(16, y, box.size.width - 32, headerHeight)];
    [_historyTitle setFrame:CGRectMake(0, 0, box.size.width - 32, headerHeight)];
    y += headerHeight + 8;
    CGFloat stripHeight = YTHistoryThumb + 57;
    [_historyStrip setFrame:CGRectMake(0, y, box.size.width, stripHeight)];
    y += stripHeight + 20;
    if (![_playlistsTitle isHidden]) {
        [_playlistsShelf setFrame:CGRectMake(0, y - 4, box.size.width, headerHeight + 8)];
        [_playlistsTitle setFrame:CGRectMake(16, y, box.size.width - 32, headerHeight)];
        y += headerHeight + 8;
        [_playlistsStrip setFrame:CGRectMake(0, y, box.size.width, stripHeight)];
        y += stripHeight + 20;
    } else {
        [_playlistsShelf setFrame:CGRectZero];
        [_playlistsTitle setFrame:CGRectZero];
        [_playlistsStrip setFrame:CGRectZero];
    }
    if (![_downloadsHeader isHidden]) {
        [_downloadsShelf setFrame:CGRectMake(0, y - 4, box.size.width, headerHeight + 8)];
        [_downloadsHeader setFrame:CGRectMake(16, y, box.size.width - 32, headerHeight)];
        [_downloadsTitle setFrame:CGRectMake(0, 0, box.size.width - 32, headerHeight)];
        y += headerHeight + 8;
        CGFloat downHeight = [YTDownloadTile cardHeight];
        [_downloadsStrip setFrame:CGRectMake(0, y, box.size.width, downHeight)];
        y += downHeight + 20;
    } else {
        [_downloadsShelf setFrame:CGRectZero];
        [_downloadsHeader setFrame:CGRectZero];
        [_downloadsStrip setFrame:CGRectZero];
    }
    [_page setContentSize:CGSizeMake(box.size.width, y + 24)];
    [self loadVisibleThumbsIn:_historyStrip tiles:_tiles];
    [self loadVisibleThumbsIn:_playlistsStrip tiles:_playlistTiles];
}
@end
